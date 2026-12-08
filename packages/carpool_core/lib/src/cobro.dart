import 'modelos.dart';

/// Datos de un viaje terminado necesarios para calcular el cobro.
///
/// `valorHora`, `valorMinutoExtra` y `minutosPactados` aplican a `nights`;
/// `tarifaFija` a `airports` y `estudiantes`.
class ViajeParaCobro {
  const ViajeParaCobro({
    required this.servicio,
    required this.fecha,
    this.valorHora,
    this.valorMinutoExtra,
    this.minutosPactados,
    this.tarifaFija,
    required this.eventos,
    required this.estudiantes,
  });

  final Servicio servicio;

  /// "yyyy-MM-dd" (hora de Bogotá).
  final String fecha;
  final int? valorHora;
  final int? valorMinutoExtra;
  final int? minutosPactados;
  final int? tarifaFija;
  final List<EventoViaje> eventos;
  final List<EstudianteEnViaje> estudiantes;
}

const int _esperaGratisSeg = 300;
const int _toleranciaRevisarSeg = 120;

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

/// Calcula el cobro de un viaje (reglas de cobro 6.7 del spec).
///
/// Los tiempos son segundos enteros truncados (los milisegundos se descartan).
/// Lanza [StateError] si faltan `enCurso`/`finalizado` o los tiempos son
/// incoherentes, y [ArgumentError] si falta una tarifa del servicio.
ResultadoCobro calcularCobro(ViajeParaCobro v) {
  final eventos = [...v.eventos]
    ..sort((a, b) => a.telefonoAt.compareTo(b.telefonoAt));

  EventoViaje? primero(EstadoViaje e) {
    for (final ev in eventos) {
      if (ev.estado == e) return ev;
    }
    return null;
  }

  final enCurso = primero(EstadoViaje.enCurso);
  final finalizado = primero(EstadoViaje.finalizado);
  if (enCurso == null) throw StateError('El viaje no tiene evento enCurso');
  if (finalizado == null) {
    throw StateError('El viaje no tiene evento finalizado');
  }
  final enElPunto = primero(EstadoViaje.enElPunto);
  if (finalizado.telefonoAt.isBefore(enCurso.telefonoAt)) {
    throw StateError('El evento finalizado es anterior al primer enCurso');
  }
  if (enElPunto != null && enElPunto.telefonoAt.isAfter(enCurso.telefonoAt)) {
    throw StateError('El evento enElPunto es posterior al primer enCurso');
  }

  final segEspera = enElPunto == null
      ? 0
      : enCurso.telefonoAt.difference(enElPunto.telefonoAt).inSeconds;
  final segServicio =
      finalizado.telefonoAt.difference(enCurso.telefonoAt).inSeconds;

  final minutosServicio = _ceilDiv(segServicio, 60);
  final excedenteSeg =
      segEspera > _esperaGratisSeg ? segEspera - _esperaGratisSeg : 0;
  final minutosEsperaExcedente = _ceilDiv(excedenteSeg, 60);
  final minutosCobrables = minutosServicio + minutosEsperaExcedente;

  var minutosExtra = 0;
  final int totalViaje;
  if (v.servicio == Servicio.nights) {
    if (v.valorHora == null ||
        v.valorMinutoExtra == null ||
        v.minutosPactados == null) {
      throw ArgumentError(
          'Nights requiere valorHora, valorMinutoExtra y minutosPactados');
    }
    final pactados = v.minutosPactados!;
    final base = (v.valorHora! * pactados / 60).round();
    minutosExtra =
        minutosCobrables > pactados ? minutosCobrables - pactados : 0;
    totalViaje = base + minutosExtra * v.valorMinutoExtra!;
  } else {
    if (v.tarifaFija == null) {
      throw ArgumentError('${v.servicio.name} requiere tarifaFija');
    }
    totalViaje = v.tarifaFija!;
  }

  bool cubierto(EstudianteEnViaje e) =>
      (e.plan == Plan.semestral || e.plan == Plan.mensualidad) &&
      v.servicio == Servicio.estudiantes &&
      e.planHasta != null &&
      v.fecha.compareTo(e.planHasta!) <= 0;

  final pagan = v.estudiantes.where((e) => !cubierto(e)).length;
  final parte = pagan == 0 ? 0 : totalViaje ~/ pagan;
  var sobrante = pagan == 0 ? 0 : totalViaje - parte * pagan;

  final lineas = <LineaCobro>[];
  for (final e in v.estudiantes) {
    if (cubierto(e)) {
      lineas.add(LineaCobro(
        estudianteId: e.id,
        plan: e.plan,
        valor: 0,
        metodo: e.plan == Plan.semestral
            ? MetodoPago.semestral
            : MetodoPago.mensualidad,
        estadoPago: EstadoPago.pagado,
      ));
    } else {
      final extra = sobrante > 0 ? 1 : 0;
      sobrante -= extra;
      lineas.add(
          LineaCobro(estudianteId: e.id, plan: e.plan, valor: parte + extra));
    }
  }

  final revisar = eventos.any((e) =>
      e.servidorAt != null &&
      e.telefonoAt.difference(e.servidorAt!).inSeconds.abs() >
          _toleranciaRevisarSeg);

  return ResultadoCobro(
    segundosServicio: segServicio,
    minutosServicio: minutosServicio,
    minutosEsperaExcedente: minutosEsperaExcedente,
    minutosCobrables: minutosCobrables,
    minutosExtra: minutosExtra,
    totalViaje: totalViaje,
    lineas: lineas,
    revisar: revisar,
  );
}
