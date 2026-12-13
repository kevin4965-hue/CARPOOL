# CARPOOL · Transporte universitario

App de transporte para estudiantes universitarios: reservas con horarios fijos, servicios a pedido cobrados por hora, despacho de conductores y seguimiento en tiempo real.

**Tecnología:** Flutter (Android, iPhone y web) + Firebase.

## Estado

Fase 1 (panel de despacho + app del conductor) implementada; falta el despliegue (ver «Despliegue»). El documento de diseño está en [docs/superpowers/specs/2026-12-08-transporte-universitario-design.md](docs/superpowers/specs/2026-12-08-transporte-universitario-design.md).

## Fases

1. **Panel de despacho web + app del conductor:** horarios fijos que se generan solos, asignación de conductores, mapa en vivo y cronómetro del servicio.
2. **App del estudiante:** pedir y reservar viajes, y seguir al conductor en el mapa.
3. **Pagos en línea** (tarjeta, Nequi, PSE), mensualidades y reportes.

## Cómo correrlo

**Requisitos:** Flutter estable (incluye Dart), Node 22+ (probado con 24), Java 21+ (para los emuladores) y `npm i -g firebase-tools`. En Windows conviene tener `PUB_CACHE` en una ruta corta sin tildes ni espacios (por ejemplo `C:\src\pub-cache`).

```bash
dart pub get                          # resuelve el workspace (raíz)
dart test packages/carpool_core       # pruebas del dominio (Dart puro)
flutter analyze                       # análisis estático
(cd packages/carpool_data && flutter test)  # y lo mismo en apps/panel y apps/movil

npm ci --prefix functions             # instala Functions
npm run build --prefix functions      # compila TypeScript
npm test --prefix functions           # pruebas unitarias (sin emuladores)
npm run test:emulador --prefix functions  # pruebas de reglas (Firestore y Storage) y triggers con emuladores
npm run test:reglas-storage --prefix functions  # solo las reglas de Storage

firebase emulators:start              # Auth 9099, Firestore 8080, Functions 5001, Storage 9199, Hosting 5000, UI
```

El proyecto local usa el id `demo-carpool` (modo demo de los emuladores, sin proyecto en la nube).

Nota Windows: si la ruta del usuario tiene espacios o tildes, el emulador de Firestore (Java) puede fallar con `Invalid argument: connect`; define `TEMP` y `TMP` en una ruta simple (p. ej. `C:\Users\Public\gradle-tmp`) en esa terminal.

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| `apps/panel` | Panel de despacho (Flutter web) |
| `apps/movil` | App móvil (Flutter, Android e iPhone): conductor y despachador |
| `packages/` | Paquetes compartidos: dominio en Dart puro (`carpool_core`, reglas de cobro, estados, festivos) y acceso a datos |
| `compartido/` | Casos de cobro compartidos entre las pruebas de Dart y de Functions |
| `functions/` | Cloud Functions (TypeScript) y `functions/scripts/asignar-admin.ts` |
| `firestore.rules`, `firestore.indexes.json`, `storage.rules` | Reglas e índices |
| `docs/operacion.md` | Guía de operación para el dueño |

## Pruebas y emuladores

Los comandos de «Cómo correrlo» cubren todo: `dart test packages/carpool_core`, `flutter test` en `packages/carpool_data`, `apps/panel` y `apps/movil`, `flutter analyze`, `npm test --prefix functions` y `npm run test:emulador --prefix functions`. La CI (`.github/workflows/ci.yml`) corre lo mismo con Flutter 3.50.2. Los emuladores (`firebase emulators:start`) usan el proyecto `demo-carpool`.

## Configurar Firebase en las apps (`flutterfire configure`)

Requiere `firebase login` y un proyecto Firebase real (lo crea el dueño). Instalar la herramienta una vez: `dart pub global activate flutterfire_cli`.

```bash
cd apps/panel && flutterfire configure --project=<ID_DEL_PROYECTO> --platforms=web
cd apps/movil && flutterfire configure --project=<ID_DEL_PROYECTO> --platforms=android,ios --android-package-name=co.transporteu.movil
```

No hay que editar código después: sin `--dart-define=USAR_EMULADOR=true` las apps toman la configuración real solas.

