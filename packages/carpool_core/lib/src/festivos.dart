import 'modelos.dart';

/// Festivo nacional de Colombia.
class Festivo {
  const Festivo(this.fecha, this.nombre);

  /// Formato yyyy-MM-dd.
  final String fecha;
  final String nombre;
}

String _dos(int n) => n.toString().padLeft(2, '0');

String _fmt(DateTime d) => '${d.year}-${_dos(d.month)}-${_dos(d.day)}';

/// Domingo de Pascua (algoritmo gregoriano anónimo).
DateTime _pascua(int y) {
  final a = y % 19;
  final b = y ~/ 100;
  final c = y % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final mes = (h + l - 7 * m + 114) ~/ 31;
  final dia = (h + l - 7 * m + 114) % 31 + 1;
  return DateTime.utc(y, mes, dia);
}

/// Si la fecha no cae en lunes, pasa al lunes siguiente (Ley 51 de 1983).
DateTime _alLunes(DateTime d) {
  final dias = (DateTime.monday - d.weekday) % 7;
  return d.add(Duration(days: dias));
}

/// Festivos de Colombia del año, ordenados por fecha.
List<Festivo> festivosColombia(int anio) {
  final p = _pascua(anio);
  DateTime pascua(int dias) => p.add(Duration(days: dias));
  DateTime f(int m, int d) => DateTime.utc(anio, m, d);

  final lista = <(DateTime, String)>[
    (f(1, 1), 'Año Nuevo'),
    (_alLunes(f(1, 6)), 'Reyes Magos'),
    (_alLunes(f(3, 19)), 'San José'),
    (pascua(-3), 'Jueves Santo'),
    (pascua(-2), 'Viernes Santo'),
    (f(5, 1), 'Día del Trabajo'),
    (_alLunes(pascua(43)), 'Ascensión del Señor'),
    (_alLunes(pascua(64)), 'Corpus Christi'),
    (_alLunes(pascua(71)), 'Sagrado Corazón'),
    (_alLunes(f(6, 29)), 'San Pedro y San Pablo'),
    (f(7, 20), 'Día de la Independencia'),
    (f(8, 7), 'Batalla de Boyacá'),
    (_alLunes(f(8, 15)), 'Asunción de la Virgen'),
    (_alLunes(f(10, 12)), 'Día de la Raza'),
    (_alLunes(f(11, 1)), 'Todos los Santos'),
    (_alLunes(f(11, 11)), 'Independencia de Cartagena'),
    (f(12, 8), 'Inmaculada Concepción'),
    (f(12, 25), 'Navidad'),
  ];
  lista.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (d, n) in lista) Festivo(_fmt(d), n)];
}

final Map<int, Set<String>> _cache = {};

/// `fecha` en formato yyyy-MM-dd.
bool esFestivo(String fecha) {
  final anio = int.parse(fecha.substring(0, 4));
  return _cache
      .putIfAbsent(
          anio, () => {for (final f in festivosColombia(anio)) f.fecha})
      .contains(fecha);
}

/// Tarifa de Airports: fin de semana y festivo vs. semana.
int tarifaAirports(TarifaAirports t, String fecha) {
  final d = DateTime.utc(
    int.parse(fecha.substring(0, 4)),
    int.parse(fecha.substring(5, 7)),
    int.parse(fecha.substring(8, 10)),
  );
  final finDeSemana =
      d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
  return finDeSemana || esFestivo(fecha) ? t.finDeSemanaYFestivo : t.semana;
}
