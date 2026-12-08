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
}
