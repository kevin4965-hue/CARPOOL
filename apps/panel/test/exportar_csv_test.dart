import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:panel/features/finalizados/exportar_csv.dart';

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);

Viaje _viaje({
  List<LineaCobro>? lineas,
  List<EstudianteEnViaje> estudiantes = const [],
  String? conductor,
  bool revisar = false,
}) => Viaje(
  id: 'v1',
  universidadId: 'u1',
  servicio: Servicio.nights,
  tipo: TipoViaje.aPedido,
  fecha: '2026-12-09',
  programadoPara: instanteBogota('2026-12-09', '06:30'),
  estudiantes: estudiantes,
  origen: _lugar,
  destino: _lugar,
  conductorNombre: conductor,
  estado: EstadoViaje.finalizado,
  cobro: const ResultadoCobro(
    segundosServicio: 3000,
    minutosServicio: 50,
    minutosEsperaExcedente: 0,
    minutosCobrables: 50,
    minutosExtra: 0,
    totalViaje: 60000,
    lineas: [],
    revisar: false,
  ),
  lineas: lineas,
  revisar: revisar,
);

LineaCobro _linea(String id, int valor) => LineaCobro(
  estudianteId: id,
  plan: Plan.porViaje,
  valor: valor,
  metodo: MetodoPago.nequi,
  estadoPago: EstadoPago.pendiente,
);

void main() {
  test('dos estudiantes: BOM, 3 renglones y comillas por el ;', () {
    final csv = generarCsv(
      [
        _viaje(
          estudiantes: const [
            EstudianteEnViaje(id: 'e1', nombre: 'Pérez; Ana'),
            EstudianteEnViaje(id: 'e2', nombre: 'Luis "El Mono"'),
          ],
          lineas: [_linea('e1', 30000), _linea('e2', 30000)],
          conductor: 'Carlos',
          revisar: true,
        ),
      ],
      {'u1': 'Universidad Uno'},
    );
    expect(csv.startsWith('﻿'), isTrue);
    final filas = csv.substring(1).split('\r\n');
    expect(filas.last, '');
    expect(filas.length - 1, 3);
    expect(
      filas[0],
      'fecha;hora;universidad;servicio;tipo;estudiante;conductor;estado;'
      'minutos_servicio;minutos_cobrables;total_viaje;valor_estudiante;'
      'metodo;estado_pago;revisar',
    );
    expect(
      filas[1],
      '2026-12-09;06:30;Universidad Uno;nights;aPedido;"Pérez; Ana";Carlos;'
      'finalizado;50;50;60000;30000;nequi;pendiente;si',
    );
    expect(filas[2], contains('"Luis ""El Mono"""'));
  });

  test('un viaje sin líneas sale en una fila con el estudiante vacío', () {
    final csv = generarCsv([_viaje()], const {});
    final filas = csv.substring(1).split('\r\n');
    expect(filas.length - 1, 2);
    expect(
      filas[1],
      '2026-12-09;06:30;u1;nights;aPedido;;;finalizado;50;50;60000;;;;no',
    );
  });

  test('neutraliza fórmulas: =, +, -, @ al inicio llevan apóstrofo', () {
    final csv = generarCsv(
      [
        _viaje(
          estudiantes: const [
            EstudianteEnViaje(id: 'e1', nombre: '=HYPERLINK("http://x";"y")'),
            EstudianteEnViaje(id: 'e2', nombre: '+57 300'),
            EstudianteEnViaje(id: 'e3', nombre: '-1'),
            EstudianteEnViaje(id: 'e4', nombre: '@SUM(A1)'),
          ],
          lineas: [
            _linea('e1', 1),
            _linea('e2', 2),
            _linea('e3', 3),
            _linea('e4', 4),
          ],
          conductor: '=1+1',
        ),
      ],
      const {'u1': 'Uni'},
    );
    final filas = csv.substring(1).split('\r\n');
    String estudiante(int i) => filas[i].split(';')[5];
    expect(filas[1], contains('"\'=HYPERLINK(""http://x"";""y"")"'));
    expect(estudiante(2), "'+57 300");
    expect(estudiante(3), "'-1");
    expect(estudiante(4), "'@SUM(A1)");
    expect(filas[2].split(';')[6], "'=1+1");
    // Las fechas y los números no se tocan.
    expect(filas[2].split(';')[0], '2026-12-09');
    expect(filas[2].split(';')[11], '2');
  });
}
