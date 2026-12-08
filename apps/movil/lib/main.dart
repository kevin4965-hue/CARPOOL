import 'dart:io' show Platform;

import 'package:carpool_data/carpool_data.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_options_demo.dart';

const usarEmulador = bool.fromEnvironment('USAR_EMULADOR');

/// Con el emulador usa las opciones demo. Para el proyecto real hay que
/// generar `firebase_options.dart` con `flutterfire configure` (ignorado por
/// git) y devolverlo aquí; mientras tanto falla con un mensaje claro.
FirebaseOptions opcionesFirebase() {
  if (usarEmulador) return opcionesDemo;
  throw StateError(
    'Falta la configuración de Firebase. Ejecuta `flutterfire configure` en '
    'apps/movil y devuelve DefaultFirebaseOptions.currentPlatform desde '
    'lib/main.dart, o ejecuta con --dart-define=USAR_EMULADOR=true.',
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await iniciarFirebase(
    opcionesFirebase(),
    usarEmulador: usarEmulador,
    // El emulador de Android ve el equipo anfitrión como 10.0.2.2.
    host: Platform.isAndroid ? '10.0.2.2' : 'localhost',
  );
  runApp(const ProviderScope(child: MovilApp()));
}
