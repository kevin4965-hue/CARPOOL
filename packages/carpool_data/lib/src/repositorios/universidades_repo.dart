import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../mapeo.dart';

/// `unis`: `null` = todas (admin). Las desactivadas (`activo: false`) no se listan.
class UniversidadesRepo {
  UniversidadesRepo(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('universidades');

  Stream<List<Universidad>> lista(List<String>? unis) {
    Query<Map<String, dynamic>>? q = _col;
    if (unis != null) {
      q = unis.isEmpty
          ? null
          : _col.where(FieldPath.documentId, whereIn: unis);
    }
    if (q == null) return Stream.value(<Universidad>[]);
    return q.snapshots().map((s) => docsSeguros<Universidad?>(s, (m, id) {
          if (m['activo'] == false) return null;
          return Universidad.fromMap(m, id: id);
        }).whereType<Universidad>().toList());
  }

  Future<String> crear(Universidad u) async =>
      (await _col.add(mapaAFirestore(u.toMap()))).id;

  Future<void> actualizar(String id, Map<String, dynamic> cambios) =>
      _col.doc(id).update(mapaAFirestore(cambios));

  Future<void> desactivar(String id) => _col.doc(id).update({'activo': false});
}
