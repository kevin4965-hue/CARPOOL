# Fase 1 · Panel de despacho y app del conductor — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Que el dueño despache desde un panel web, deje de depender de su memoria para los horarios fijos y vea en un mapa dónde está cada conductor, mientras los conductores registran los tiempos de cada viaje en una app Android/iPhone de la que sale el cobro.

**Architecture:** Monorepo con un *workspace* de Dart: un paquete de dominio en Dart puro (`carpool_core`: estados, cobro, festivos, reglas de tiempo), un paquete Flutter de datos compartido (`carpool_data`: Firestore, Auth y proveedores Riverpod), y dos apps Flutter: `panel` (web) y `movil` (Android/iPhone, con modo conductor y modo despachador). Firebase hace de servidor: Firestore con reglas por rol y universidad, Cloud Functions en TypeScript (cobro al finalizar, generación nocturna de viajes, avisos, alta de usuarios) y FCM. El cobro existe en Dart (vista previa del conductor) y en TypeScript (fuente de verdad); los dos pasan los mismos casos de `compartido/casos_cobro.json`.

**Tech Stack:** Flutter (canal stable, Dart ≥ 3.6 por los *pub workspaces*), Riverpod, go_router, cloud_firestore, firebase_auth, firebase_messaging, cloud_functions, google_maps_flutter, geolocator, url_launcher · Cloud Functions v2 en TypeScript, Node 22, firebase-admin, vitest · Firebase Emulator Suite y `@firebase/rules-unit-testing` · GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-08-transporte-universitario-design.md` (aprobado). Quien ejecute lee el spec y este plan.

## Global Constraints

- Idioma de la interfaz: español. Moneda COP en pesos enteros, sin decimales, mostrada como `$ 62.400`. Zona horaria `America/Bogota` (UTC−5, sin horario de verano).
- Nombre provisional en el código: `transporte_u`. Id de app provisional `co.transporteu.movil` (Android `applicationId` e iOS bundle id). **Antes de la primera publicación en tiendas, el dueño confirma el id**, porque después no se puede cambiar.
- Un solo proyecto de Firebase de producción. Desarrollo y pruebas contra el Emulator Suite. Región de Functions `us-east1`; ubicación de Firestore `us-east1`.
- Una sola organización: todo documento de negocio lleva `orgId` (valor fijo `principal`) y `universidadId`.
- Servicios, con estos nombres guardados: `estudiantes` (Carpool Estudiantes, horarios fijos), `nights` (Carpool Nights, por hora) y `airports` (Carpool Airports, tarifa fija por viaje). Tarifas iniciales por universidad, editables por el admin: Nights `valorHora 60000`, `valorMinutoExtra 1000`; Airports `semana 70000`, `finDeSemanaYFestivo 80000`; Estudiantes `trayectoPorDefecto` (lo define el dueño). Cada viaje copia los valores al crearse; cambiar una tarifa no toca viajes existentes.
- Planes: `semestral`, `mensualidad`, `porViaje`, con `planHasta`. Métodos de pago: `efectivo`, `nequi`, `daviplata`, `transferencia`, `tarjeta`, `mensualidad`, `semestral`.
- Estados de viaje, con estos nombres exactos guardados en Firestore: `pendiente`, `asignado`, `enCamino`, `enElPunto`, `enCurso`, `enEspera`, `finalizado`, `cancelado`.
- Cada cambio de estado guarda `telefonoAt` (hora del teléfono) y `servidorAt` (hora del servidor). El cobro usa `telefonoAt`; si `|telefonoAt − servidorAt| > 120 s` en algún evento, el viaje queda `revisar: true`.
- Ubicación en turno: cada **15 s** en movimiento y cada **60 s** detenido; fuera de turno no se envía nada y se borra `ubicaciones/{uid}`. «Sin señal» si la última posición tiene **más de 3 minutos**.
- Avisos: al conductor al asignarle un viaje y **30 min** antes de la recogida; al despachador si a **15 min** de la recogida el viaje no tiene conductor o no está en `enCamino` o posterior.
- Generación de viajes de horarios fijos: **cada noche** para los **próximos 7 días**. Recorridos de viaje: se borran a los **90 días** (TTL). Festivos: se muestran y se cancelan en bloque a mano; nunca solos.
- Ley 1581 de 2012: el conductor acepta el aviso de privacidad en su primer inicio de sesión; un estudiante solo se puede crear con la casilla «El estudiante autorizó el tratamiento de sus datos» marcada.
- **Entorno Windows del dueño** (la ruta de su usuario tiene espacio y «ñ», lo que rompe Gradle y a veces Flutter):
  - Flutter SDK en `C:\src\flutter`; `PUB_CACHE=C:\src\pub-cache`.
  - El repo se trabaja en `C:\src\CARPOOL` (clon de `https://github.com/kevin4965-hue/CARPOOL.git`).
  - Para compilar Android: `TEMP=TMP=C:\Users\Public\gradle-tmp`, `JAVA_TOOL_OPTIONS=-Djdk.net.unixdomain.tmpdir=C:\Users\Public\gradle-tmp`, `JAVA_HOME=C:\Program Files\Android\Android Studio\jbr`.
  - Teléfono de pruebas: Samsung Galaxy A07 por depuración inalámbrica (`adb pair` / `adb connect`).
- Nunca se suben al repo claves de cuenta de servicio ni `.env`: van en `.secrets/` (ignorado). La clave de Google Maps va restringida por app (Android/iOS) y por dominio (web).

## Review Focus

1. **El conductor pierde la señal o la app se cierra en pleno viaje.** Los cambios de estado quedan en cola y se envían al volver la señal. Al reabrir la app, el cronómetro sigue desde los eventos guardados y no vuelve a cero. → Prueba en la Tarea 16.
2. **Doble toque en el botón del paso.** Un segundo toque mientras se guarda el primero no crea un evento duplicado ni salta un estado. → Prueba en la Tarea 16.
3. **Horarios cerca de la medianoche.** Una recogida a las 19:30 hora Bogotá es `00:30Z` del día siguiente en UTC, pero el viaje pertenece a la fecha de Bogotá. → Prueba en la Tarea 6.
4. **Editar un horario fijo cuando ya existen viajes generados.** Los viajes que el despachador editó a mano (`editadoManual`) no se pisan, y los que ya empezaron no se tocan. → Prueba en la Tarea 6.
5. **Cambio de teléfono o retiro de un conductor.** Al cerrar sesión se borra el token de notificaciones de ese teléfono; un usuario desactivado deja de recibir avisos y no puede entrar. → Pruebas en las Tareas 5, 8 y 15.

---

## Estructura de archivos

```
CARPOOL/
├─ pubspec.yaml                      # workspace: packages/*, apps/*
├─ analysis_options.yaml
├─ firebase.json  .firebaserc  firestore.rules  firestore.indexes.json
├─ compartido/casos_cobro.json       # casos de cobro que pasan Dart y TS
├─ .github/workflows/ci.yml
├─ packages/
│  ├─ carpool_core/                  # Dart puro, sin Flutter ni Firebase
│  │  └─ lib/src/{modelos.dart, estados.dart, cobro.dart, festivos.dart, tiempo.dart, ubicacion.dart, dinero.dart}
│  └─ carpool_data/                  # Flutter: Firestore/Auth/FCM + proveedores Riverpod
│     └─ lib/src/{firebase_init.dart, mapeo.dart, repositorios/*.dart, proveedores.dart, sesion.dart, notificaciones.dart}
├─ apps/
│  ├─ panel/                         # Flutter web
│  │  └─ lib/{main.dart, rutas.dart, features/{hoy,mapa,nuevo_viaje,horarios,catalogos,finalizados,festivos}/...}
│  └─ movil/                         # Flutter Android + iOS
│     └─ lib/{main.dart, rutas.dart, features/{acceso,conductor,despachador}/...}
├─ functions/                        # Cloud Functions TypeScript
│  ├─ src/{index.ts, cobro.ts, planear.ts, avisos.ts, usuarios.ts, fcm.ts, tiempo.ts, tipos.ts}
│  ├─ test/{cobro.test.ts, planear.test.ts, avisos.test.ts, usuarios.test.ts, reglas.test.ts}
│  └─ scripts/asignar-admin.ts
└─ docs/...
```

### Esquema de Firestore (decisión del plan, sigue 6.2 del spec)

