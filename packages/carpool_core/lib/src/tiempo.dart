/// Bogotá es UTC-5 todo el año (sin horario de verano).
const Duration _desfaseBogota = Duration(hours: 5);

String _dos(int n) => n.toString().padLeft(2, '0');

/// Fecha "yyyy-MM-dd" en hora de Bogotá del [instante].
String fechaBogota(DateTime instante) {
  final l = instante.toUtc().subtract(_desfaseBogota);
  return '${l.year.toString().padLeft(4, '0')}-${_dos(l.month)}-${_dos(l.day)}';
}

/// "HH:mm" en hora de Bogotá del [instante].
String horaBogota(DateTime instante) {
  final l = instante.toUtc().subtract(_desfaseBogota);
  return '${_dos(l.hour)}:${_dos(l.minute)}';
}

/// Instante UTC de la [fecha] "yyyy-MM-dd" a la [horaHHmm] "HH:mm" de Bogotá.
DateTime instanteBogota(String fecha, String horaHHmm) {
  final f = fecha.split('-').map(int.parse).toList();
  final h = horaHHmm.split(':').map(int.parse).toList();
  return DateTime.utc(f[0], f[1], f[2], h[0], h[1]).add(_desfaseBogota);
}

/// Suma [dias] (pueden ser negativos) a una fecha "yyyy-MM-dd".
String sumarDias(String fecha, int dias) {
  final f = fecha.split('-').map(int.parse).toList();
  final d = DateTime.utc(f[0], f[1], f[2]).add(Duration(days: dias));
  return '${d.year.toString().padLeft(4, '0')}-${_dos(d.month)}-${_dos(d.day)}';
}
