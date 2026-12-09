import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show protected, visibleForTesting;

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

  /// Escribe `ubicaciones/{conductorId}` con las claves exactas que exigen
  /// las reglas.
  @protected
  @visibleForTesting
  Future<void> escribirUbicacion(Ubicacion u, List<String> unis) =>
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
  ///
  /// El punto de recorrido se emite sin esperar la confirmación de
  /// `ubicaciones`: sin red esa confirmación no llega hasta recuperar la
  /// señal, y el punto debe quedar encolado (con su `at` y `expiraEn` del
  /// teléfono) igual. El `Future` devuelto termina cuando el servidor confirma
  /// ambas escrituras; quien publica no debe bloquearse esperándolo.
  Future<void> publicar(Ubicacion u, {String? viajeId}) async {
    final unis = await _unisDe(u.conductorId);
    final ubicacion = Future.sync(() => escribirUbicacion(u, unis));
    Future<void>? punto;
    if (viajeId != null) {
      // 89 días y no 90: la regla exige expiraEn <= hora del servidor + 91 días
      // y el reloj del teléfono puede estar adelantado hasta ~1 día.
      punto = Future.sync(() => _db
              .collection('viajes')
              .doc(viajeId)
              .collection('recorrido')
              .add({
            'lat': u.lat,
            'lng': u.lng,
            'at': aTimestamp(u.at),
            'expiraEn': aTimestamp(_ahora().add(const Duration(days: 89))),
          })).then<void>((_) {});
      // Si `ubicacion` falla primero, el error de `punto` no queda sin manejar.
      unawaited(punto.then<void>((_) {}, onError: (Object _) {}));
    }
    try {
      await ubicacion;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      await escribirUbicacion(
          u, await _unisDe(u.conductorId, refrescar: true));
    }
    if (punto != null) await punto;
  }

  Future<void> borrar(String uid) =>
      _db.collection('ubicaciones').doc(uid).delete();
}
