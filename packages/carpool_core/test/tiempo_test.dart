import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

void main() {
  test('hora Bogotá cerca de medianoche', () {
    expect(instanteBogota('2026-12-14', '19:30'),
        DateTime.utc(2026, 12, 15, 0, 30));
    expect(fechaBogota(DateTime.utc(2026, 12, 15, 0, 30)), '2026-12-14');
  });
  test('fechaBogota en el límite', () {
    expect(fechaBogota(DateTime.utc(2026, 12, 15, 4, 59)), '2026-12-14');
    expect(fechaBogota(DateTime.utc(2026, 12, 15, 5, 0)), '2026-12-15');
  });
  test('instanteBogota por la mañana', () {
    expect(instanteBogota('2026-12-14', '06:15'),
        DateTime.utc(2026, 12, 14, 11, 15));
    expect(instanteBogota('2026-12-14', '06:15').isUtc, isTrue);
  });
  test('sumarDias cruza meses y años, también hacia atrás', () {
    expect(sumarDias('2026-12-31', 1), '2027-01-01');
    expect(sumarDias('2027-01-01', -1), '2026-12-31');
    expect(sumarDias('2028-03-01', -1), '2028-02-29');
    expect(sumarDias('2026-12-10', 0), '2026-12-10');
  });
}
