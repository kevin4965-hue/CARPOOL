import 'package:carpool_core/carpool_core.dart';

String _dos(int n) => n.toString().padLeft(2, '0');

/// "HH:mm" en hora de Bogotá (UTC−5 todo el año).
String horaBogota(DateTime instante) {
  final l = instante.toUtc().subtract(const Duration(hours: 5));
  return '${_dos(l.hour)}:${_dos(l.minute)}';
}

/// Minutos desde las 00:00 de Bogotá del día de [instante].
int minutosDelDiaBogota(DateTime instante) {
  final l = instante.toUtc().subtract(const Duration(hours: 5));
  return l.hour * 60 + l.minute;
}

/// Suma [dias] a una fecha "yyyy-MM-dd".
String sumarDias(String fecha, int dias) {
  final d = DateTime.utc(
    int.parse(fecha.substring(0, 4)),
    int.parse(fecha.substring(5, 7)),
    int.parse(fecha.substring(8, 10)),
  ).add(Duration(days: dias));
  return fechaBogota(d.add(const Duration(hours: 5)));
}

/// Interpreta "yyyy-MM-dd" (calendario válido) o devuelve `null`.
DateTime? parseFecha(String texto) {
  final t = texto.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return null;
  final d = DateTime.tryParse(t);
  if (d == null) return null;
  final y = int.parse(t.substring(0, 4));
  final m = int.parse(t.substring(5, 7));
  final dd = int.parse(t.substring(8, 10));
  return d.year == y && d.month == m && d.day == dd ? d : null;
}

/// Normaliza "H:mm" o "HH:mm" a "HH:mm"; `null` si no es una hora válida.
String? normalizarHora(String texto) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(texto.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final mi = int.parse(m.group(2)!);
  if (h > 23 || mi > 59) return null;
  return '${_dos(h)}:${_dos(mi)}';
}

/// Siguiente media hora con al menos 30 min de margen sobre [ahora].
DateTime horaPorDefecto(DateTime ahora) {
  const medio = 30 * 60 * 1000;
  final ms = ahora
      .toUtc()
      .add(const Duration(minutes: 30))
      .millisecondsSinceEpoch;
  final techo = ((ms + medio - 1) ~/ medio) * medio;
  return DateTime.fromMillisecondsSinceEpoch(techo, isUtc: true);
}
