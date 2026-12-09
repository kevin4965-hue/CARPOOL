import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_test/flutter_test.dart';

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);
// 00:30 del 10 en Bogotá.
final _ahora = DateTime.utc(2026, 12, 10, 5, 30);

Viaje _viaje(String id, String fecha, String hora, EstadoViaje estado,
        {String? conductor = 'c1'}) =>
    Viaje(
      id: id,
      universidadId: 'u1',
      servicio: Servicio.nights,
      tipo: TipoViaje.aPedido,
      fecha: fecha,
      programadoPara: instanteBogota(fecha, hora),
      origen: _lugar,
      destino: _lugar,
      conductorId: conductor,
      estado: estado,
    );

Conductor _cond(String id, {bool activo = true}) => Conductor(
      id: id,
      nombre: 'Cond $id',
      telefono: '300',
      vehiculo: const Vehiculo(
          placa: 'ABC123', marca: 'Kia', modelo: '2020', color: 'Gris', cupos: 3),
      universidades: const ['u1'],
      enTurno: true,
      activo: activo,
    );

Ubicacion _ubi(String id) => Ubicacion(
    conductorId: id,
    lat: 4.6,
    lng: -74.07,
    velocidad: 0,
    at: _ahora,
    universidades: const ['u1']);

void main() {
  group('conEnMarchaDeAyer', () {
    test('suma los viajes de ayer que siguen en marcha, sin duplicar', () {
      final hoy = [_viaje('h1', '2026-12-10', '08:00', EstadoViaje.asignado)];
      final ayer = [
        _viaje('noche', '2026-12-09', '22:00', EstadoViaje.enCurso),
        _viaje('espera', '2026-12-09', '23:00', EstadoViaje.enEspera),
        _viaje('fin', '2026-12-09', '20:00', EstadoViaje.finalizado),
        _viaje('asig', '2026-12-09', '21:00', EstadoViaje.asignado),
        _viaje('h1', '2026-12-09', '08:00', EstadoViaje.enCurso),
      ];
      expect(conEnMarchaDeAyer(hoy, ayer).map((v) => v.id),
          ['noche', 'espera', 'h1']);
    });

    test('el conductor de un Nights que cruzó la medianoche sigue en viaje',
        () {
      final m = marcadoresDe(
        conductores: [_cond('c1')],
        ubicaciones: [_ubi('c1')],
        viajesDeHoy: conEnMarchaDeAyer(const [], [
          _viaje('noche', '2026-12-09', '22:00', EstadoViaje.enCurso),
        ]),
        ahora: _ahora,
      ).single;
      expect(m.estado, EstadoConductor.enViaje);
      expect(m.etiquetaEstado, 'en viaje');
    });
  });

  test('marcadoresDe oculta a los conductores desactivados', () {
    final m = marcadoresDe(
      conductores: [_cond('c1'), _cond('off', activo: false)],
      ubicaciones: [_ubi('c1'), _ubi('off')],
      viajesDeHoy: const [],
      ahora: _ahora,
    );
    expect(m.map((x) => x.conductorId), ['c1']);
  });
}