| Colección | Id | Campos clave |
|---|---|---|
| `usuarios` | uid | `rol` (`admin`/`despachador`/`conductor`), `nombre`, `universidades: string[]`, `activo`, `tokens: string[]`, `aceptoPrivacidadEn` |
| `universidades` | auto | `nombre`, `ciudad`, `dominioCorreo`, `campus {lat,lng}`, `tarifas {nights {valorHora, valorMinutoExtra}, airports {semana, finDeSemanaYFestivo}, estudiantes {trayectoPorDefecto}}` |
| `estudiantes` | auto | `universidadId`, `nombre`, `telefono`, `direcciones: Lugar[] (con etiqueta)`, `notas`, `plan` (`semestral`/`mensualidad`/`porViaje`), `planHasta?` `"yyyy-MM-dd"`, `metodoPagoHabitual`, `autorizoDatosEn`, `activo` |
| `conductores` | uid | `nombre`, `telefono`, `fotoUrl`, `vehiculo {placa, marca, modelo, color, cupos}`, `universidades: string[]`, `enTurno`, `activo` |
| `ubicaciones` | uid del conductor | `lat`, `lng`, `velocidad`, `at` (hora del servidor), `universidades: string[]` |
| `horarios` | auto | `universidadId`, `estudianteIds`, `dias: int[]` (1 = lunes … 7 = domingo), `horaRecogida` `"HH:mm"`, `origen`, `destino`, `conductorId?`, `desde`/`hasta` `"yyyy-MM-dd"`, `tarifaTrayecto`, `pausado` |
| `viajes` | `{horarioId}_{yyyy-MM-dd}` si es fijo; auto si es a pedido | `universidadId`, `servicio` (`estudiantes`/`nights`/`airports`), `tipo` (`fijo`/`aPedido`), `horarioId?`, `fecha` (Bogotá), `programadoPara` (Timestamp), `estudiantes: [{id, nombre, telefono, notas, plan, planHasta, metodoPagoHabitual}]`, `origen`, `paradas: Lugar[]`, `destino`, `conductorId?`, `conductorNombre?`, `estado`, `tarifa {valorHora, valorMinutoExtra, minutosPactados}` (nights) o `tarifaFija` (airports y estudiantes), `editadoManual`, `avisos {recordatorio, alerta15}`, `cobro?`, `lineas?: [{estudianteId, plan, valor, metodo, estadoPago, ajustadoManual}]`, `revisar` |
| `viajes/{id}/eventos` | auto | `estado`, `telefonoAt`, `servidorAt`, `autorUid` |
| `viajes/{id}/recorrido` | auto | `lat`, `lng`, `at`, `expiraEn` (TTL, +90 días) |

`Lugar = {texto, lat, lng, etiqueta?}`. Los eventos van en subcolección porque `serverTimestamp()` no se puede usar dentro de un arreglo. Los roles y universidades viajan también como *custom claims* (`rol`, `unis`) para las reglas.

### Reglas de cobro (6.7 del spec, interpretación exacta que fija el plan)

- `segEspera` = de `enElPunto` (primer evento) a `enCurso` (primer evento); 0 si falta `enElPunto`.
- `segServicio` = del primer `enCurso` a `finalizado`, **incluidas** las esperas `enEspera`.
- `minutosServicio = ceil(segServicio / 60)`; `minutosEsperaExcedente = ceil(max(0, segEspera − 300) / 60)`; `minutosCobrables` = la suma.
- Nights: `base = round(valorHora × minutosPactados / 60)`; `minutosExtra = max(0, minutosCobrables − minutosPactados)`; `totalViaje = base + minutosExtra × valorMinutoExtra`. Las horas pactadas pueden ser fraccionarias (pasos de 30 min) y se guardan en minutos.
- Airports y Estudiantes: `totalViaje = tarifaFija`; los tiempos se calculan igual. En Airports, `tarifaFija` se propone al crear el viaje con `tarifaAirports` (sábado, domingo o festivo → `finDeSemanaYFestivo`; si no, `semana`) y el despachador la puede cambiar. En Estudiantes, sale de `tarifaTrayecto` del horario.
- Líneas: un estudiante queda cubierto si su plan es `semestral` o `mensualidad`, el servicio es `estudiantes` y `fecha <= planHasta` (decisión del plan: los planes no cubren Nights ni Airports, y un plan vencido paga). Quien queda cubierto tiene `valor 0`, `metodo` igual a su plan, `estadoPago pagado`. El `totalViaje` se reparte en partes iguales entre quienes pagan: `floor(total / n)` y el sobrante, de a 1 peso, a los primeros en el orden de `estudiantes`. Si nadie paga, todas las líneas valen 0.
- `revisar = true` si algún evento tiene `|telefonoAt − servidorAt| > 120 s`.

---

## Hito A · Base del repo y dominio

### Task 0: Herramientas, workspace y CI

**Files:**
- Create: `pubspec.yaml`, `analysis_options.yaml`, `.gitignore`, `firebase.json`, `.firebaserc`, `.github/workflows/ci.yml`, `packages/carpool_core/pubspec.yaml`, `functions/package.json`, `functions/tsconfig.json`, `functions/vitest.config.ts`
- Modify: `README.md` (sección «Cómo correrlo»)

**Interfaces:**
- Produces: workspace con `carpool_core` (Dart puro, dependencia `test`) y `functions/` (scripts `npm run build`, `npm test`, `npm run test:reglas`); emuladores de Auth, Firestore, Functions y Hosting en `firebase.json`.

- [ ] **Step 1: Instalar herramientas.** Flutter stable en `C:\src\flutter`, en el PATH; `PUB_CACHE=C:\src\pub-cache`; `npm i -g firebase-tools`. Clonar el repo en `C:\src\CARPOOL`.
  Run: `flutter doctor` → Expected: Android toolchain y Chrome en ✓ (Xcode solo aparece en la Mac).
- [ ] **Step 2: Acciones del dueño (no las hace el agente).** Crear el proyecto de Firebase en la consola, plan Blaze con alerta de presupuesto en 5 USD, Firestore en `us-east1`, activar Auth con correo y contraseña. Crear la clave de Google Maps (Maps SDK Android/iOS, Maps JavaScript API, Places API New). Anotar el id del proyecto en `.firebaserc`.
- [ ] **Step 3: Crear el workspace** (`pubspec.yaml` raíz con `workspace: [packages/carpool_core, packages/carpool_data, apps/panel, apps/movil]`, aunque los tres últimos se crean en tareas siguientes: añadir cada uno al crearlo) y `functions/` con TypeScript estricto y vitest. `.gitignore` incluye `.secrets/`, `functions/lib/`, `**/build/`, `.dart_tool/`, `**/google-services.json`, `**/GoogleService-Info.plist`, `**/firebase_options.dart`.
- [ ] **Step 4: CI** en `.github/workflows/ci.yml`: trabajos `dart` (`dart test` en `packages/carpool_core`), `flutter` (`flutter analyze` y `flutter test` en paquetes y apps que existan) y `functions` (`npm ci`, `npm test`, `npm run test:reglas` con `firebase emulators:exec`).
- [ ] **Step 5: Verificar.** Run: `dart test packages/carpool_core` (con una prueba trivial) y `npm test --prefix functions` → Expected: ambos PASS.
- [ ] **Step 6: Commit** `chore: workspace Flutter/Dart, Functions y CI`.

### Task 1: Modelos y máquina de estados (`carpool_core`)

**Files:**
- Create: `packages/carpool_core/lib/carpool_core.dart`, `lib/src/modelos.dart`, `lib/src/estados.dart`, `lib/src/dinero.dart`, `lib/src/tiempo.dart`
- Test: `packages/carpool_core/test/estados_test.dart`, `test/modelos_test.dart`, `test/tiempo_test.dart`

