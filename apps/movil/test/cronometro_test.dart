import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movil/features/conductor/cronometro.dart';

EventoViaje ev(EstadoViaje e, String hhmm) {
  final h = hhmm.split(':').map(int.parse).toList();
  return EventoViaje(
    estado: e,
    telefonoAt: DateTime.utc(2026, 12, 10, h[0], h[1]),
  );
}

DateTime hora(String hhmm) => ev(EstadoViaje.enCurso, hhmm).telefonoAt;

void main() {
  test('tiempoTranscurrido incluye las esperas', () {
    expect(
      tiempoTranscurrido([
        ev(EstadoViaje.enCurso, '10:00'),
        ev(EstadoViaje.enEspera, '10:30'),
        ev(EstadoViaje.enCurso, '11:00'),
      ], hora('11:10')),
      const Duration(minutes: 70),
    );
  });

  test('desde el primer enCurso hasta finalizado, sin importar el reloj', () {
    expect(
      tiempoTranscurrido([
        ev(EstadoViaje.enElPunto, '09:50'),
        ev(EstadoViaje.enCurso, '10:00'),
        ev(EstadoViaje.finalizado, '10:45'),
      ], hora('23:00')),
      const Duration(minutes: 45),
    );
  });

  test('sin enCurso es cero y nunca negativo; no depende del orden', () {
    expect(
      tiempoTranscurrido([ev(EstadoViaje.enElPunto, '09:50')], hora('11:00')),
      Duration.zero,
    );
    expect(
      tiempoTranscurrido([ev(EstadoViaje.enCurso, '12:00')], hora('11:00')),
      Duration.zero,
    );
    expect(
      tiempoTranscurrido([
        ev(EstadoViaje.finalizado, '10:45'),
        ev(EstadoViaje.enCurso, '10:00'),
      ], hora('23:00')),
      const Duration(minutes: 45),
    );
  });

  test('formatoDuracion', () {
    expect(formatoDuracion(const Duration(minutes: 65)), '1:05:00');
    expect(formatoDuracion(const Duration(seconds: 7)), '0:00:07');
  });
}
