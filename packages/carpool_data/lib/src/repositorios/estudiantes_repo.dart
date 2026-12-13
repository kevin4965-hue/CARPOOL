import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../mapeo.dart';

/// `unis`: `null` = todas (admin). Incluye inactivos; la interfaz filtra.
class EstudiantesRepo {
  EstudiantesRepo(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('estudiantes');

  Stream<List<Estudiante>> lista(List<String>? unis) =>
      listaSegura(filtrarUnis(_col, unis), (m, id) => Estudiante.fromMap(m, id: id));

  /// Ley 1581: solo se crea con la autorización de datos marcada.
  Future<String> crear(Estudiante e) async {
    if (e.autorizoDatosEn == null) {
      throw ArgumentError(
          'El estudiante debe autorizar el tratamiento de datos (autorizoDatosEn)');
    }
    return (await _col.add(mapaAFirestore(e.toMap()))).id;
  }

  Future<void> actualizar(String id, Map<String, dynamic> cambios) =>
      _col.doc(id).update(mapaAFirestore(cambios));

  Future<void> desactivar(String id) => _col.doc(id).update({'activo': false});
}