**Interfaces:**
- Produces:
  - `enum EstadoViaje { pendiente, asignado, enCamino, enElPunto, enCurso, enEspera, finalizado, cancelado }`; `enum Servicio { estudiantes, nights, airports }`; `enum TipoViaje { fijo, aPedido }`; `enum Plan { semestral, mensualidad, porViaje }`; `enum MetodoPago { efectivo, nequi, daviplata, transferencia, tarjeta, mensualidad, semestral }`; `enum EstadoPago { pendiente, pagado }`; `enum Rol { admin, despachador, conductor }`; `enum EstadoConductor { fueraDeTurno, disponible, asignado, enViaje }`. Se guardan con `.name`.
  - Clases inmutables con `fromMap(Map<String,dynamic>)`/`toMap()` (fechas como `DateTime` UTC; la conversión a `Timestamp` la hace `carpool_data`): `Lugar`, `Universidad`, `Tarifas {TarifaNights nights; TarifaAirports airports; TarifaEstudiantes estudiantes}`, `TarifaNights {int valorHora; int valorMinutoExtra}`, `TarifaAirports {int semana; int finDeSemanaYFestivo}`, `TarifaEstudiantes {int trayectoPorDefecto}`, `Tarifas.iniciales` (60000/1000, 70000/80000, 0), `Estudiante`, `Conductor`, `Vehiculo`, `Horario`, `EstudianteEnViaje`, `Viaje`, `EventoViaje {EstadoViaje estado; DateTime telefonoAt; DateTime? servidorAt}`, `LineaCobro`, `ResultadoCobro`, `Ubicacion`.
  - `List<EstadoViaje> accionesConductor(EstadoViaje actual)` — `asignado→[enCamino]`, `enCamino→[enElPunto]`, `enElPunto→[enCurso]`, `enCurso→[enEspera, finalizado]`, `enEspera→[enCurso, finalizado]`, resto `[]`.
  - `bool puedeCancelar(EstadoViaje e)` — verdadero para `pendiente`, `asignado`, `enCamino`, `enElPunto`.
  - `EstadoConductor estadoConductor({required bool enTurno, required List<Viaje> viajesDeHoy})`.
  - `String formatoPesos(int pesos)` → `"$ 62.400"`.
  - `String fechaBogota(DateTime instante)` → `"yyyy-MM-dd"`; `DateTime instanteBogota(String fecha, String horaHHmm)` → `DateTime` UTC.

- [ ] **Step 1: Escribir las pruebas que fallan**

```dart
test('acciones del conductor siguen el orden del spec', () {
  expect(accionesConductor(EstadoViaje.asignado), [EstadoViaje.enCamino]);
  expect(accionesConductor(EstadoViaje.enCurso), [EstadoViaje.enEspera, EstadoViaje.finalizado]);
  expect(accionesConductor(EstadoViaje.enEspera), [EstadoViaje.enCurso, EstadoViaje.finalizado]);
  expect(accionesConductor(EstadoViaje.finalizado), isEmpty);
  expect(accionesConductor(EstadoViaje.pendiente), isEmpty);
});
test('no se cancela un viaje en curso', () {
  expect(puedeCancelar(EstadoViaje.enCurso), isFalse);
  expect(puedeCancelar(EstadoViaje.enElPunto), isTrue);
});
test('estado del conductor', () {
  expect(estadoConductor(enTurno: false, viajesDeHoy: [viaje(EstadoViaje.enCurso)]), EstadoConductor.fueraDeTurno);
  expect(estadoConductor(enTurno: true, viajesDeHoy: [viaje(EstadoViaje.enEspera)]), EstadoConductor.enViaje);
  expect(estadoConductor(enTurno: true, viajesDeHoy: [viaje(EstadoViaje.asignado)]), EstadoConductor.asignado);
  expect(estadoConductor(enTurno: true, viajesDeHoy: [viaje(EstadoViaje.finalizado)]), EstadoConductor.disponible);
});
test('pesos colombianos', () {
  expect(formatoPesos(62400), r'$ 62.400');
  expect(formatoPesos(1250000), r'$ 1.250.000');
  expect(formatoPesos(0), r'$ 0');
});
test('hora Bogotá cerca de medianoche', () {
  expect(instanteBogota('2026-12-14', '19:30'), DateTime.utc(2026, 12, 15, 0, 30));
  expect(fechaBogota(DateTime.utc(2026, 12, 15, 0, 30)), '2026-12-14');
});
test('Viaje ida y vuelta por toMap/fromMap conserva todos los campos', () { /* viaje a pedido con 2 estudiantes, paradas y tarifa */ });
```

- [ ] **Step 2: Correr** `dart test packages/carpool_core` → Expected: FAIL (símbolos no definidos).
- [ ] **Step 3: Implementar** los tipos y funciones de *Produces*. `viaje(...)` es un ayudante de prueba en `test/ayudantes.dart`.
- [ ] **Step 4: Correr** `dart test packages/carpool_core` → Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): modelos, estados del viaje y hora de Bogotá`.

### Task 2: Cálculo del cobro en Dart y casos compartidos

**Files:**
- Create: `compartido/casos_cobro.json`, `packages/carpool_core/lib/src/cobro.dart`
- Test: `packages/carpool_core/test/cobro_test.dart`

**Interfaces:**
- Consumes: `EventoViaje`, `EstudianteEnViaje`, `TipoViaje`, `Plan` (Task 1).
- Produces:
  - `class ViajeParaCobro {Servicio servicio; String fecha; int? valorHora; int? valorMinutoExtra; int? minutosPactados; int? tarifaFija; List<EventoViaje> eventos; List<EstudianteEnViaje> estudiantes;}` (`valorHora`/`valorMinutoExtra`/`minutosPactados` para `nights`; `tarifaFija` para `airports` y `estudiantes`).
  - `ResultadoCobro calcularCobro(ViajeParaCobro v)` con `segundosServicio, minutosServicio, minutosEsperaExcedente, minutosCobrables, minutosExtra, totalViaje, List<LineaCobro> lineas (estudianteId, plan, valor), bool revisar`. Lanza `StateError` si no hay evento `finalizado` o `enCurso`.
  - Formato de `casos_cobro.json`: lista de `{nombre, entrada: {servicio, fecha, valorHora?, valorMinutoExtra?, minutosPactados?, tarifaFija?, eventos: [{estado, telefonoAt, servidorAt}], estudiantes: [{id, plan, planHasta?}]}, esperado: {minutosServicio, minutosEsperaExcedente, minutosCobrables, minutosExtra, totalViaje, lineas: [{estudianteId, valor}], revisar}}`, fechas ISO‑8601 UTC.

- [ ] **Step 1: Escribir `compartido/casos_cobro.json`** con estos casos (Nights con valorHora 60000 y valorMinutoExtra 1000 salvo que se diga otra cosa; `fecha` 2026-12-14 y `planHasta` 2027-06-30 salvo que se diga otra cosa):

| nombre | entrada | esperado |
|---|---|---|
| `minimo_pactado` | nights, 120 min pactados, espera 3 min, servicio 1 h 50 min | servicio 110, cobrables 110, extra 0, total 120000 |
| `minuto_empezado` | nights, 120 pactados, espera 4 min, servicio 7400 s | servicio 124, extra 4, total 124000 |
| `espera_con_cortesia` | nights, 120 pactados, espera 430 s, servicio 7200 s | excedente 3, cobrables 123, extra 3, total 123000 |
| `espera_justo_5` | nights, 120 pactados, espera 300 s, servicio 7200 s | excedente 0, total 120000 |
| `hora_y_media` | nights, 90 pactados, servicio 95 min | base 90000, extra 5, total 95000 |
| `paradas_cuentan` | nights, 120 pactados; `enCurso` 0:00, `enEspera` 0:40, `enCurso` 1:10, `finalizado` 2:10 | servicio 130, extra 10, total 130000 |
| `reparto_con_sobrante` | nights, 60 pactados, valorHora 50000, servicio 60 min, 3 estudiantes `porViaje` | total 50000, líneas 16667, 16667, 16666 |
| `plan_no_cubre_nights` | nights, 120 pactados, servicio 120 min, A `semestral`, B `porViaje` | líneas 60000 y 60000 |
| `airports_compartido` | airports, tarifaFija 80000, servicio 50 min, A `semestral`, B `porViaje` | total 80000, líneas 40000 y 40000 |
| `estudiantes_sin_plan` | estudiantes, tarifaFija 12000, 1 estudiante `porViaje` | total 12000, línea 12000 |
| `estudiantes_mixto` | estudiantes, 12000, A `semestral`, B `porViaje` | líneas A 0, B 12000 |
| `estudiantes_todos_con_plan` | estudiantes, 12000, A `mensualidad`, B `semestral` | líneas 0 y 0 |
| `plan_vencido_paga` | estudiantes, 12000, A `semestral` con `planHasta` 2026-12-13, B `semestral` vigente | líneas A 12000, B 0 |
| `revisar_121s` | caso `minimo_pactado` con un evento cuyo `servidorAt` va 121 s después de `telefonoAt` | `revisar: true` |
| `no_revisar_120s` | mismo, con 120 s | `revisar: false` |

- [ ] **Step 2: Escribir la prueba** que lee el JSON y compara cada caso:

```dart
final casos = jsonDecode(File('../../compartido/casos_cobro.json').readAsStringSync()) as List;
for (final c in casos) {
  test(c['nombre'], () {
    final r = calcularCobro(viajeParaCobroDesdeJson(c['entrada']));
    final e = c['esperado'];
    for (final k in ['minutosServicio','minutosEsperaExcedente','minutosCobrables','minutosExtra','totalViaje','revisar']) {
      if (e.containsKey(k)) expect(r.toMap()[k], e[k], reason: k);
    }
    if (e.containsKey('lineas')) expect(r.lineas.map((l) => l.valor).toList(), (e['lineas'] as List).map((l) => l['valor']).toList());
  });
}
test('sin finalizado lanza StateError', () => expect(() => calcularCobro(sinFinalizado), throwsStateError));
```

- [ ] **Step 3: Correr** `dart test packages/carpool_core/test/cobro_test.dart` → Expected: FAIL.
- [ ] **Step 4: Implementar `calcularCobro`** siguiendo «Reglas de cobro» de este plan.
- [ ] **Step 5: Correr** → Expected: PASS (15 casos + error).
- [ ] **Step 6: Commit** `feat(core): cálculo del cobro con casos compartidos`.

### Task 3: Festivos de Colombia (`carpool_core`)

**Files:**
- Create: `packages/carpool_core/lib/src/festivos.dart`
- Test: `packages/carpool_core/test/festivos_test.dart`

**Interfaces:**
- Produces: `List<Festivo> festivosColombia(int anio)` con `Festivo {String fecha /*yyyy-MM-dd*/; String nombre}`, ordenada; `bool esFestivo(String fecha)`; `int tarifaAirports(TarifaAirports t, String fecha)`: `finDeSemanaYFestivo` si la fecha es sábado, domingo o festivo; si no, `semana`.

- [ ] **Step 1: Prueba que falla** — 2026 debe dar exactamente estas 18 fechas:

```dart
expect(festivosColombia(2026).map((f) => f.fecha), [
  '2026-01-01','2026-01-12','2026-03-23','2026-04-02','2026-04-03','2026-05-01',
  '2026-05-18','2026-06-08','2026-06-15','2026-06-29','2026-07-20','2026-08-07',
  '2026-08-17','2026-10-12','2026-11-02','2026-11-16','2026-12-08','2026-12-25']);
