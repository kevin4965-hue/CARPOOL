import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_init.dart';
import 'notificaciones.dart';
import 'repositorios/conductores_repo.dart';
import 'repositorios/estudiantes_repo.dart';
import 'repositorios/horarios_repo.dart';
import 'repositorios/ubicaciones_repo.dart';
import 'repositorios/universidades_repo.dart';
import 'repositorios/usuarios_repo.dart';
import 'repositorios/viajes_repo.dart';
import 'sesion.dart';

final authProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);
final functionsProvider = Provider<FirebaseFunctions>(
    (ref) => FirebaseFunctions.instanceFor(region: regionFunctions));
final messagingProvider =
    Provider<FirebaseMessaging>((ref) => FirebaseMessaging.instance);

final sesionProvider = StreamProvider<Sesion?>(
    (ref) => sesionDesde(ref.watch(authProvider), ref.watch(firestoreProvider)));

final viajesRepoProvider = Provider(
    (ref) => ViajesRepo(ref.watch(firestoreProvider), ref.watch(authProvider)));
final estudiantesRepoProvider =
    Provider((ref) => EstudiantesRepo(ref.watch(firestoreProvider)));
final horariosRepoProvider =
    Provider((ref) => HorariosRepo(ref.watch(firestoreProvider)));
final universidadesRepoProvider =
    Provider((ref) => UniversidadesRepo(ref.watch(firestoreProvider)));
final conductoresRepoProvider =
    Provider((ref) => ConductoresRepo(ref.watch(firestoreProvider)));
final ubicacionesRepoProvider =
    Provider((ref) => UbicacionesRepo(ref.watch(firestoreProvider)));
final usuariosRepoProvider = Provider((ref) => UsuariosRepo(
      ref.watch(firestoreProvider),
      ref.watch(authProvider),
      functions: ref.watch(functionsProvider),
    ));
final notificacionesProvider = Provider(
    (ref) => Notificaciones(MensajeriaFirebase(ref.watch(messagingProvider))));
