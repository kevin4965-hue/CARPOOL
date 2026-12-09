import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

void main() {
  test('festivos 2026', () {
    expect(festivosColombia(2026).map((f) => f.fecha), [
      '2026-01-01',
      '2026-01-12',
      '2026-03-23',
      '2026-04-02',
      '2026-04-03',
      '2026-05-01',
      '2026-05-18',
      '2026-06-08',
      '2026-06-15',
      '2026-06-29',
      '2026-07-20',
      '2026-08-07',
      '2026-08-17',
      '2026-10-12',
      '2026-11-02',
      '2026-11-16',
      '2026-12-08',
      '2026-12-25'
    ]);
    expect(festivosColombia(2026)[3].nombre, 'Jueves Santo');
    expect(esFestivo('2026-04-03'), isTrue);
    expect(esFestivo('2026-04-06'), isFalse);
  });

  test('festivos 2027', () {
    final f = festivosColombia(2027);
    expect(f.length, 18);
    expect(
        f.firstWhere((x) => x.nombre == 'Viernes Santo').fecha, '2027-03-26');
  });

  test('tarifaAirports', () {
    const t = TarifaAirports(semana: 70000, finDeSemanaYFestivo: 80000);
    expect(tarifaAirports(t, '2026-12-14'), 70000);
    expect(tarifaAirports(t, '2026-12-12'), 80000);
    expect(tarifaAirports(t, '2026-12-13'), 80000);
    expect(tarifaAirports(t, '2026-12-08'), 80000);
  });
}
