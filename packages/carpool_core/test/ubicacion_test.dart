import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

void main() {
  final t = DateTime.utc(2026, 12, 9, 12);
  Duration s(int n) => Duration(seconds: n);

  test('sinSenal: más de 180 s', () {
    expect(sinSenal(t, t.add(s(180))), isFalse);
    expect(sinSenal(t, t.add(s(181))), isTrue);
  });

  test('debeEnviarUbicacion', () {
    expect(debeEnviarUbicacion(ultimoEnvio: null, ahora: t, velocidadMs: 0), isTrue);
    expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(s(15)), velocidadMs: 5), isTrue);
    expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(s(14)), velocidadMs: 5), isFalse);
    expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(s(59)), velocidadMs: 0.5), isFalse);
    expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(s(60)), velocidadMs: 0.5), isTrue);
    expect(debeEnviarUbicacion(ultimoEnvio: t, ahora: t.add(s(15)), velocidadMs: 1.5), isTrue);
  });
}
