# Panel de despacho (Flutter web)

Acceso para el administrador y los despachadores. Los conductores usan la app móvil.

## Ejecutar contra los emuladores

```
firebase emulators:start            # Auth 9099, Firestore 8080, Functions 5001, Storage 9199
flutter run -d chrome --dart-define=USAR_EMULADOR=true --dart-define=MAPS_KEY=<clave>
```

`MAPS_KEY` (Places API (New)) es opcional en el emulador: sin ella el autocompletado de
direcciones muestra «No se pudo buscar la dirección» y las coordenadas del campus se pueden
escribir a mano. El admin se crea con `functions/scripts/asignar-admin.ts`.

## Proyecto real

`lib/firebase_options.dart` está ignorado por git. Se genera con `flutterfire configure`
(dentro de `apps/panel`) y hay que devolverlo desde `lib/opciones.dart`
(`DefaultFirebaseOptions.currentPlatform`) cuando no se usa el emulador. Sin eso, la app
falla al iniciar con un mensaje que lo explica.

La clave de Maps también debe habilitar «Maps JavaScript API» cuando se agregue el mapa
(el script va en `web/index.html`).
