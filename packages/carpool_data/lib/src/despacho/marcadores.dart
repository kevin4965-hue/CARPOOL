import 'package:carpool_core/carpool_core.dart';
import 'package:flutter/painting.dart' show Color, HSVColor;

const colorDisponible = Color(0xFF2E7D32);
const colorAsignado = Color(0xFF1565C0);
const colorEnViaje = Color(0xFFEF6C00);
const colorSinSenal = Color(0xFF757575);

/// Datos de un marcador del mapa (sin depender del mapa de la plataforma).
class MarcadorModelo {
  const MarcadorModelo({
    required this.conductorId,
    required this.nombre,
    required this.lat,
    required this.lng,
    required this.estado,
    required this.sinSenal,
    required this.hora,
  });

  final String conductorId;
  final String nombre;
  final double lat;
  final double lng;
  final EstadoConductor estado;
  final bool sinSenal;

  /// Hora (Bogotá) de la última posición, «HH:mm».
  final String hora;

  Color get color => sinSenal
      ? colorSinSenal
      : switch (estado) {
          EstadoConductor.disponible => colorDisponible,
          EstadoConductor.asignado => colorAsignado,
          EstadoConductor.enViaje => colorEnViaje,
          EstadoConductor.fueraDeTurno => colorSinSenal,
        };

  String get etiquetaEstado => sinSenal
      ? 'sin señal'
      : switch (estado) {
          EstadoConductor.disponible => 'disponible',
          EstadoConductor.asignado => 'asignado',
          EstadoConductor.enViaje => 'en viaje',
          EstadoConductor.fueraDeTurno => 'fuera de turno',
        };
}

/// Cómo se dibuja el pin: con matiz (colores saturados) o gris personalizado.
/// El matiz no puede producir gris (da rojo), por eso es un caso aparte.
class IconoMarcador {
  const IconoMarcador.matiz(double this.matiz) : gris = false;
  const IconoMarcador.gris() : matiz = null, gris = true;

  final double? matiz;
  final bool gris;
}

/// Especificación del icono del marcador [m].
IconoMarcador iconoDe(MarcadorModelo m) {
  if (m.sinSenal || m.estado == EstadoConductor.fueraDeTurno) {
    return const IconoMarcador.gris();
  }
  return IconoMarcador.matiz(HSVColor.fromColor(m.color).hue);
}

/// Un marcador por conductor activo en turno que tenga ubicación.
List<MarcadorModelo> marcadoresDe({
  required List<Conductor> conductores,
  required List<Ubicacion> ubicaciones,
  required List<Viaje> viajesDeHoy,
  required DateTime ahora,
}) {
  final porUbicacion = {for (final u in ubicaciones) u.conductorId: u};
  final resultado = <MarcadorModelo>[];
  for (final c in conductores) {
    final u = porUbicacion[c.id];
    if (!c.activo || !c.enTurno || u == null) continue;
    final estado = estadoConductor(
      enTurno: true,
      viajesDeHoy: [
        for (final v in viajesDeHoy)
          if (v.conductorId == c.id) v,
      ],
    );
    resultado.add(
      MarcadorModelo(
        conductorId: c.id,
        nombre: c.nombre,
        lat: u.lat,
        lng: u.lng,
        estado: estado,
        sinSenal: sinSenal(u.at, ahora),
        hora: horaBogota(u.at),
      ),
    );
  }
  return resultado;
}

const _enMarcha = {
  EstadoViaje.enCamino,
  EstadoViaje.enElPunto,
  EstadoViaje.enCurso,
  EstadoViaje.enEspera,
};

/// Viajes de hoy más los de ayer que siguen en marcha: un Nights de las
/// 22:00 sigue en curso pasada la medianoche y su conductor no está libre.
List<Viaje> conEnMarchaDeAyer(List<Viaje> hoy, List<Viaje> ayer) {
  final deHoy = {for (final v in hoy) v.id};
  return [
    for (final v in ayer)
      if (_enMarcha.contains(v.estado) && !deHoy.contains(v.id)) v,
    ...hoy,
  ];
}

/// Viaje en marcha del conductor, si lo hay.
Viaje? viajeActualDe(List<Viaje> viajes) {
  for (final v in viajes) {
    if (_enMarcha.contains(v.estado)) return v;
  }
  return null;
}

/// Próximo viaje asignado (el más cercano en el tiempo).
Viaje? viajeSiguienteDe(List<Viaje> viajes) {
  final lista = [
    for (final v in viajes)
      if (v.estado == EstadoViaje.asignado) v,
  ]..sort((a, b) => a.programadoPara.compareTo(b.programadoPara));
  return lista.isEmpty ? null : lista.first;
}