expect(esFestivo('2026-04-03'), isTrue);
expect(esFestivo('2026-04-06'), isFalse);
const t = TarifaAirports(semana: 70000, finDeSemanaYFestivo: 80000);
expect(tarifaAirports(t, '2026-12-14'), 70000); // lunes
expect(tarifaAirports(t, '2026-12-12'), 80000); // sábado
expect(tarifaAirports(t, '2026-12-13'), 80000); // domingo
expect(tarifaAirports(t, '2026-12-08'), 80000); // martes festivo
```

- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar** (Ley 51 de 1983): fijos 1 ene, 1 may, 20 jul, 7 ago, 8 dic, 25 dic; trasladados al lunes siguiente si no caen en lunes: 6 ene, 19 mar, 29 jun, 15 ago, 12 oct, 1 nov, 11 nov; según Pascua (algoritmo gregoriano anónimo): Jueves Santo P−3, Viernes Santo P−2, Ascensión P+43, Corpus Christi P+64, Sagrado Corazón P+71.
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(core): festivos de Colombia y tarifa de Airports`.

## Hito B · Servidor (Functions y reglas)

### Task 4: Cobro en el servidor

**Files:**
- Create: `functions/src/tipos.ts`, `functions/src/tiempo.ts`, `functions/src/cobro.ts`, `functions/src/index.ts`
- Test: `functions/test/cobro.test.ts`, `functions/test/cobro.trigger.test.ts`

**Interfaces:**
- Consumes: `compartido/casos_cobro.json` (Task 2), esquema de `viajes` y `viajes/{id}/eventos`.
- Produces:
  - `calcularCobro(v: ViajeParaCobro): ResultadoCobro` (mismos nombres de campo que Dart).
  - Trigger `alFinalizarViaje` (`onDocumentUpdated('viajes/{id}')`): cuando `estado` pasa a `finalizado` y el viaje no tiene `cobro`, lee los eventos ordenados por `telefonoAt` y escribe `cobro`, `lineas` (`metodo` = `metodoPagoHabitual` del estudiante, o su plan (`semestral`/`mensualidad`) si el plan lo cubre; `estadoPago` `pagado` si vale 0, si no `pendiente`; `ajustadoManual: false`) y `revisar`.

- [ ] **Step 1: Prueba unitaria** que recorre `casos_cobro.json` igual que en Dart (vitest, `describe.each`).
- [ ] **Step 2: Prueba del trigger** con el emulador: crear viaje y eventos, pasar a `finalizado`, esperar y leer el documento.

```ts
expect(viaje.cobro.totalViaje).toBe(124000); // caso minuto_empezado
expect(viaje.lineas).toEqual([{ estudianteId: 'e1', plan: 'porViaje', valor: 124000, metodo: 'efectivo', estadoPago: 'pendiente', ajustadoManual: false }]);
// segunda actualización del viaje ya finalizado no recalcula
```

- [ ] **Step 3: Correr** `npm test --prefix functions` → FAIL.
- [ ] **Step 4: Implementar** `calcularCobro` y el trigger.
- [ ] **Step 5: Correr** → PASS.
- [ ] **Step 6: Commit** `feat(functions): cobro al finalizar el viaje`.

### Task 5: Usuarios y token de notificaciones

**Files:**
- Create: `functions/src/usuarios.ts`, `functions/src/fcm.ts`, `functions/scripts/asignar-admin.ts`
- Test: `functions/test/usuarios.test.ts`, `functions/test/fcm.test.ts`

**Interfaces:**
- Produces:
  - Callable `crearUsuario({email, password, nombre, rol: 'despachador'|'conductor', universidades: string[], telefono?, vehiculo?})` → `{uid}`. Solo `rol == 'admin'` en el token. Crea el usuario de Auth, pone *claims* `{rol, unis}`, escribe `usuarios/{uid}` y, si es conductor, `conductores/{uid}` con `enTurno: false, activo: true`.
  - Callable `cambiarActivo({uid, activo})`: solo admin; deshabilita o habilita en Auth, actualiza `activo` y, al desactivar, vacía `usuarios/{uid}.tokens` y revoca sesiones.
  - `enviarA(uids: string[], msg: {titulo, cuerpo, datos})`: envía a todos los tokens de esos usuarios activos y quita de `tokens` los que FCM responda como inválidos.
  - Script `npx tsx scripts/asignar-admin.ts <email>`: con `GOOGLE_APPLICATION_CREDENTIALS=.secrets/cuenta.json`, pone `{rol: 'admin', unis: []}` a un usuario que el dueño creó en la consola, y crea `usuarios/{uid}`.

- [ ] **Step 1: Pruebas que fallan** (emulador): un despachador que llama `crearUsuario` recibe `permission-denied`; el admin crea un conductor y aparecen los *claims* y `conductores/{uid}`; `cambiarActivo(false)` deja `disabled: true` y `tokens: []`; `enviarA` borra un token marcado inválido (FCM simulado).
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(functions): alta y baja de usuarios, envío de notificaciones`.

### Task 6: Generación de viajes de horarios fijos

**Files:**
- Create: `functions/src/planear.ts`
- Modify: `functions/src/index.ts`
- Test: `functions/test/planear.test.ts`

**Interfaces:**
- Consumes: `instanteBogota`/`fechaBogota` equivalentes en `functions/src/tiempo.ts`.
- Produces:
  - `planearViajes(horarios: Horario[], ahora: Date, dias: number, existentes: ViajeExistente[]): Plan` con `Plan = {crear: ViajeNuevo[], actualizar: {id: string, cambios: Partial<ViajeNuevo>}[], cancelar: string[]}`. Función pura.
  - Programada `generarViajesNocturno`: `0 2 * * *`, zona `America/Bogota`, 7 días, todos los horarios.
  - Trigger `alCambiarHorario` (`onDocumentWritten('horarios/{id}')`): replanea solo ese horario, 7 días.
- Reglas de `planearViajes`:
  - Para cada fecha Bogotá de hoy a hoy+dias−1 y cada horario no pausado, con la fecha dentro de `[desde, hasta]` y su día de la semana en `dias`, el id es `${horarioId}_${fecha}`.
  - Si el viaje no existe y `programadoPara > ahora`, se crea con `servicio: 'estudiantes'`, `tipo: 'fijo'`, `estado` `asignado` si hay `conductorId` o `pendiente` si no, `tarifaFija` = `tarifaTrayecto` del horario y los estudiantes (con `plan` y `planHasta`) copiados del horario y de sus fichas.
  - Si existe, está en `pendiente`/`asignado` y no tiene `editadoManual`, se actualiza lo que cambió.
  - Si existe un viaje del horario en `pendiente`/`asignado`, sin `editadoManual`, para una fecha que ya no corresponde (pausado, día quitado, fuera de vigencia o horario borrado), se cancela.
  - Nunca se tocan viajes en otro estado.

- [ ] **Step 1: Pruebas que fallan**

```ts
it('fecha Bogotá cerca de medianoche', () => {
  const p = planearViajes([horario({ dias: [1], horaRecogida: '19:30' })], new Date('2026-12-14T12:00:00Z'), 7, []);
  expect(p.crear[0].id).toBe('h1_2026-12-14');
  expect(p.crear[0].programadoPara.toISOString()).toBe('2026-12-15T00:30:00.000Z');
});
it('genera solo los días de la semana y dentro de la vigencia', ...);   // lunes y miércoles, hasta el miércoles → 2 viajes
it('sin conductor queda pendiente', ...);
it('no crea viajes cuya hora ya pasó', ...);
it('respeta editadoManual al cambiar la hora', ...);                   // actualizar vacío para ese id
it('no toca un viaje enCurso aunque el horario se pause', ...);
it('pausar cancela los pendientes y asignados futuros', ...);
it('es idempotente: correrlo dos veces no crea duplicados', ...);
```

- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar** `planearViajes`, la función programada y el trigger (aplican el `Plan` en lotes de 400 escrituras).
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(functions): viajes de horarios fijos para los próximos 7 días`.

