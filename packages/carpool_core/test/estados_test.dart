import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

import 'ayudantes.dart';

void main() {
  test('acciones del conductor siguen el orden del spec', () {
    expect(accionesConductor(EstadoViaje.asignado), [EstadoViaje.enCamino]);
    expect(accionesConductor(EstadoViaje.enCamino), [EstadoViaje.enElPunto]);
    expect(accionesConductor(EstadoViaje.enElPunto), [EstadoViaje.enCurso]);
    expect(accionesConductor(EstadoViaje.enCurso),
        [EstadoViaje.enEspera, EstadoViaje.finalizado]);
    expect(accionesConductor(EstadoViaje.enEspera),
        [EstadoViaje.enCurso, EstadoViaje.finalizado]);
    expect(accionesConductor(EstadoViaje.finalizado), isEmpty);
    expect(accionesConductor(EstadoViaje.cancelado), isEmpty);
    expect(accionesConductor(EstadoViaje.pendiente), isEmpty);
  });
  test('no se cancela un viaje en curso', () {
    expect(puedeCancelar(EstadoViaje.enCurso), isFalse);
    expect(puedeCancelar(EstadoViaje.enEspera), isFalse);
    expect(puedeCancelar(EstadoViaje.finalizado), isFalse);
    expect(puedeCancelar(EstadoViaje.enElPunto), isTrue);
    expect(puedeCancelar(EstadoViaje.pendiente), isTrue);
    expect(puedeCancelar(EstadoViaje.asignado), isTrue);
    expect(puedeCancelar(EstadoViaje.enCamino), isTrue);
  });
  test('estado del conductor', () {
    expect(
        estadoConductor(
            enTurno: false, viajesDeHoy: [viaje(EstadoViaje.enCurso)]),
        EstadoConductor.fueraDeTurno);
    expect(
        estadoConductor(
            enTurno: true, viajesDeHoy: [viaje(EstadoViaje.enEspera)]),
        EstadoConductor.enViaje);
    expect(
        estadoConductor(
            enTurno: true, viajesDeHoy: [viaje(EstadoViaje.asignado)]),
        EstadoConductor.asignado);
    expect(
        estadoConductor(
            enTurno: true, viajesDeHoy: [viaje(EstadoViaje.finalizado)]),
        EstadoConductor.disponible);
    expect(estadoConductor(enTurno: true, viajesDeHoy: []),
        EstadoConductor.disponible);
  });
  test('enViaje tiene prioridad sobre asignado', () {
    expect(
        estadoConductor(enTurno: true, viajesDeHoy: [
          viaje(EstadoViaje.asignado, id: 'a'),
          viaje(EstadoViaje.enCamino, id: 'b'),
        ]),
        EstadoConductor.enViaje);
  });
  test('pesos colombianos', () {
    expect(formatoPesos(62400), r'$ 62.400');
    expect(formatoPesos(1250000), r'$ 1.250.000');
    expect(formatoPesos(0), r'$ 0');
    expect(formatoPesos(999), r'$ 999');
    expect(formatoPesos(-1500), r'-$ 1.500');
  });
}
