import 'package:carpool_core/carpool_core.dart';

import '../../comun/horas.dart';

const _encabezado = [
  'fecha',
  'hora',
  'universidad',
  'servicio',
  'tipo',
  'estudiante',
  'conductor',
  'estado',
  'minutos_servicio',
  'minutos_cobrables',
  'total_viaje',
  'valor_estudiante',
  'metodo',
  'estado_pago',
  'revisar',
];

String _campo(String s) =>
    s.contains(';') || s.contains('"') || s.contains('\n') || s.contains('\r')
    ? '"${s.replaceAll('"', '""')}"'
    : s;

/// CSV para Excel en español: separador `;`, BOM UTF-8 y `\r\n`.
///
/// Una fila por línea de estudiante; un viaje sin líneas sale en una fila con
/// los campos del estudiante vacíos para que no desaparezca del reporte.
String generarCsv(List<Viaje> viajes, Map<String, String> nombresUniversidad) {
  final filas = <List<String>>[_encabezado];
  for (final v in viajes) {
    final nombres = {for (final e in v.estudiantes) e.id: e.nombre};
    List<String> fila(LineaCobro? l) => [
      v.fecha,
      horaBogota(v.programadoPara),
      nombresUniversidad[v.universidadId] ?? v.universidadId,
      v.servicio.name,
      v.tipo.name,
      l == null ? '' : (nombres[l.estudianteId] ?? l.estudianteId),
      v.conductorNombre ?? '',
      v.estado.name,
      '${v.cobro?.minutosServicio ?? ''}',
      '${v.cobro?.minutosCobrables ?? ''}',
      '${v.cobro?.totalViaje ?? ''}',
      l == null ? '' : '${l.valor}',
      l?.metodo?.name ?? '',
      l?.estadoPago?.name ?? '',
      v.revisar ? 'si' : 'no',
    ];
    final lineas = v.lineas ?? const <LineaCobro>[];
    if (lineas.isEmpty) {
      filas.add(fila(null));
    } else {
      for (final l in lineas) {
        filas.add(fila(l));
      }
    }
  }
  return '﻿${filas.map((f) => f.map(_campo).join(';')).join('\r\n')}\r\n';
}
