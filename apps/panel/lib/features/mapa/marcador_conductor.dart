import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/horas.dart';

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

/// Un marcador por conductor en turno que tenga ubicación.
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
    if (!c.enTurno || u == null) continue;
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

/// Ficha del conductor: estado, hora de la última posición, viaje actual y
/// siguiente.
class FichaConductor extends StatelessWidget {
  const FichaConductor({
    super.key,
    required this.marcador,
    required this.viajes,
    this.alCerrar,
  });

  final MarcadorModelo marcador;

  /// Viajes de hoy de este conductor.
  final List<Viaje> viajes;
  final VoidCallback? alCerrar;

  Widget _fila(String titulo, Viaje? v) {
    final texto = v == null
        ? 'Ninguno'
        : '${horaBogota(v.programadoPara)} · ${v.origen.texto} → '
              '${v.destino.texto}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$titulo: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: texto),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      key: ValueKey('ficha-${marcador.conductorId}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, size: 14, color: marcador.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(marcador.nombre, style: t.textTheme.titleMedium),
                ),
                if (alCerrar != null)
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: alCerrar,
                  ),
              ],
            ),
            Text(marcador.etiquetaEstado),
            Text('Última posición: ${marcador.hora}'),
            _fila('Viaje actual', viajeActualDe(viajes)),
            _fila('Siguiente', viajeSiguienteDe(viajes)),
          ],
        ),
      ),
    );
  }
}
