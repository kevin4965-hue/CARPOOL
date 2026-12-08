import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../mapeo.dart';

class UbicacionesRepo {
  UbicacionesRepo(this._db, {DateTime Function()? ahora})
      : _ahora = ahora ?? DateTime.now;
  final FirebaseFirestore _db;
  final DateTime Function() _ahora;

  /// `universidades` del conductor, leídas una vez de `conductores/{uid}` (las
  /// reglas exigen que `ubicaciones/{uid}.universidades` sea idéntico).
  final Map<String, List<String>> _unisCache = {};

  /// `unis`: `null` = todas (admin).
  Stream<List<Ubicacion>> enVivo(List<String>? unis) => listaSegura(
      filtrarUnis(_db.collection('ubicaciones'), unis,
          campo: 'universidades', campoEsLista: true),
      (m, id) => Ubicacion.fromMap(m, id: id));

  /// Escribe `ubicaciones/{conductorId}` (hora del servidor) y, con [viajeId],
  /// un punto de recorrido con la hora del teléfono y TTL de 90 días.
  Future<void> publicar(Ubicacion u, {String? viajeId}) async {
    var unis = _unisCache[u.conductorId];
    if (unis == null) {
      final d =
          (await _db.collection('conductores').doc(u.conductorId).get()).data();
      unis = [for (final x in (d?['universidades'] as List? ?? const [])) '$x'];
      _unisCache[u.conductorId] = unis;
    }
    await _db.collection('ubicaciones').doc(u.conductorId).set({
      'lat': u.lat,
      'lng': u.lng,
      'velocidad': u.velocidad,
      'at': FieldValue.serverTimestamp(),
      'universidades': unis,
    });
    if (viajeId != null) {
      await _db.collection('viajes').doc(viajeId).collection('recorrido').add({
        'lat': u.lat,
        'lng': u.lng,
        'at': Timestamp.fromDate(u.at),
        'expiraEn':
            Timestamp.fromDate(_ahora().add(const Duration(days: 90))),
      });
    }
  }

  Future<void> borrar(String uid) =>
      _db.collection('ubicaciones').doc(uid).delete();
}
