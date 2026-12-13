import 'package:carpool_core/carpool_core.dart';
import 'package:test/test.dart';

import 'ayudantes.dart';

void main() {
  test('Tarifas.iniciales', () {
    const t = Tarifas.iniciales;
    expect(t.nights.valorHora, 60000);
    expect(t.nights.valorMinutoExtra, 1000);
    expect(t.airports.semana, 70000);
    expect(t.airports.finDeSemanaYFestivo, 80000);
    expect(t.estudiantes.trayectoPorDefecto, 0);
  });

  test('enums se guardan con name', () {
    expect(EstadoViaje.enElPunto.name, 'enElPunto');
    expect(Plan.porViaje.name, 'porViaje');
  });

  test('Viaje ida y vuelta por toMap/fromMap conserva todos los campos', () {
    final v = Viaje(
      id: 'abc',
      orgId: 'principal',
      universidadId: 'u1',
      servicio: Servicio.nights,
      tipo: TipoViaje.aPedido,
      horarioId: 'h1',
      fecha: '2026-12-14',
      programadoPara: DateTime.utc(2026, 12, 15, 0, 30),
      estudiantes: const [
        EstudianteEnViaje(
            id: 'e1',
            nombre: 'Ana',
            telefono: '300',
            notas: 'n',
            plan: Plan.semestral,
            planHasta: '2027-06-30',
            metodoPagoHabitual: MetodoPago.nequi),
        EstudianteEnViaje(
            id: 'e2',
            nombre: 'Luis',
            telefono: '301',
            notas: '',
            plan: Plan.porViaje),
      ],
      origen: lugarA,
      paradas: const [lugarB],
      destino: lugarB,
      conductorId: 'c1',
      conductorNombre: 'Pedro',
      estado: EstadoViaje.enCurso,
      tarifa: const TarifaViaje(
          valorHora: 60000, valorMinutoExtra: 1000, minutosPactados: 90),
      editadoManual: true,
      avisos: const Avisos(recordatorio: true, alerta15: false),
      cobro: const ResultadoCobro(
          segundosServicio: 3600,
          minutosServicio: 60,
          minutosEsperaExcedente: 2,
          minutosCobrables: 62,
          minutosExtra: 0,
          totalViaje: 90000,
          lineas: [
            LineaCobro(
                estudianteId: 'e1',
                plan: Plan.semestral,
                valor: 0,
                metodo: MetodoPago.semestral,
                estadoPago: EstadoPago.pagado),
            LineaCobro(
                estudianteId: 'e2',
                plan: Plan.porViaje,
                valor: 90000,
                ajustadoManual: true),
          ],
          revisar: false),
      lineas: const [
        LineaCobro(
            estudianteId: 'e2',
            plan: Plan.porViaje,
            valor: 90000,
            metodo: MetodoPago.efectivo,
            estadoPago: EstadoPago.pendiente),
      ],
      revisar: true,
    );
    final m = v.toMap();
    expect(m['servicio'], 'nights');
    expect(m['estado'], 'enCurso');
    expect(m['programadoPara'], isA<DateTime>());
    expect(m['orgId'], 'principal');
    final v2 = Viaje.fromMap(m, id: 'abc');
    expect(v2, v);
    expect(v2.toMap(), m);
  });

  test('Viaje con tarifaFija y valores por omisión', () {
    final v = Viaje.fromMap({
      'universidadId': 'u1',
      'servicio': 'airports',
      'tipo': 'aPedido',
      'fecha': '2026-12-14',
      'programadoPara': DateTime.utc(2026, 12, 14, 12),
      'origen': {'texto': 'a', 'lat': 1, 'lng': 2},
      'destino': {'texto': 'b', 'lat': 1.5, 'lng': 2.5},
      'estado': 'pendiente',
      'tarifaFija': 80000,
    }, id: 'x');
    expect(v.tarifaFija, 80000);
    expect(v.tarifa, isNull);
    expect(v.orgId, 'principal');
    expect(v.paradas, isEmpty);
    expect(v.editadoManual, isFalse);
    expect(v.revisar, isFalse);
    expect(v.lineas, isNull);
    expect(v.cobro, isNull);
    expect(v.avisos, const Avisos());
    expect(Viaje.fromMap(v.toMap(), id: 'x'), v);
  });

  test('EventoViaje', () {
    final e = EventoViaje(
        estado: EstadoViaje.enCamino,
        telefonoAt: DateTime.utc(2026, 12, 14, 12, 0, 5),
        servidorAt: DateTime.utc(2026, 12, 14, 12, 0, 6),
        autorUid: 'c1');
    expect(EventoViaje.fromMap(e.toMap()), e);
    final sin = EventoViaje(
        estado: EstadoViaje.enCamino,
        telefonoAt: DateTime.utc(2026, 12, 14, 12));
    expect(EventoViaje.fromMap(sin.toMap()).servidorAt, isNull);
  });

  test('Universidad con tarifas', () {
    const u = Universidad(
      id: 'u1',
      nombre: 'Uni',
      ciudad: 'Bogotá',
      dominioCorreo: 'uni.edu.co',
      campus: Coordenada(lat: 4.7, lng: -74.0),
      tarifas: Tarifas.iniciales,
    );
    expect(Universidad.fromMap(u.toMap(), id: 'u1'), u);
    final t = u.toMap()['tarifas'] as Map<String, dynamic>;
    expect((t['nights'] as Map)['valorHora'], 60000);
    expect((t['airports'] as Map)['finDeSemanaYFestivo'], 80000);
  });

  test('Estudiante, Conductor, Horario, Ubicacion ida y vuelta', () {
    final e = Estudiante(
      id: 'e1',
      universidadId: 'u1',
      nombre: 'Ana',
      telefono: '300',
      direcciones: const [lugarA, lugarB],
      notas: 'x',
      plan: Plan.mensualidad,
      planHasta: '2026-12-31',
      metodoPagoHabitual: MetodoPago.daviplata,
      autorizoDatosEn: DateTime.utc(2026, 1, 1),
    );
    expect(Estudiante.fromMap(e.toMap(), id: 'e1'), e);

    const c = Conductor(
      id: 'c1',
      nombre: 'Pedro',
      telefono: '300',
      fotoUrl: 'http://f',
      vehiculo: Vehiculo(
          placa: 'ABC123', marca: 'K', modelo: '2020', color: 'rojo', cupos: 4),
      universidades: ['u1'],
      enTurno: true,
    );
    expect(Conductor.fromMap(c.toMap(), id: 'c1'), c);

    const h = Horario(
      id: 'h1',
      universidadId: 'u1',
      estudianteIds: ['e1'],
      dias: [1, 3, 5],
      horaRecogida: '06:30',
      origen: lugarA,
      destino: lugarB,
      conductorId: 'c1',
      desde: '2026-08-01',
      hasta: '2026-12-01',
      tarifaTrayecto: 12000,
      pausado: true,
    );
    expect(Horario.fromMap(h.toMap(), id: 'h1'), h);

    final u = Ubicacion(
        conductorId: 'c1',
        lat: 4.6,
        lng: -74.1,
        velocidad: 12.5,
        at: DateTime.utc(2026, 12, 14),
        universidades: const ['u1']);
    expect(Ubicacion.fromMap(u.toMap(), id: 'c1'), u);
  });
}