- **Panel (web):** al arrancar lee `/__/firebase/init.json`, que Firebase Hosting sirve con la configuración de la app web del proyecto (`apps/panel/lib/opciones.dart`). Basta con que el proyecto tenga una app web registrada (el primer comando la crea) y que el panel se sirva desde Hosting.
- **App móvil:** inicializa Firebase con la configuración nativa que genera el segundo comando: `apps/movil/android/app/google-services.json` y `apps/movil/ios/Runner/GoogleService-Info.plist` (`apps/movil/lib/opciones.dart`). En Android, `flutterfire configure` también agrega el plugin de Gradle `com.google.gms.google-services`; comprobar que `apps/movil/android/settings.gradle.kts` y `apps/movil/android/app/build.gradle.kts` lo declaren y, si no, agregarlo (`id("com.google.gms.google-services")`).

Archivos generados que **no se suben** (están en `.gitignore`): `**/firebase_options.dart` (las apps no lo usan), `**/google-services.json` y `**/GoogleService-Info.plist`. Quien clone el repositorio debe volver a correr el comando. Nunca se suben claves de servicio ni `.env` (van en `.secrets/`, también ignorado).

## Despliegue

Se hace una sola vez, en este orden, con `firebase-tools` y `gcloud` ya autenticados y el proyecto en el plan Blaze.

1. **Servidor** (reglas e índices de Firestore, reglas de Storage y funciones). Antes, activar Storage en la consola (Storage → Comenzar) para que exista el bucket:
   ```bash
   firebase deploy --only firestore,storage,functions
   ```
   Las reglas de Storage consultan `usuarios/{uid}` en Firestore (regla entre servicios); en el primer despliegue la CLI pide autorizar a Storage a leer Firestore: responder que sí.
   Debe terminar con «Deploy complete!» y listar estas funciones: `alFinalizarViaje`, `crearUsuario`, `cambiarActivo`, `cambiarUniversidades`, `generarViajesNocturno`, `alCambiarHorario`, `revisarAvisos`, `alAsignar` y `alCrearViajeAPedido`.
2. **TTL y respaldos** (una sola vez):
   ```bash
   gcloud firestore fields ttls update expiraEn --collection-group=recorrido --enable-ttl
   gcloud firestore backups schedules create --database="(default)" --recurrence=daily --retention=7d
   ```
3. **Primer administrador.** El dueño crea su usuario en la consola de Firebase (Authentication → Agregar usuario). Luego, con una clave de cuenta de servicio guardada en `.secrets/` (nunca en git):
   ```bash
   cd functions
   GOOGLE_APPLICATION_CREDENTIALS=../.secrets/cuenta.json npx tsx scripts/asignar-admin.ts <correo>
   ```
   El administrador debe cerrar sesión y volver a entrar para que el rol se aplique.
4. **Panel web:** `scripts/build-panel.ps1` compila con la clave de `.secrets/maps.txt` (línea `panel=`) y la pone solo en la copia compilada:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\build-panel.ps1
   firebase deploy --only hosting --project prod
   ```
   Resultado esperado: `https://<ID_DEL_PROYECTO>.web.app` con la pantalla de acceso. `firebase.json` sirve `apps/panel/build/web` y reescribe todas las rutas a `/index.html`; la configuración de Firebase la toma de `/__/firebase/init.json` del mismo Hosting.

## Android: compilar e instalar en el Galaxy A07

Una vez:
- Instalar las *Android SDK Command-line Tools* (Android Studio → SDK Manager → SDK Tools, o `sdkmanager "cmdline-tools;latest"`), y luego correr `flutter doctor --android-licenses` y aceptar todo.
- En el teléfono, activar «Opciones de desarrollador» y «Depuración USB».

En Windows, en la terminal donde se compile (variables de entorno para Gradle; Flutter en `C:\src\flutter`, repo en `C:\src\CARPOOL`):

