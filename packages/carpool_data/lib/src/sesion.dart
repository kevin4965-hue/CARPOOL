import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'mapeo.dart';

class Sesion {
  const Sesion({
    required this.uid,
    required this.rol,
    required this.universidades,
    required this.activo,
    this.nombre,
    this.aceptoPrivacidadEn,
    this.versionPrivacidad,
  });

  final String uid;
  final Rol rol;
  final List<String> universidades;

  /// `false` si `usuarios/{uid}` no existe, dice `activo: false` o las reglas
  /// niegan su lectura (cuenta desactivada).
  final bool activo;
  final String? nombre;
  final DateTime? aceptoPrivacidadEn;

  /// Versión del aviso de privacidad que aceptó (`null` si nunca aceptó o
  /// aceptó antes de que se guardara la versión).
  final String? versionPrivacidad;

  /// Argumento `unis` para los repositorios: `null` (todas) para admin;
  /// para el resto, sus universidades.
  List<String>? get filtroUniversidades =>
      rol == Rol.admin ? null : universidades;
}

Rol? _rolDe(Object? v) {
  for (final r in Rol.values) {
    if (r.name == v) return r;
  }
  return null;
}

/// Sesión a partir de `idTokenChanges` (claims `rol` y `unis` + `usuarios/{uid}`).
/// Una desactivación revoca los tokens, lo que dispara `idTokenChanges`.
Stream<Sesion?> sesionDesde(FirebaseAuth auth, FirebaseFirestore db) {
  return auth.idTokenChanges().asyncMap((user) async {
    if (user == null) return null;
    final claims = (await user.getIdTokenResult()).claims ?? const {};
    final unis = [
      for (final u in (claims['unis'] as List? ?? const [])) u.toString(),
    ];
    var rol = _rolDe(claims['rol']);
    Sesion inactiva() => Sesion(
          uid: user.uid,
          rol: rol ?? Rol.conductor,
          universidades: unis,
          activo: false,
        );
    try {
      final doc = await db.collection('usuarios').doc(user.uid).get();
      final datos = doc.data();
      if (datos == null) return inactiva();
      final d = mapaDesdeFirestore(datos);
      rol ??= _rolDe(d['rol']);
      return Sesion(
        uid: user.uid,
        rol: rol ?? Rol.conductor,
        universidades: unis,
        activo: rol != null && d['activo'] == true,
        nombre: d['nombre'] as String?,
        aceptoPrivacidadEn: d['aceptoPrivacidadEn'] as DateTime?,
        versionPrivacidad: d['versionPrivacidad'] as String?,
      );
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      return inactiva();
    }
  });
}