### Task 7: Avisos de asignación, recordatorio y alerta

**Files:**
- Create: `functions/src/avisos.ts`
- Modify: `functions/src/index.ts`
- Test: `functions/test/avisos.test.ts`

**Interfaces:**
- Consumes: `enviarA` (Task 5).
- Produces:
  - `decidirAvisos(v: {programadoPara: Date, estado, conductorId?, avisos}, ahora: Date): {recordatorio: boolean, alerta15: boolean}` (pura).
  - Programada `revisarAvisos` cada 1 minuto: viajes con `programadoPara` entre ahora y ahora+31 min, en `pendiente`/`asignado`/`enCamino`. Recordatorio al conductor; alerta a los despachadores con esa universidad y a los admins. Marca `avisos.recordatorio`/`avisos.alerta15` en `true`.
  - Trigger `alAsignar` (`onDocumentUpdated('viajes/{id}')`): si cambia `conductorId` a un valor no nulo y el viaje no está terminado, avisa al conductor nuevo. Los viajes creados por la generación nocturna con el conductor habitual **no** avisan al crearse (evita 7 avisos por horario cada noche; decisión del plan). Los viajes a pedido creados con conductor sí avisan (trigger `alCrearViajeAPedido`, `onDocumentCreated` con `tipo == 'aPedido'`).
- Textos:
  - Asignación: «Nuevo viaje: {hora} · {estudiante}».
  - Recordatorio: «En 30 min recoges a {estudiante} en {origen.texto}».
  - Alerta: «Sin conductor a 15 min: {hora} · {estudiante}» o «{conductor} no ha salido: {hora} · {estudiante}».

- [ ] **Step 1: Pruebas que fallan**

```ts
const t = new Date('2026-12-14T13:00:00Z');
expect(decidirAvisos({ programadoPara: addMin(t, 30), estado: 'asignado', conductorId: 'c1', avisos: {} }, t)).toEqual({ recordatorio: true, alerta15: false });
expect(decidirAvisos({ programadoPara: addMin(t, 31), estado: 'asignado', conductorId: 'c1', avisos: {} }, t).recordatorio).toBe(false);
expect(decidirAvisos({ programadoPara: addMin(t, 15), estado: 'pendiente', avisos: {} }, t)).toEqual({ recordatorio: false, alerta15: true });
expect(decidirAvisos({ programadoPara: addMin(t, 15), estado: 'enCamino', conductorId: 'c1', avisos: { recordatorio: true } }, t).alerta15).toBe(false);
expect(decidirAvisos({ programadoPara: addMin(t, 10), estado: 'asignado', conductorId: 'c1', avisos: { recordatorio: true, alerta15: true } }, t)).toEqual({ recordatorio: false, alerta15: false });
```
  Y con el emulador: reasignar un viaje dispara un envío al nuevo conductor; crear un viaje fijo con conductor no dispara nada.
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(functions): avisos de asignación, 30 min y 15 min`.

### Task 8: Reglas de seguridad, índices y TTL

**Files:**
- Create: `firestore.rules`, `firestore.indexes.json`
- Test: `functions/test/reglas.test.ts`

**Interfaces:**
- Consumes: *claims* `rol`, `unis` (Task 5); `accionesConductor` (Task 1), que las reglas copian como mapa.
- Produces:
  - **Admin:** lee y escribe todo excepto `viajes/{id}/eventos`, que solo se crean.
  - **Despachador:** lee y escribe `estudiantes`, `horarios` y `viajes` con `universidadId in token.unis`. Lee `conductores` y `ubicaciones` cuyas `universidades` tengan alguna en común. Lee `universidades`. No escribe `usuarios`, `conductores` ni `universidades`.
  - **Conductor:**
    - Lee `viajes` donde `conductorId == uid` y sus eventos.
    - En su viaje actualiza **solo** `estado` y `actualizadoEn`, y solo si el paso está en el mapa `asignado→[enCamino]`, `enCamino→[enElPunto]`, `enElPunto→[enCurso]`, `enCurso→[enEspera, finalizado]`, `enEspera→[enCurso, finalizado]`.
    - Crea eventos con `autorUid == uid`, `servidorAt == request.time` y `estado == getAfter(viaje).estado`.
    - Escribe y borra `ubicaciones/{uid}`; crea `recorrido` en su viaje; actualiza `conductores/{uid}.enTurno`.
  - **Todos:** leen su `usuarios/{uid}` y solo actualizan `tokens` y `aceptoPrivacidadEn`. Un usuario con `activo == false` no lee nada (se consulta `usuarios/{uid}`).
  - Índices: `viajes (conductorId, programadoPara)`, `viajes (universidadId, fecha, programadoPara)`, `viajes (estado, programadoPara)`, `viajes (universidadId, estado, programadoPara)`.

- [ ] **Step 1: Pruebas que fallan** con `@firebase/rules-unit-testing`:
  - el despachador de U1 no lee un viaje de U2 (anti-objetivo del spec);
  - el despachador de U1 no lee la ubicación de un conductor que solo opera en U2;
  - el conductor A no lee el viaje del conductor B;
  - el conductor no salta de `asignado` a `enCurso`;
  - el conductor no cambia `lineas` ni `conductorId`;
  - un evento con `servidorAt` distinto de `request.time` se rechaza;
  - el conductor en `enCurso` puede pasar a `enEspera` y volver;
  - un usuario desactivado no lee sus viajes;
  - el despachador no puede crear usuarios ni cambiar la tarifa de una universidad.
- [ ] **Step 2: Correr** `npm run test:reglas --prefix functions` → FAIL.
- [ ] **Step 3: Escribir** reglas e índices.
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat: reglas de seguridad por rol y universidad`.

## Hito C · Datos compartidos y panel web

### Task 9: Paquete `carpool_data`

**Files:**
- Create: `packages/carpool_data/` (Flutter package), `lib/carpool_data.dart`, `lib/src/firebase_init.dart`, `lib/src/mapeo.dart`, `lib/src/sesion.dart`, `lib/src/notificaciones.dart`, `lib/src/proveedores.dart`, `lib/src/repositorios/{viajes,estudiantes,conductores,horarios,universidades,ubicaciones,usuarios}_repo.dart`
- Test: `packages/carpool_data/test/*_test.dart` con `fake_cloud_firestore`