```powershell
New-Item -ItemType Directory -Force C:\Users\Public\gradle-tmp
$env:TEMP="C:\Users\Public\gradle-tmp"; $env:TMP=$env:TEMP
$env:JAVA_TOOL_OPTIONS="-Djdk.net.unixdomain.tmpdir=C:\Users\Public\gradle-tmp"
$env:JAVA_HOME="C:\Program Files\Android\Android Studio\jbr"
$env:PUB_CACHE="C:\src\pub-cache"
cd apps\movil
flutter build apk --release
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Requiere haber corrido antes `flutterfire configure` (genera `google-services.json`) y tener la línea `android=` en `.secrets/maps.txt` (Gradle la pone en el manifiesto al compilar).

## iPhone (en la Mac del dueño)

No se puede hacer desde Windows. Requiere la cuenta de Apple Developer (99 USD al año).

1. Instalar Flutter, Xcode y CocoaPods en la Mac; clonar el repositorio y correr `dart pub get`.
2. `cd apps/movil && flutterfire configure --project=<ID_DEL_PROYECTO> --platforms=ios`. Alternativa: descargar `GoogleService-Info.plist` desde la consola de Firebase y agregarlo a `apps/movil/ios/Runner/` desde Xcode (destino Runner). No se sube a git.
3. Poner la clave de Maps en `apps/movil/ios/Runner/AppDelegate.swift` (`GMSServices.provideAPIKey`).
4. Abrir `apps/movil/ios/Runner.xcworkspace` en Xcode. En *Signing & Capabilities* elegir el equipo de Apple Developer y el identificador `co.transporteu.movil`. Confirmar la capacidad *Background Modes* con **Location updates** y **Remote notifications**, y agregar *Push Notifications*. (`Info.plist` ya declara `UIBackgroundModes` con `location` y `remote-notification`.)
5. En Firebase (Configuración del proyecto → Cloud Messaging) subir la clave APNs de Apple.
6. El `Podfile` en `apps/movil/ios/Podfile` ya trae las macros de `permission_handler` (`PERMISSION_LOCATION=1`, `PERMISSION_NOTIFICATIONS=1`); no hay que tocarlas. Correr `pod install` en `apps/movil/ios` si Xcode lo pide.
7. `flutter build ipa` (desde `apps/movil`) y subir el resultado a App Store Connect con la app *Transporter* de Apple o desde Xcode (Product → Archive → Distribute App). En App Store Connect, activar TestFlight e invitar a los conductores. La revisión de Apple pide justificar el permiso de ubicación «Siempre»: la app lo usa solo en turno, para que el despacho vea al conductor.

## Claves y configuración pendiente

Ninguna clave real está en el repositorio; estos son los lugares donde hay que ponerlas:

| Dónde | Qué poner |
|---|---|
| `.secrets/maps.txt` (ignorado por git) | Una línea `panel=<clave>` y otra `android=<clave>`. No se edita ningún archivo versionado. |
| Panel web | `scripts/build-panel.ps1` pasa `panel=` como `--dart-define=MAPS_KEY` (autocompletado con Places, `apps/panel/lib/comun/datos.dart`) y la pone en `build/web/index.html` (Maps JavaScript); `web/index.html` conserva el marcador `TU_API_KEY_DE_GOOGLE_MAPS` |
| App Android | `apps/movil/android/app/build.gradle.kts` lee `android=` y la pasa al manifiesto (`${MAPS_API_KEY}`); sin el archivo queda el marcador |
| `apps/movil/ios/Runner/AppDelegate.swift` | `GMSServices.provideAPIKey("...")` |
| `google-services.json`, `GoogleService-Info.plist` | Los genera `flutterfire configure` (el panel no necesita archivo: lee la configuración de Hosting) |

**APIs de Google a habilitar** en el proyecto de Google Cloud: Maps JavaScript API, Places API, Maps SDK for Android y Maps SDK for iOS. **Restringir cada clave:** la del panel por referente HTTP (`https://<ID_DEL_PROYECTO>.web.app/*` y el dominio propio, si lo hay); la de Android por nombre de paquete `co.transporteu.movil` y huella SHA-1; la de iOS por identificador de paquete `co.transporteu.movil`. Se recomienda una clave por plataforma.

**Plan Blaze.** Las Cloud Functions, las funciones programadas, el TTL y los respaldos de Firestore requieren el plan Blaze (de pago por uso). El uso previsto es mínimo, normalmente dentro de la capa gratuita, pero hay que activar la facturación y conviene fijar una alerta de presupuesto.

**Google Play.** El permiso `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` puede ser cuestionado en la revisión de Google Play; si lo rechazan, hay que justificarlo (ubicación del conductor en turno) o quitarlo y guiar al conductor para excluir la app del ahorro de batería a mano.

**Aviso de privacidad (Ley 1581).** El texto de `apps/movil/lib/features/acceso/aviso_privacidad.dart` es un borrador: debe revisarlo y aprobarlo el abogado del dueño antes de publicar.
