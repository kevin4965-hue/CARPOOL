import 'package:carpool_core/carpool_core.dart';

/// Alerta roja de «Hoy»: misma condición que `decidirAvisos().alerta15` de
/// `functions/src/avisos.ts` (sin las marcas de aviso ya enviado): viaje
/// pendiente, asignado o enCamino a 15 min o menos, y sin conductor o aún sin
/// haber pasado de `asignado`.
bool enAlerta(Viaje v, DateTime ahora) {
  const activos = {
    EstadoViaje.pendiente,
    EstadoViaje.asignado,
    EstadoViaje.enCamino,
  };
  const sinSalir = {EstadoViaje.pendiente, EstadoViaje.asignado};
  if (!activos.contains(v.estado)) return false;
  final minutos = v.programadoPara.difference(ahora).inMilliseconds / 60000;
  return (v.conductorId == null || sinSalir.contains(v.estado)) &&
      minutos <= 15;
}
