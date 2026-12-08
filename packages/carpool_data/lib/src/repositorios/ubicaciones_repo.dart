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

  Future<List<String>> _unisDe(String uid, {bool refrescar = false}) async {
    final c = refrescar ? null : _unisCache[uid];
    if (c != null) return c;
    final d = (await _db.collection('conductores').doc(uid).get()).data();
    return _unisCache[uid] = [
      for (final x in (d?['universidades'] as List? ?? const [])) '$x',
    ];
  }

  Future<void> _escribirUbicacion(Ubicacion u, List<String> unis) =>
      _db.collection('ubicaciones').doc(u.conductorId).set({
        'lat': u.lat,
        'lng': u.lng,
        'velocidad': u.velocidad,
        'at': FieldValue.serverTimestamp(),
        'universidades': unis,
      });

  /// Escribe `ubicaciones/{conductorId}` (hora del servidor) y, con [viajeId],
  /// un punto de recorrido con la hora del teléfono. Si las reglas niegan la
  /// escritura (p. ej. un admin cambió las universidades del conductor) se
  /// relee `conductores/{uid}` y se reintenta una vez.
  Future<void> publicar(Ubicacion u, {String? viajeId}) async {
    try {
      await _escribirUbicacion(u, await _unisDe(u.conductorId));
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      await _escribirUbicacion(
          u, await _unisDe(u.conductorId, refrescar: true));
    }
    if (viajeId != null) {
      // 89 días y no 90: la regla exige expiraEn <= hora del servidor + 91 días
      // y el reloj del teléfono puede estar adelantado hasta ~1 día.
      await _db.collection('viajes').doc(viajeId).collection('recorrido').add({
        'lat': u.lat,
        'lng': u.lng,
        'at': aTimestamp(u.at),
        'expiraEn': aTimestamp(_ahora().add(const Duration(days: 89))),
      });
    }
  }

  Future<void> borrar(String uid) =>
      _db.collection('ubicaciones').doc(uid).delete();
}
