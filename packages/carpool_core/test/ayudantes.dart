import 'package:carpool_core/carpool_core.dart';

const lugarA =
    Lugar(texto: 'Campus Norte', lat: 4.7, lng: -74.03, etiqueta: 'U');
const lugarB = Lugar(texto: 'Calle 1 # 2-3', lat: 4.65, lng: -74.1);

Viaje viaje(
  EstadoViaje estado, {
  String id = 'v1',
  Servicio servicio = Servicio.estudiantes,
  TipoViaje tipo = TipoViaje.fijo,
}) =>
    Viaje(
      id: id,
      universidadId: 'u1',
      servicio: servicio,
      tipo: tipo,
      fecha: '2026-12-14',
      programadoPara: DateTime.utc(2026, 12, 14, 12),
      estudiantes: const [],
      origen: lugarA,
      destino: lugarB,
      estado: estado,
    );
