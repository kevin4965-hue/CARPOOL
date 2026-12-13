import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../mapeo.dart';

/// `unis`: `null` = todas (admin). Desactivar un horario = pausarlo.
class HorariosRepo {
  HorariosRepo(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('horarios');

  Stream<List<Horario>> lista(List<String>? unis) =>
      listaSegura(filtrarUnis(_col, unis), (m, id) => Horario.fromMap(m, id: id));

  Future<String> crear(Horario h) async =>
      (await _col.add(mapaAFirestore(h.toMap()))).id;

  Future<void> actualizar(String id, Map<String, dynamic> cambios) =>
      _col.doc(id).update(mapaAFirestore(cambios));

  Future<void> desactivar(String id) => _col.doc(id).update({'pausado': true});
}
