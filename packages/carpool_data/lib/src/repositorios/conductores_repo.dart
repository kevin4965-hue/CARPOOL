import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../mapeo.dart';

/// `unis`: `null` = todas (admin); si no, conductores que operan en alguna de
/// ellas (`arrayContainsAny`). Normalmente los conductores se crean con
/// `UsuariosRepo.crearUsuario`; [crear] solo escribe el documento.
class ConductoresRepo {
  ConductoresRepo(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('conductores');

  Stream<List<Conductor>> lista(List<String>? unis) => listaSegura(
      filtrarUnis(_col, unis, campo: 'universidades', campoEsLista: true),
      (m, id) => Conductor.fromMap(m, id: id));

  Stream<Conductor?> conductor(String uid) =>
      _col.doc(uid).snapshots().map((d) {
        final datos = d.data();
        return datos == null
            ? null
            : Conductor.fromMap(mapaDesdeFirestore(datos), id: d.id);
      });

  Future<String> crear(Conductor c) async {
    await _col.doc(c.id).set(mapaAFirestore(c.toMap()));
    return c.id;
  }

  Future<void> actualizar(String id, Map<String, dynamic> cambios) =>
      _col.doc(id).update(mapaAFirestore(cambios));

  Future<void> desactivar(String id) => _col.doc(id).update({'activo': false});

  /// El conductor cambia su propio turno (única edición que permiten las reglas).
  Future<void> ponerEnTurno(String uid, bool enTurno) =>
      _col.doc(uid).update({'enTurno': enTurno});
}
