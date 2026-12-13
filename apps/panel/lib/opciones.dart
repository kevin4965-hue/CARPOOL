import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

import 'firebase_options_demo.dart';

const usarEmulador = bool.fromEnvironment('USAR_EMULADOR');

/// Ruta reservada de Firebase Hosting con la configuración de la app web del
/// proyecto donde está desplegado el panel.
const rutaConfigHosting = '/__/firebase/init.json';

/// Con el emulador usa las opciones demo. En el proyecto real las toma de
/// [rutaConfigHosting], que Firebase Hosting sirve solo: no hay que generar
/// ni editar ningún archivo (basta con que el proyecto tenga una app web
/// registrada, p. ej. con `flutterfire configure --platforms=web`).
Future<FirebaseOptions> opcionesFirebase({http.Client? cliente}) async {
  if (usarEmulador) return opcionesDemo;
  final c = cliente ?? http.Client();
  try {
    final r = await c.get(Uri.base.resolve(rutaConfigHosting));
    if (r.statusCode != 200) {
      throw StateError(
        'No se encontró la configuración de Firebase en $rutaConfigHosting '
        '(HTTP ${r.statusCode}). El panel debe servirse desde Firebase '
        'Hosting (`firebase deploy --only hosting`) o ejecutarse con '
        '--dart-define=USAR_EMULADOR=true.',
      );
    }
    return opcionesDesdeInitJson(
      jsonDecode(r.body) as Map<String, dynamic>,
    );
  } finally {
    if (cliente == null) c.close();
  }
}

/// Convierte el JSON de [rutaConfigHosting] en [FirebaseOptions].
FirebaseOptions opcionesDesdeInitJson(Map<String, dynamic> m) {
  String obligatorio(String clave) {
    final v = m[clave];
    if (v is String && v.isNotEmpty) return v;
    throw StateError(
      'La configuración de Firebase no trae `$clave`: registra una app web '
      'en el proyecto (Configuración del proyecto → Tus apps).',
    );
  }

  String? opcional(String clave) {
    final v = m[clave];
    return v is String && v.isNotEmpty ? v : null;
  }

  return FirebaseOptions(
    apiKey: obligatorio('apiKey'),
    appId: obligatorio('appId'),
    messagingSenderId: obligatorio('messagingSenderId'),
    projectId: obligatorio('projectId'),
    authDomain: opcional('authDomain'),
    storageBucket: opcional('storageBucket'),
    measurementId: opcional('measurementId'),
  );
}
