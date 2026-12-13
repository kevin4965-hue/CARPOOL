import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../mapeo.dart';

/// Convención de `unis` en todos los repositorios: `null` = todas las
/// universidades (sesión de admin); lista = `whereIn` (máx. 30); lista vacía =
/// sin resultados. Ver `Sesion.filtroUniversidades`.
class ViajesRepo {
  ViajesRepo(this._db, this._auth);
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('viajes');

  static int _porHora(Viaje a, Viaje b) =>
      a.programadoPara.compareTo(b.programadoPara);

  Stream<List<Viaje>> delDia(String fecha, List<String>? unis) {
    final q = filtrarUnis(_col.where('fecha', isEqualTo: fecha), unis);
    return listaSegura(q, (m, id) => Viaje.fromMap(m, id: id))
        .map((l) => l..sort(_porHora));
  }

  Stream<List<Viaje>> delConductor(String uid, {required DateTime desde}) {
    final q = _col
        .where('conductorId', isEqualTo: uid)
        .where('programadoPara',
            isGreaterThanOrEqualTo: aTimestamp(desde));
    return listaSegura(q, (m, id) => Viaje.fromMap(m, id: id))
        .map((l) => l..sort(_porHora));
  }

  Future<String> crearAPedido(Viaje v) async {
    final ref = await _col.add(mapaAFirestore(v.toMap()));
    return ref.id;
  }

  /// Asigna (o desasigna con `null`) un conductor: pasa `pendiente <->
  /// asignado`. En un viaje fijo marca `editadoManual` para que la generación
  /// nocturna no lo pise.
  Future<void> asignar(
      String viajeId, String? conductorId, String? conductorNombre) async {
    final ref = _col.doc(viajeId);
    final d = (await ref.get()).data();
    if (d == null) throw StateError('El viaje $viajeId no existe');
    final estado = d['estado'];
    if (estado != EstadoViaje.pendiente.name &&
        estado != EstadoViaje.asignado.name) {
      throw StateError('No se puede asignar un viaje en estado $estado');
    }
    await ref.update({
      'conductorId': conductorId,
      'conductorNombre': conductorNombre,
      'estado': (conductorId == null
              ? EstadoViaje.pendiente
              : EstadoViaje.asignado)
          .name,
      if (d['tipo'] == TipoViaje.fijo.name) 'editadoManual': true,
    });
  }

  Future<void> editar(String id, Map<String, dynamic> cambios) =>
      _col.doc(id).update({...mapaAFirestore(cambios), 'editadoManual': true});

  Future<void> cancelar(String id) =>
      _col.doc(id).update({'estado': EstadoViaje.cancelado.name});

  /// Cancela los viajes del día que aún pueden cancelarse (`puedeCancelar`).
  Future<void> cancelarDelDia(String fecha, List<String>? unis) async {
    final q = filtrarUnis(_col.where('fecha', isEqualTo: fecha), unis);
    if (q == null) return;
    final snap = await q.get();
    final lote = _db.batch();
    var n = 0;
    for (final d in snap.docs) {
      final estado = EstadoViaje.values
          .where((e) => e.name == d.data()['estado'])
          .firstOrNull;
      if (estado != null && puedeCancelar(estado)) {
        lote.update(d.reference, {'estado': EstadoViaje.cancelado.name});
        n++;
      }
    }
    if (n > 0) await lote.commit();
  }

  /// Un solo lote: el viaje y su evento (la función de cobro lee los eventos
  /// cuando el viaje pasa a `finalizado`). Solo claves permitidas por las reglas.
  Future<void> cambiarEstado(
      String id, EstadoViaje nuevo, DateTime telefonoAt) async {
    final ref = _col.doc(id);
    // Primero la caché local (incluye las marcas pendientes): sin señal
    // `get()` al servidor tarda en caer a la caché. Solo si el documento no
    // está en caché se consulta al servidor.
    Map<String, dynamic>? datos;
    try {
      final c = await ref.get(const GetOptions(source: Source.cache));
      if (c.exists) datos = c.data();
    } catch (_) {
      // No está en caché.
    }
    datos ??= (await ref.get()).data();
    final actual = datos?['estado'];
    final estadoActual =
        EstadoViaje.values.where((e) => e.name == actual).firstOrNull;
    if (estadoActual == null ||
        !accionesConductor(estadoActual).contains(nuevo)) {
      throw StateError('Transición no permitida: $actual -> ${nuevo.name}');
    }
    final lote = _db.batch();
    lote.update(ref, {
      'estado': nuevo.name,
      'actualizadoEn': FieldValue.serverTimestamp(),
    });
    lote.set(ref.collection('eventos').doc(), {
      'estado': nuevo.name,
      'telefonoAt': aTimestamp(telefonoAt),
      'servidorAt': FieldValue.serverTimestamp(),
      'autorUid': _auth.currentUser!.uid,
    });
    await lote.commit();
  }

  Stream<List<EventoViaje>> eventos(String id) {
    return listaSegura(
            _col.doc(id).collection('eventos'), (m, _) => EventoViaje.fromMap(m))
        .map((l) => l..sort((a, b) => a.telefonoAt.compareTo(b.telefonoAt)));
  }

  /// Requiere el índice (estado, programadoPara) / (universidadId, estado,
  /// programadoPara) de `firestore.indexes.json`.
  Stream<List<Viaje>> finalizados(
      DateTime desde, DateTime hasta, List<String>? unis) {
    final q = filtrarUnis(
        _col
            .where('estado', isEqualTo: EstadoViaje.finalizado.name)
            .where('programadoPara',
                isGreaterThanOrEqualTo: aTimestamp(desde))
            .where('programadoPara',
                isLessThanOrEqualTo: aTimestamp(hasta)),
        unis);
    return listaSegura(q, (m, id) => Viaje.fromMap(m, id: id))
        .map((l) => l..sort(_porHora));
  }

  /// Ajuste manual de la línea de cobro de [estudianteId]. Solo cambiar el
  /// [valor] la marca `ajustadoManual` (método y pago no alteran el cobro).
  Future<void> ajustarLinea(String id, String estudianteId,
      {int? valor, MetodoPago? metodo, EstadoPago? estadoPago}) {
    final ref = _col.doc(id);
    return _db.runTransaction((tx) async {
      final d = (await tx.get(ref)).data();
      final lineas = [
        for (final l in (d?['lineas'] as List? ?? const []))
          Map<String, dynamic>.from(l as Map),
      ];
      final i = lineas.indexWhere((l) => l['estudianteId'] == estudianteId);
      if (i < 0) {
        throw StateError('El viaje $id no tiene línea de $estudianteId');
      }
      lineas[i] = {
        ...lineas[i],
        if (valor != null) 'valor': valor,
        if (metodo != null) 'metodo': metodo.name,
        if (estadoPago != null) 'estadoPago': estadoPago.name,
        if (valor != null) 'ajustadoManual': true,
      };
      tx.update(ref, {'lineas': lineas});
    });
  }
}
