import 'package:firebase_core/firebase_core.dart';

import 'firebase_options_demo.dart';

const usarEmulador = bool.fromEnvironment('USAR_EMULADOR');

/// Con el emulador usa las opciones demo. En el proyecto real devuelve
/// `null`: Firebase toma la configuración nativa que genera
/// `flutterfire configure` (`android/app/google-services.json` e
/// `ios/Runner/GoogleService-Info.plist`), sin editar código.
FirebaseOptions? opcionesFirebase() => usarEmulador ? opcionesDemo : null;
