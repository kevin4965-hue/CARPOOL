# CARPOOL · Transporte universitario

App de transporte para estudiantes universitarios: reservas con horarios fijos, servicios a pedido cobrados por hora, despacho de conductores y seguimiento en tiempo real.

**Tecnología:** Flutter (Android, iPhone y web) + Firebase.

## Estado

En diseño. El documento de diseño está en [docs/superpowers/specs/2026-12-08-transporte-universitario-design.md](docs/superpowers/specs/2026-12-08-transporte-universitario-design.md).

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

npm ci --prefix functions             # instala Functions
npm run build --prefix functions      # compila TypeScript
npm test --prefix functions           # pruebas unitarias (sin emuladores)
npm run test:emulador --prefix functions  # pruebas de reglas/triggers con emuladores

firebase emulators:start              # Auth 9099, Firestore 8080, Functions 5001, Hosting 5000, UI
```

El proyecto local usa el id `demo-carpool` (modo demo de los emuladores, sin proyecto en la nube).

Nota Windows: si la ruta del usuario tiene espacios o tildes, el emulador de Firestore (Java) puede fallar con `Invalid argument: connect`; define `TEMP` y `TMP` en una ruta simple (p. ej. `C:\Users\Public\gradle-tmp`) en esa terminal.
