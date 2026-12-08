import 'package:firebase_core/firebase_core.dart';

import 'firebase_options_demo.dart';

const usarEmulador = bool.fromEnvironment('USAR_EMULADOR');

/// Con el emulador usa las opciones demo. Para el proyecto real hay que
/// generar `firebase_options.dart` con `flutterfire configure` (ignorado por
/// git) y devolverlo aquí; mientras tanto falla con un mensaje claro.
FirebaseOptions opcionesFirebase() {
  if (usarEmulador) return opcionesDemo;
  throw StateError(
    'Falta la configuración de Firebase. Ejecuta `flutterfire configure` en '
    'apps/panel y devuelve DefaultFirebaseOptions.currentPlatform desde '
    'lib/opciones.dart, o ejecuta con --dart-define=USAR_EMULADOR=true.',
  );
}
