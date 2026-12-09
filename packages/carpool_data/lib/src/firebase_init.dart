import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

const regionFunctions = 'us-east1';

/// Inicializa Firebase con las [options] de cada app (`null` = configuración
/// nativa: `google-services.json` / `GoogleService-Info.plist`). Con
/// [usarEmulador] conecta Auth (9099), Firestore (8080) y Functions (5001) a
/// [host] (en el emulador de Android hay que pasar `10.0.2.2`).
Future<void> iniciarFirebase(
  FirebaseOptions? options, {
  bool usarEmulador = const bool.fromEnvironment('USAR_EMULADOR'),
  String host = 'localhost',
}) async {
  await Firebase.initializeApp(options: options);
  if (usarEmulador) {
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    FirebaseFunctions.instanceFor(region: regionFunctions)
        .useFunctionsEmulator(host, 5001);
  }
}
