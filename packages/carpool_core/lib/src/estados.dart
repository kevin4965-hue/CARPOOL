import 'modelos.dart';

/// Acciones que el conductor puede tomar desde el estado [actual].
List<EstadoViaje> accionesConductor(EstadoViaje actual) => switch (actual) {
      EstadoViaje.asignado => const [EstadoViaje.enCamino],
      EstadoViaje.enCamino => const [EstadoViaje.enElPunto],
      EstadoViaje.enElPunto => const [EstadoViaje.enCurso],
      EstadoViaje.enCurso => const [
          EstadoViaje.enEspera,
          EstadoViaje.finalizado,
        ],
      EstadoViaje.enEspera => const [
          EstadoViaje.enCurso,
          EstadoViaje.finalizado,
        ],
      _ => const [],
    };

/// Un viaje solo se cancela antes de que el pasajero suba.
bool puedeCancelar(EstadoViaje e) => switch (e) {
      EstadoViaje.pendiente ||
      EstadoViaje.asignado ||
      EstadoViaje.enCamino ||
      EstadoViaje.enElPunto =>
        true,
      _ => false,
    };

/// Estado derivado del conductor a partir de su turno y sus viajes de hoy.
EstadoConductor estadoConductor({
  required bool enTurno,
  required List<Viaje> viajesDeHoy,
}) {
  if (!enTurno) return EstadoConductor.fueraDeTurno;
  const enMarcha = {
    EstadoViaje.enCamino,
    EstadoViaje.enElPunto,
    EstadoViaje.enCurso,
    EstadoViaje.enEspera,
  };
  if (viajesDeHoy.any((v) => enMarcha.contains(v.estado))) {
    return EstadoConductor.enViaje;
  }
  if (viajesDeHoy.any((v) => v.estado == EstadoViaje.asignado)) {
    return EstadoConductor.asignado;
  }
  return EstadoConductor.disponible;
}