**Interfaces:**
- Consumes: modelos de `carpool_core`.
- Produces:
  - `Future<void> iniciarFirebase({bool usarEmulador = const bool.fromEnvironment('USAR_EMULADOR')})`.
  - `Sesion {String uid; Rol rol; List<String> universidades; bool activo}` y `sesionProvider: StreamProvider<Sesion?>` (lee los *claims* y `usuarios/{uid}`).
  - `ViajesRepo`:
    - `Stream<List<Viaje>> delDia(String fecha, List<String> unis)`
    - `Stream<List<Viaje>> delConductor(String uid, {required DateTime desde})`
    - `Future<String> crearAPedido(Viaje v)`
    - `Future<void> asignar(String viajeId, String? conductorId, String? conductorNombre)` (pasa `pendiente↔asignado`; si el viaje es fijo, marca `editadoManual: true`)
    - `Future<void> editar(String id, Map<String,dynamic> cambios)` (marca `editadoManual: true`)
    - `Future<void> cancelar(String id)`
    - `Future<void> cancelarDelDia(String fecha, List<String> unis)` (solo los que cumplen `puedeCancelar`)
    - `Future<void> cambiarEstado(String id, EstadoViaje nuevo, DateTime telefonoAt)` (lote: actualiza `estado` y crea el evento con `servidorAt: serverTimestamp`)
    - `Stream<List<EventoViaje>> eventos(String id)`
    - `Stream<List<Viaje>> finalizados(DateTime desde, DateTime hasta, List<String> unis)`
    - `Future<void> ajustarLinea(String id, String estudianteId, {int? valor, MetodoPago? metodo, EstadoPago? estadoPago})`
  - `EstudiantesRepo`, `HorariosRepo`, `UniversidadesRepo`, `ConductoresRepo` con `Stream<List<T>> lista(List<String> unis)`, `crear`, `actualizar` y `desactivar`. `EstudiantesRepo.crear` lanza `ArgumentError` si `autorizoDatosEn == null`.
  - `UbicacionesRepo`: `Stream<List<Ubicacion>> enVivo(List<String> unis)`, `Future<void> publicar(Ubicacion u, {String? viajeId})` (escribe `ubicaciones/{uid}` y, si hay viaje, un punto de `recorrido` con `expiraEn = ahora + 90 días`), `Future<void> borrar(String uid)`.
  - `UsuariosRepo`: `crearUsuario(...)` y `cambiarActivo(...)` (llaman las callables de la Task 5), `registrarToken(String token)`, `quitarToken(String token)`, `aceptarPrivacidad()`.
  - `Notificaciones`: `Future<void> iniciar(UsuariosRepo repo)` (pide permiso, registra el token y escucha su renovación) y `Future<void> alCerrarSesion(UsuariosRepo repo)` (quita el token de este teléfono antes de `signOut`).

- [ ] **Step 1: Pruebas que fallan:**
  - `asignar(id, 'c1', 'Ana')` deja `estado: asignado`; `asignar(id, null, null)` deja `pendiente`;
  - asignar un viaje fijo marca `editadoManual`;
  - `cambiarEstado` escribe el viaje y el evento en el mismo lote;
  - `cancelarDelDia` no cancela un viaje `enCurso`;
  - `EstudiantesRepo.crear` sin autorización lanza `ArgumentError`;
  - `alCerrarSesion` quita el token antes de cerrar la sesión.
- [ ] **Step 2: Correr** `flutter test packages/carpool_data` → FAIL.
- [ ] **Step 3: Implementar.** El mapeo `Timestamp↔DateTime` vive solo en `mapeo.dart`.
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(data): repositorios Firestore y sesión compartidos`.

### Task 10: Panel — esqueleto, acceso y catálogos

**Files:**
- Create: `apps/panel/` (`flutter create --platforms web`), `lib/main.dart`, `lib/rutas.dart`, `lib/features/acceso/login_page.dart`, `lib/features/catalogos/{universidades,estudiantes,conductores,despachadores}_page.dart`, `lib/comun/{marco.dart, formulario_lugar.dart, buscador_direcciones.dart}`
- Test: `apps/panel/test/catalogos_test.dart`

**Interfaces:**
- Consumes: `carpool_data` (Task 9).
- Produces:
  - Rutas `go_router`: `/login`, `/hoy`, `/mapa`, `/nuevo`, `/horarios`, `/finalizados`, `/estudiantes`, `/conductores`, `/universidades`, `/despachadores`. Las tres últimas son solo para admin; un usuario `conductor` ve «Esta cuenta es de conductor: usa la app móvil».
  - `BuscadorDirecciones` (interfaz): `Future<List<Sugerencia>> sugerencias(String texto, {LatLng? cerca})` y `Future<Lugar> detalle(String placeId)`. Implementación con Places API (New), sesgada a la ciudad de la universidad.
  - `FormularioLugar`: campo con autocompletado que devuelve `Lugar`.
- Pantallas:
  - Universidades y **Tarifas** (solo admin): por universidad, los valores de Nights (hora y minuto extra), Airports (semana y fin de semana/festivo) y el trayecto por defecto de Estudiantes, con `Tarifas.iniciales` al crear la universidad. Al guardar se muestra «Los nuevos valores aplican a los viajes que se creen desde ahora».
  - Estudiantes: plan (`semestral`, `mensualidad`, `por viaje`) con su fecha de vencimiento; la lista marca «Plan vencido» si `planHasta` ya pasó. Método habitual con todas las opciones, incluido efectivo.
  - Estudiantes: buscar por nombre o teléfono, direcciones guardadas, plan, método habitual y la casilla obligatoria de autorización.
  - Conductores: crea la cuenta con `crearUsuario`, con vehículo, universidades y foto (se sube a Firebase Storage en `conductores/{uid}.jpg`; `storage.rules` permite escribir solo al admin y leer a admin y despachadores).
  - Despachadores: crear, asignar universidades y desactivar.

- [ ] **Step 1: Pruebas de widget que fallan:**
  - guardar un estudiante sin la casilla de autorización muestra «Falta la autorización de datos» y no llama al repo;
  - un despachador no ve los menús «Universidades» ni «Tarifas»;
  - el admin cambia la hora de Nights a 65000 y se llama `UniversidadesRepo.actualizar` con `tarifas.nights.valorHora: 65000`; un viaje ya creado conserva su `tarifa.valorHora` (prueba con `fake_cloud_firestore`);
  - un conductor que entra al panel ve el aviso de la app móvil.
- [ ] **Step 2: Correr** `flutter test apps/panel` → FAIL.
- [ ] **Step 3: Implementar.** El script de Maps JS va en `web/index.html`; la clave se pasa con `--dart-define=MAPS_KEY`.
- [ ] **Step 4: Correr** → PASS. Además, `flutter run -d chrome --dart-define=USAR_EMULADOR=true`: crear una universidad, un conductor y un estudiante.
- [ ] **Step 5: Commit** `feat(panel): acceso, navegación y catálogos`.

### Task 11: Panel — horarios fijos y festivos

**Files:**
- Create: `apps/panel/lib/features/horarios/{horarios_page.dart, horario_form.dart, calendario_semanal.dart}`, `apps/panel/lib/features/festivos/festivos_banner.dart`
- Test: `apps/panel/test/horarios_test.dart`

**Interfaces:**
- Consumes: `HorariosRepo`, `ViajesRepo.cancelarDelDia`, `festivosColombia`/`esFestivo` (Task 3).
- Produces:
  - Lista y calendario semanal de horarios; formulario con estudiantes, días, hora, origen y destino, conductor habitual, vigencia y tarifa por trayecto; botón Pausar/Reanudar.
  - `FestivosBanner` en «Hoy» y en el calendario: si hay un festivo en los próximos 7 días, «{fecha}: {nombre}. {n} viajes programados» con el botón «Cancelar viajes de ese día» y confirmación.

- [ ] **Step 1: Pruebas que fallan:**
  - el formulario no guarda si no hay días o si `hasta < desde`;
  - con un festivo a 3 días el banner aparece con el número de viajes, y al confirmar se llama `cancelarDelDia(fecha, unis)`;
  - sin festivos próximos no aparece.
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS. En el emulador, crear un horario lunes a viernes y comprobar que el trigger de la Task 6 genera los viajes de la semana.
- [ ] **Step 5: Commit** `feat(panel): horarios fijos y festivos`.

### Task 12: Panel — «Hoy», asignación y nuevo viaje a pedido

**Files:**
- Create: `apps/panel/lib/features/hoy/{hoy_page.dart, linea_tiempo.dart, tarjeta_viaje.dart, alertas.dart}`, `apps/panel/lib/features/nuevo_viaje/nuevo_viaje_page.dart`
- Test: `apps/panel/test/hoy_test.dart`, `apps/panel/test/nuevo_viaje_test.dart`

**Interfaces:**
- Consumes: `ViajesRepo`, `ConductoresRepo`, `EstudiantesRepo`, `UniversidadesRepo`, `FormularioLugar`.
- Produces:
  - **Hoy:**
    - Arriba, la franja «Sin asignar».
    - Debajo, una fila por conductor con sus viajes en una línea de tiempo de 5:00 a 24:00.
    - Asignar o reasignar tocando la tarjeta y eligiendo el conductor, o arrastrándola a su fila.
    - Las tarjetas a ≤ 15 min sin conductor o sin `enCamino` se marcan en rojo (misma condición que `decidirAvisos`).
    - Selector de fecha.
  - **Nuevo viaje** (`/nuevo`, atajo de teclado `N` desde «Hoy»), pensado para cargar un pedido en menos de 30 s:
    - Busca al estudiante por nombre o teléfono; al elegirlo, la recogida se llena con su dirección «Casa».
    - Servicio: **Nights** (por defecto) o **Airports**.
    - Hora: la siguiente media hora con al menos 30 min de margen.
    - Nights: horas pactadas 1, en pasos de 0,5; valor hora y minuto extra copiados de la tarifa de la universidad, editables para ese viaje.
    - Airports: `tarifaFija` propuesta con `tarifaAirports` según la fecha elegida (se recalcula si cambia la fecha, salvo que el despachador la haya editado), editable.
    - Conductor: opcional. Se puede agregar otro estudiante o paradas.
    - `Enter` guarda.

- [ ] **Step 1: Pruebas que fallan:**
  - un viaje sin conductor aparece en «Sin asignar» y, al asignarlo con el menú, se llama `asignar(id, 'c1', 'Ana')`;
  - a las 7:50 un viaje de las 8:00 en `asignado` se pinta como alerta, y uno en `enCamino` no;
  - el formulario rellena la casa del estudiante y la hora por defecto (con `ahora` 7:10 → 8:00);
  - no guarda sin estudiante ni recogida;
  - en Airports con fecha sábado 2026-12-12 propone `$ 80.000`; al cambiar a lunes 2026-12-14 propone `$ 70.000`; si el despachador escribió otro valor, cambiar la fecha no lo pisa;
  - `Enter` guarda y vuelve a «Hoy».
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS. **Verificación manual:** cronometrar la carga de un pedido de WhatsApp típico (estudiante existente, destino nuevo, 2 h): debe tomar menos de 30 s.
- [ ] **Step 5: Commit** `feat(panel): agenda de hoy, asignación y viaje a pedido`.

### Task 13: Panel — mapa en vivo

**Files:**
- Create: `apps/panel/lib/features/mapa/{mapa_page.dart, marcador_conductor.dart}`, `packages/carpool_core/lib/src/ubicacion.dart`
- Test: `packages/carpool_core/test/ubicacion_test.dart`, `apps/panel/test/mapa_test.dart`

**Interfaces:**
- Consumes: `UbicacionesRepo.enVivo`, `ViajesRepo.delDia`, `estadoConductor`.
- Produces (en `carpool_core`):
  - `bool sinSenal(DateTime ultima, DateTime ahora)`: más de 180 s.
  - `bool debeEnviarUbicacion({DateTime? ultimoEnvio, required DateTime ahora, required double velocidadMs})`: envía si no hay envío previo; si `velocidadMs >= 1.5`, cuando pasan ≥ 15 s; si no, cuando pasan ≥ 60 s. La usa la Task 15.
- El mapa:
  - Un marcador por conductor en turno, con color por estado (disponible verde, asignado azul, en viaje naranja, sin señal gris con el texto «sin señal»).
  - Hora de la última posición.
  - Al tocar el marcador, una ficha con el viaje actual y el siguiente.

- [ ] **Step 1: Pruebas que fallan**

```dart
expect(sinSenal(t, t.add(Duration(seconds: 180))), isFalse);
expect(sinSenal(t, t.add(Duration(seconds: 181))), isTrue);
expect(debeEnviarUbicacion(ultimoEnvio: null, ahora: t, velocidadMs: 0), isTrue);
expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(Duration(seconds: 15)), velocidadMs: 5), isTrue);
expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(Duration(seconds: 14)), velocidadMs: 5), isFalse);
expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(Duration(seconds: 59)), velocidadMs: 0.5), isFalse);
expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(Duration(seconds: 60)), velocidadMs: 0.5), isTrue);
```
  Prueba de widget: la ficha del conductor muestra «sin señal» si su ubicación tiene 4 minutos.
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(panel): mapa en vivo de conductores`.

