import 'dart:io' show Platform;

import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'opciones.dart';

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
