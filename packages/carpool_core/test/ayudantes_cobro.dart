import 'package:carpool_core/carpool_core.dart';

/// Construye un [ViajeParaCobro] desde una `entrada` de casos_cobro.json.
ViajeParaCobro viajeParaCobroDesdeJson(Map<String, dynamic> j) {
  DateTime? fecha(Object? v) => v == null ? null : DateTime.parse(v as String);
  return ViajeParaCobro(
    servicio: Servicio.values.byName(j['servicio'] as String),
    fecha: j['fecha'] as String,
    valorHora: (j['valorHora'] as num?)?.toInt(),
    valorMinutoExtra: (j['valorMinutoExtra'] as num?)?.toInt(),
    minutosPactados: (j['minutosPactados'] as num?)?.toInt(),
    tarifaFija: (j['tarifaFija'] as num?)?.toInt(),
    eventos: [
      for (final e in j['eventos'] as List)
        EventoViaje(
          estado: EstadoViaje.values.byName(e['estado'] as String),
          telefonoAt: fecha(e['telefonoAt'])!,
          servidorAt: fecha(e['servidorAt']),
        ),
    ],
    estudiantes: [
      for (final e in j['estudiantes'] as List)
        EstudianteEnViaje(
          id: e['id'] as String,
          nombre: 'Estudiante ${e['id']}',
          telefono: '3000000000',
          plan: Plan.values.byName(e['plan'] as String),
          planHasta: e['planHasta'] as String?,
        ),
    ],
  );
}