### Task 14: Panel — viajes finalizados, pagos y exportación

**Files:**
- Create: `apps/panel/lib/features/finalizados/{finalizados_page.dart, detalle_cobro.dart, exportar_csv.dart}`
- Test: `apps/panel/test/finalizados_test.dart`, `apps/panel/test/exportar_csv_test.dart`

**Interfaces:**
- Consumes: `ViajesRepo.finalizados`, `ViajesRepo.ajustarLinea`, `ViajesRepo.eventos`.
- Produces:
  - Lista filtrable por rango de fechas, universidad y estado de pago, con la insignia «Revisar» si `revisar`.
  - Detalle con los eventos (hora del teléfono y del servidor), el desglose del cobro y las líneas por estudiante. Cada línea permite editar el valor (marca `ajustadoManual`), el método y «Pagado».
  - `String generarCsv(List<Viaje> viajes, Map<String,String> nombresUniversidad)`:
    - Separador `;` y BOM UTF‑8, para que Excel en español lo abra bien.
    - Una fila por línea de estudiante.
    - Columnas: `fecha;hora;universidad;servicio;tipo;estudiante;conductor;estado;minutos_servicio;minutos_cobrables;total_viaje;valor_estudiante;metodo;estado_pago;revisar`.

- [ ] **Step 1: Pruebas que fallan:**
  - el CSV de un viaje con 2 estudiantes tiene 3 renglones (encabezado + 2), empieza con `\uFEFF`, y los nombres con `;` van entre comillas;
  - editar el valor de una línea llama `ajustarLinea(id, 'e1', valor: 20000)`;
  - un viaje `revisar` muestra la insignia.
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.** La descarga en web se hace con un `Blob` y un enlace (`package:web`).
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(panel): viajes finalizados, pagos y exportación CSV`.

## Hito D · App móvil (conductor y despachador)

### Task 15: App móvil — acceso, privacidad, roles y turno con ubicación

**Files:**
- Create:
  - `apps/movil/` (`flutter create --platforms android,ios --org co.transporteu --project-name movil`)
  - `lib/main.dart`, `lib/rutas.dart`
  - `lib/features/acceso/{login_page.dart, privacidad_page.dart}`
  - `lib/features/conductor/{turno_controller.dart, servicio_ubicacion.dart}`
- Modify:
  - `android/app/src/main/AndroidManifest.xml`: permisos `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `POST_NOTIFICATIONS`.
  - `ios/Runner/Info.plist`: `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `UIBackgroundModes` = `location`, `remote-notification`.
- Test: `apps/movil/test/acceso_test.dart`, `apps/movil/test/turno_test.dart`

**Interfaces:**
- Consumes:
  - `sesionProvider`, `Notificaciones`, `UsuariosRepo`, `ConductoresRepo` y `UbicacionesRepo` (Task 9);
  - `debeEnviarUbicacion` (Task 13).
- Produces:
  - **Ruteo:** sin sesión, `/login`. Con sesión y sin `aceptoPrivacidadEn`, `/privacidad`. Después, `conductor` va a `/conductor` y `admin`/`despachador` van a `/despachador`.
  - **`TurnoController`:**
    - `Future<ResultadoTurno> entrar()` pide el permiso de ubicación (en iOS, «Siempre») y la exención de batería en Android. Pone `enTurno: true` e inicia `ServicioUbicacion`.
    - `Future<void> salir()` detiene el servicio, pone `enTurno: false` y borra `ubicaciones/{uid}`.
    - `ResultadoTurno`: `ok`, `permisoDenegado`, `soloMientrasSeUsa`.
  - **`ServicioUbicacion`:**
    - Usa el *stream* de `geolocator`, con notificación de servicio en primer plano «En turno: compartiendo tu ubicación» en Android y `allowBackgroundLocationUpdates` en iOS.
    - Publica cuando `debeEnviarUbicacion` lo permite.
    - Pasa `viajeId` si hay un viaje en `enCamino`, `enElPunto`, `enCurso` o `enEspera`.

- [ ] **Step 1: Pruebas que fallan:**
  - el primer ingreso muestra el aviso de privacidad, y «Acepto» llama `aceptarPrivacidad()`;
  - un despachador cae en `/despachador`;
  - con el permiso denegado, `entrar()` devuelve `permisoDenegado`, `enTurno` sigue en `false` y la pantalla dice «Activa la ubicación para entrar en turno» con un botón a Ajustes;
  - `salir()` borra la ubicación;
  - «Cerrar sesión» llama `alCerrarSesion` antes de `signOut` (Review Focus 5).
- [ ] **Step 2: Correr** `flutter test apps/movil` → FAIL.
- [ ] **Step 3: Implementar.** El texto del aviso de privacidad (Ley 1581) va en `lib/features/acceso/aviso_privacidad.dart` como borrador para que el dueño lo revise con su abogado.
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(movil): acceso, privacidad, roles y turno con ubicación`.

