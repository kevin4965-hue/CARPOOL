import 'package:firebase_core/firebase_core.dart';

/// Opciones ficticias para el emulador (`--dart-define=USAR_EMULADOR=true`).
const opcionesDemo = FirebaseOptions(
  apiKey: 'demo',
  appId: '1:000:android:000',
  messagingSenderId: '000',
  projectId: 'demo-carpool',
  storageBucket: 'demo-carpool.appspot.com',
);
