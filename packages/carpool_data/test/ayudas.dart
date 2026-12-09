import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

Viaje viajeDe({
  String id = 'v1',
  EstadoViaje estado = EstadoViaje.pendiente,
  TipoViaje tipo = TipoViaje.aPedido,
  String uni = 'u1',
  String fecha = '2026-12-10',
  String? conductorId,
  DateTime? programadoPara,
}) =>
    Viaje(
      id: id,
      universidadId: uni,
      servicio: Servicio.estudiantes,
      tipo: tipo,
      fecha: fecha,
      programadoPara: programadoPara ?? DateTime.utc(2026, 12, 10, 12),
      origen: const Lugar(texto: 'A', lat: 4.6, lng: -74.0),
      destino: const Lugar(texto: 'B', lat: 4.7, lng: -74.1),
      estado: estado,
      conductorId: conductorId,
      tarifaFija: 10000,
    );

/// Mapa de Firestore de [v] (DateTime -> Timestamp) más [extra].
Map<String, dynamic> docDe(Viaje v, [Map<String, dynamic> extra = const {}]) =>
    {
      ...v.toMap().map(
          (k, val) => MapEntry(k, val is DateTime ? Timestamp.fromDate(val) : val)),
      ...extra,
    };

Future<void> sembrar(FirebaseFirestore db, Viaje v) =>
    db.collection('viajes').doc(v.id).set(docDe(v));
