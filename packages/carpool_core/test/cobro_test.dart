import 'dart:convert';
import 'dart:io';

import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

import 'ayudantes_cobro.dart';

void main() {
  final casos =
      jsonDecode(File('../../compartido/casos_cobro.json').readAsStringSync())
          as List;
  for (final c in casos) {
    test(c['nombre'] as String, () {
      final r = calcularCobro(
          viajeParaCobroDesdeJson(c['entrada'] as Map<String, dynamic>));
      final e = c['esperado'] as Map<String, dynamic>;
      for (final k in [
        'minutosServicio',
        'minutosEsperaExcedente',
        'minutosCobrables',
        'minutosExtra',
        'totalViaje',
        'revisar',
      ]) {
        if (e.containsKey(k)) expect(r.toMap()[k], e[k], reason: k);
      }
      if (e.containsKey('lineas')) {
        expect(r.lineas.map((l) => l.valor).toList(),
            (e['lineas'] as List).map((l) => l['valor']).toList());
        expect(r.lineas.map((l) => l.estudianteId).toList(),
            (e['lineas'] as List).map((l) => l['estudianteId']).toList());
      }
    });
  }

  ViajeParaCobro base(List<EventoViaje> eventos) => ViajeParaCobro(
        servicio: Servicio.estudiantes,
        fecha: '2026-12-14',
        tarifaFija: 12000,
        eventos: eventos,
        estudiantes: const [],
      );
  final t0 = DateTime.utc(2026, 12, 14, 22);
  EventoViaje ev(EstadoViaje s, int seg) =>
      EventoViaje(estado: s, telefonoAt: t0.add(Duration(seconds: seg)));

  test('sin finalizado lanza StateError', () {
    expect(() => calcularCobro(base([ev(EstadoViaje.enCurso, 0)])),
        throwsStateError);
  });
  test('sin enCurso lanza StateError', () {
    expect(() => calcularCobro(base([ev(EstadoViaje.finalizado, 60)])),
        throwsStateError);
  });
  test('ordena eventos por telefonoAt', () {
    final r = calcularCobro(base([
      ev(EstadoViaje.finalizado, 600),
      ev(EstadoViaje.enCurso, 0),
    ]));
    expect(r.minutosServicio, 10);
    expect(r.segundosServicio, 600);
  });
  test('líneas cubiertas llevan método y estadoPago; las que pagan no', () {
    final r = calcularCobro(ViajeParaCobro(
      servicio: Servicio.estudiantes,
      fecha: '2026-12-14',
      tarifaFija: 12000,
      eventos: [ev(EstadoViaje.enCurso, 0), ev(EstadoViaje.finalizado, 60)],
      estudiantes: const [
        EstudianteEnViaje(
            id: 'a',
            nombre: 'A',
            plan: Plan.mensualidad,
            planHasta: '2027-06-30'),
        EstudianteEnViaje(id: 'b', nombre: 'B'),
      ],
    ));
    expect(r.lineas[0].plan, Plan.mensualidad);
    expect(r.lineas[0].metodo, MetodoPago.mensualidad);
    expect(r.lineas[0].estadoPago, EstadoPago.pagado);
    expect(r.lineas[1].metodo, isNull);
    expect(r.lineas[1].estadoPago, isNull);
  });

  test('finalizado antes de enCurso lanza StateError', () {
    expect(
        () => calcularCobro(base([
              ev(EstadoViaje.enCurso, 60),
              ev(EstadoViaje.finalizado, 0),
            ])),
        throwsStateError);
  });
  test('enElPunto después de enCurso lanza StateError', () {
    expect(
        () => calcularCobro(base([
              ev(EstadoViaje.enCurso, 0),
              ev(EstadoViaje.enElPunto, 30),
              ev(EstadoViaje.finalizado, 60),
            ])),
        throwsStateError);
  });
  test('falta tarifa lanza ArgumentError', () {
    final eventos = [
      ev(EstadoViaje.enCurso, 0),
      ev(EstadoViaje.finalizado, 60),
    ];
    expect(
        () => calcularCobro(ViajeParaCobro(
            servicio: Servicio.airports,
            fecha: '2026-12-14',
            eventos: eventos,
            estudiantes: const [])),
        throwsArgumentError);
    expect(
        () => calcularCobro(ViajeParaCobro(
            servicio: Servicio.nights,
            fecha: '2026-12-14',
            valorHora: 60000,
            eventos: eventos,
            estudiantes: const [])),
        throwsArgumentError);
  });
}