### Task 16: App del conductor — viajes, pantalla del viaje y cronómetro

**Files:**
- Create: `apps/movil/lib/features/conductor/{mis_viajes_page.dart, viaje_page.dart, cronometro.dart, resumen_cobro.dart, abrir_ruta.dart}`
- Test: `apps/movil/test/viaje_page_test.dart`, `apps/movil/test/cronometro_test.dart`

**Interfaces:**
- Consumes: `ViajesRepo.delConductor`, `ViajesRepo.cambiarEstado`, `ViajesRepo.eventos`, `accionesConductor` y `calcularCobro` (Tasks 1–2).
- Produces:
  - **Mis viajes:** hoy y próximos 7 días, con hora, estudiante, direcciones y notas. Botones «Llamar» (`tel:`) y «WhatsApp» (`https://wa.me/57{telefono}`).
  - **Pantalla del viaje:**
    - Un botón grande por cada acción de `accionesConductor(estado)`, con los textos *Voy en camino*, *Llegué*, *Inicio del servicio*, *Parada / espera*, *Reanudar* y *Fin del servicio*.
    - *Fin del servicio* pide confirmación.
    - Botones «Google Maps» y «Waze» hacia la siguiente parada (`https://www.google.com/maps/dir/?api=1&destination={lat},{lng}`, `https://waze.com/ul?ll={lat},{lng}&navigate=yes`).
  - `Duration tiempoTranscurrido(List<EventoViaje> eventos, DateTime ahora)`: desde el primer `enCurso` hasta `finalizado` o `ahora`. Se reconstruye siempre desde los eventos, nunca desde un contador en memoria.
  - **Resumen al finalizar** con `calcularCobro` sobre los eventos locales: tiempo total, tiempo pactado, minutos extra y total a cobrar. Lleva la nota «Valor estimado; el definitivo lo confirma la oficina».
  - Firestore con persistencia local activa (es lo predeterminado en móvil). Los cambios de estado se encolan sin señal y aparece la franja «Sin conexión: tus marcas se guardan y se envían al volver la señal».

- [ ] **Step 1: Pruebas que fallan**

```dart
testWidgets('doble toque no duplica el evento', (t) async {
  // repo falso cuya cambiarEstado tarda 500 ms
  await t.tap(find.text('Voy en camino')); await t.tap(find.text('Voy en camino'));
  await t.pumpAndSettle();
  expect(repo.llamadas, [EstadoViaje.enCamino]);
});
testWidgets('el cronómetro se reconstruye al reabrir', (t) async {
  // eventos: enCurso a las 10:00; reloj falso 11:05
  expect(find.text('1:05:00'), findsOneWidget);
});
test('tiempoTranscurrido incluye las esperas', () {
  expect(tiempoTranscurrido([ev(enCurso, '10:00'), ev(enEspera, '10:30'), ev(enCurso, '11:00')], hora('11:10')), Duration(minutes: 70));
});
testWidgets('en enCurso muestra Parada y Fin; en enEspera muestra Reanudar y Fin', ...);
testWidgets('el resumen muestra el total estimado de 124.000', ...); // caso minuto_empezado
testWidgets('en Airports el resumen muestra la tarifa fija sin minutos extra', ...);
```

- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.** Los botones se deshabilitan mientras `cambiarEstado` está en curso. El diseño debe verse al sol: alto contraste, textos ≥ 20 sp y botones ≥ 64 dp de alto.
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(movil): viajes del conductor, pasos del viaje y cronómetro`.

### Task 17: App móvil — modo despachador y notificaciones

**Files:**
- Create: `apps/movil/lib/features/despachador/{agenda_page.dart, mapa_page.dart}`, `apps/movil/lib/features/comun/manejador_notificaciones.dart`
- Test: `apps/movil/test/despachador_test.dart`

**Interfaces:**
- Consumes: `ViajesRepo.delDia`, `ConductoresRepo`, `UbicacionesRepo.enVivo`, `ViajesRepo.asignar`, `Notificaciones`.
- Produces:
  - **Agenda de hoy:** «Sin asignar» primero; tocar una tarjeta permite asignar o reasignar el conductor; las alertas se pintan en rojo, igual que en el panel.
  - **Mapa:** conductores con el mismo color por estado que el panel.
  - **Notificaciones:** al tocarla, abre el viaje (`datos.viajeId`): en modo conductor, la pantalla del viaje; en modo despachador, la ficha en la agenda.

- [ ] **Step 1: Pruebas que fallan:**
  - la agenda muestra los no asignados arriba;
  - al asignar se llama `asignar`;
  - una notificación con `viajeId` abre la ruta correcta según el rol.
- [ ] **Step 2: Correr** → FAIL.
- [ ] **Step 3: Implementar.**
- [ ] **Step 4: Correr** → PASS.
- [ ] **Step 5: Commit** `feat(movil): modo despachador y apertura desde notificaciones`.

## Hito E · Puesta en marcha

### Task 18: Despliegue, prueba de punta a punta y guía del dueño

**Files:**
- Modify: `firebase.json` (hosting: `apps/panel/build/web`), `README.md`
- Create: `docs/operacion.md` (guía del dueño: primer admin, alta de conductores, instalación en Android e iPhone, qué hacer si alguien no tiene señal)

**Interfaces:**
- Consumes: todo lo anterior.

- [ ] **Step 1: Configurar Firebase en las apps** con `flutterfire configure` (Android, iOS y web). Los archivos generados no se suben (ver `.gitignore`); `README.md` explica cómo regenerarlos.
- [ ] **Step 2: Desplegar el servidor.**
  Run: `firebase deploy --only firestore:rules,firestore:indexes,functions`
  Expected: «Deploy complete!» con las funciones `alFinalizarViaje`, `crearUsuario`, `cambiarActivo`, `generarViajesNocturno`, `alCambiarHorario`, `revisarAvisos`, `alAsignar` y `alCrearViajeAPedido`.
- [ ] **Step 3: TTL y respaldos** (se corre una sola vez):
  - `gcloud firestore fields ttls update expiraEn --collection-group=recorrido --enable-ttl`
  - `gcloud firestore backups schedules create --database="(default)" --recurrence=daily --retention=7d`
- [ ] **Step 4: Primer administrador.** El dueño crea su usuario en la consola (Authentication → Agregar usuario); el agente corre `npx tsx scripts/asignar-admin.ts <correo>`.
- [ ] **Step 5: Panel.**
  Run: `flutter build web --release --dart-define=MAPS_KEY=...` en `apps/panel`, luego `firebase deploy --only hosting`.
  Expected: URL `https://<proyecto>.web.app` con la pantalla de acceso.
- [ ] **Step 6: Android en el Galaxy A07.** `flutter build apk --release` (con las variables de entorno de Global Constraints) y `adb install -r`.
- [ ] **Step 7: Prueba de punta a punta con datos de prueba** (una universidad, un conductor y dos estudiantes de prueba):
  1. Crear un viaje a pedido de 1 h con el conductor asignado. Expected: llega la notificación al A07.
  2. Pasar por todos los pasos, con 2 min de espera entre paradas, apagando los datos móviles a mitad de camino. Expected: el panel muestra el conductor «sin señal» a los 3 min, y al volver la señal llegan las marcas.
  3. Finalizar. Expected: el total del servidor coincide con el resumen del conductor, y el viaje está marcado «Revisar» (porque hubo marcas sin señal).
  4. Exportar el CSV y abrirlo en Excel. Expected: columnas separadas y tildes correctas.
  5. Borrar los datos de prueba.
- [ ] **Step 8: iPhone (en la Mac del dueño).** El README documenta: `flutter build ipa`, el archivo `GoogleService-Info.plist`, la capacidad *Background Modes* y la subida a TestFlight con la cuenta de Apple Developer. El agente no puede hacer este paso desde Windows; queda como guía y se verifica cuando el dueño tenga la Mac y la cuenta.
- [ ] **Step 9: Commit** `docs: despliegue y guía de operación de la fase 1`.
