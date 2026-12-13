import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UsuariosRepo {
  UsuariosRepo(this._db, this._auth, {FirebaseFunctions? functions})
      : _fn = functions;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseFunctions? _fn;

  /// Solo las callables la necesitan; los tests de tokens pueden omitirla.
  FirebaseFunctions get _functions =>
      _fn ?? (throw StateError('UsuariosRepo sin FirebaseFunctions'));

  DocumentReference<Map<String, dynamic>> get _yo =>
      _db.collection('usuarios').doc(_auth.currentUser!.uid);

  /// Callable `crearUsuario`; devuelve el uid creado.
  Future<String> crearUsuario({
    required String email,
    required String password,
    required String nombre,
    required Rol rol,
    required List<String> universidades,
    String? telefono,
    Vehiculo? vehiculo,
  }) async {
    final r = await _functions.httpsCallable('crearUsuario').call({
      'email': email,
      'password': password,
      'nombre': nombre,
      'rol': rol.name,
      'universidades': universidades,
      if (telefono != null) 'telefono': telefono,
      if (vehiculo != null) 'vehiculo': vehiculo.toMap(),
    });
    return (r.data as Map)['uid'] as String;
  }

  Future<void> cambiarActivo(String uid, bool activo) => _functions
      .httpsCallable('cambiarActivo')
      .call({'uid': uid, 'activo': activo});

  /// Callable `cambiarUniversidades` (admin): actualiza claims y documentos.
  Future<void> cambiarUniversidades(String uid, List<String> universidades) =>
      _functions
          .httpsCallable('cambiarUniversidades')
          .call({'uid': uid, 'universidades': universidades});

  Future<void> registrarToken(String token) =>
      _yo.update({'tokens': FieldValue.arrayUnion([token])});

  Future<void> quitarToken(String token) =>
      _yo.update({'tokens': FieldValue.arrayRemove([token])});

  /// Registra cuándo y qué versión del aviso de privacidad aceptó el usuario
  /// (prueba de la autorización, Ley 1581).
  Future<void> aceptarPrivacidad(String version) => _yo.update({
    'aceptoPrivacidadEn': FieldValue.serverTimestamp(),
    'versionPrivacidad': version,
  });
}
