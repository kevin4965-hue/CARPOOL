import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/features/mapa/mapa_page.dart';
import 'package:panel/features/mapa/marcador_conductor.dart' show FichaConductor;

import 'package:panel/comun/datos.dart' show ahoraProvider;

import 'ayudas.dart';

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);
const _fecha = '2026-12-09';
// 07:50 en Bogotá.
final _ahora = DateTime.utc(2026, 12, 9, 12, 50);

Conductor _cond(String id, {bool enTurno = true}) => Conductor(
  id: id,
  nombre: 'Cond $id',
  telefono: '300',
  vehiculo: const Vehiculo(
    placa: 'ABC123',
    marca: 'Kia',
    modelo: '2020',
    color: 'Gris',
    cupos: 3,
  ),
  universidades: const ['u1'],
  enTurno: enTurno,
);

Ubicacion _ubi(String id, DateTime at) => Ubicacion(
  conductorId: id,
  lat: 4.65,
  lng: -74.08,
  velocidad: 0,
  at: at,
  universidades: const ['u1'],
);

Viaje _viaje(String id, String hora, EstadoViaje estado, String? cid) => Viaje(
  id: id,
  universidadId: 'u1',
  servicio: Servicio.nights,
  tipo: TipoViaje.aPedido,
  fecha: _fecha,
  programadoPara: instanteBogota(_fecha, hora),
  estudiantes: const [EstudianteEnViaje(id: 'e1', nombre: 'Laura')],
  origen: _lugar,
  destino: const Lugar(texto: 'Campus', lat: 4.6, lng: -74.07),
  conductorId: cid,
  estado: estado,
);

void main() {
  group('marcadoresDe', () {
    test('color por estado, sin señal en gris, fuera de turno oculto', () {
      final m = marcadoresDe(
        conductores: [
          _cond('d'),
          _cond('a'),
          _cond('v'),
          _cond('s'),
          _cond('f', enTurno: false),
          _cond('sinUbi'),
        ],
        ubicaciones: [
          _ubi('d', _ahora),
          _ubi('a', _ahora),
          _ubi('v', _ahora),
          _ubi('s', _ahora.subtract(const Duration(minutes: 4))),
          _ubi('f', _ahora),
        ],
        viajesDeHoy: [
          _viaje('1', '09:00', EstadoViaje.asignado, 'a'),
          _viaje('2', '08:00', EstadoViaje.enCurso, 'v'),
        ],
        ahora: _ahora,
      );
      final porId = {for (final x in m) x.conductorId: x};
      expect(porId.keys.toSet(), {'d', 'a', 'v', 's'});
      expect(porId['d']!.color, colorDisponible);
      expect(porId['a']!.color, colorAsignado);
      expect(porId['v']!.color, colorEnViaje);
      expect(porId['s']!.color, colorSinSenal);
      expect(porId['s']!.etiquetaEstado, 'sin señal');
      expect(porId['d']!.hora, '07:50');
    });
  });

  test('iconoDe: sin señal es gris, no un pin de matiz 0 (rojo)', () {
    final m = marcadoresDe(
      conductores: [_cond('s'), _cond('v'), _cond('d')],
      ubicaciones: [
        _ubi('s', _ahora.subtract(const Duration(minutes: 4))),
        _ubi('v', _ahora),
        _ubi('d', _ahora),
      ],
      viajesDeHoy: [_viaje('2', '08:00', EstadoViaje.enCurso, 'v')],
      ahora: _ahora,
    );
    final porId = {for (final x in m) x.conductorId: iconoDe(x)};
    expect(porId['s']!.gris, isTrue);
    expect(porId['s']!.matiz, isNull);
    expect(porId['v']!.gris, isFalse);
    expect(porId['v']!.matiz, isNot(0));
    expect(porId['d']!.gris, isFalse);
  });

  testWidgets('la ficha muestra «sin señal» con ubicación de 4 minutos', (
    tester,
  ) async {
    final m = marcadoresDe(
      conductores: [_cond('c1')],
      ubicaciones: [_ubi('c1', _ahora.subtract(const Duration(minutes: 4)))],
      viajesDeHoy: const [],
      ahora: _ahora,
    ).single;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FichaConductor(marcador: m, viajes: const []),
        ),
      ),
    );
    expect(find.text('sin señal'), findsOneWidget);
    expect(find.text('Última posición: 07:46'), findsOneWidget);
  });

  testWidgets('la ficha muestra viaje actual y siguiente', (tester) async {
    final viajes = [
      _viaje('1', '08:00', EstadoViaje.enCurso, 'c1'),
      _viaje('2', '10:00', EstadoViaje.asignado, 'c1'),
    ];
    final m = marcadoresDe(
      conductores: [_cond('c1')],
      ubicaciones: [_ubi('c1', _ahora)],
      viajesDeHoy: viajes,
      ahora: _ahora,
    ).single;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FichaConductor(marcador: m, viajes: viajes),
        ),
      ),
    );
    expect(find.textContaining('Viaje actual: 08:00'), findsOneWidget);
    expect(find.textContaining('Siguiente: 10:00'), findsOneWidget);
    expect(find.text('en viaje'), findsOneWidget);
  });

  testWidgets('la página muestra la ficha al tocar un marcador', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await db.collection('conductores').doc('c1').set(_cond('c1').toMap());
    await db.collection('ubicaciones').doc('c1').set({
      ..._ubi('c1', _ahora).toMap(),
      'at': Timestamp.fromDate(_ahora),
    });
    await tester.pumpWidget(
      panel(
        despachador,
        db,
        hoy: _ahora,
        extra: [
          viajesRepoProvider.overrideWithValue(ViajesRepo(db, _AuthFalso())),
          constructorMapaProvider.overrideWithValue(
            (context, marcadores, alTocar) => Column(
              children: [
                for (final m in marcadores)
                  TextButton(
                    onPressed: () => alTocar(m.conductorId),
                    child: Text('marcador-${m.conductorId}'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mapa'));
    await tester.pumpAndSettle();
    expect(find.text('marcador-c1'), findsOneWidget);
    await tester.tap(find.text('marcador-c1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ficha-c1')), findsOneWidget);
    expect(find.text('disponible'), findsOneWidget);
  });

  testWidgets(
    'con el paso del tiempo, sin snapshots nuevos, el marcador pasa a sin señal',
    (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      var reloj = _ahora;
      await db.collection('conductores').doc('c1').set(_cond('c1').toMap());
      await db.collection('ubicaciones').doc('c1').set({
        ..._ubi('c1', _ahora).toMap(),
        'at': Timestamp.fromDate(_ahora),
      });
      await tester.pumpWidget(
        panel(
          despachador,
          db,
          extra: [
            ahoraProvider.overrideWithValue(() => reloj),
            viajesRepoProvider.overrideWithValue(ViajesRepo(db, _AuthFalso())),
            constructorMapaProvider.overrideWithValue(
              (context, marcadores, alTocar) => Column(
                children: [
                  for (final m in marcadores)
                    Text('marcador-${m.conductorId}-${m.etiquetaEstado}'),
                ],
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mapa'));
      await tester.pumpAndSettle();
      expect(find.text('marcador-c1-disponible'), findsOneWidget);

      reloj = _ahora.add(const Duration(minutes: 4));
      await tester.pump(intervaloPulso);
      await tester.pump();
      expect(find.text('marcador-c1-sin señal'), findsOneWidget);
    },
  );

  testWidgets(
    'pasada la medianoche, el conductor de un Nights de ayer sigue en viaje',
    (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      // 00:30 del 10 en Bogotá.
      final ahora = DateTime.utc(2026, 12, 10, 5, 30);
      await db.collection('conductores').doc('c1').set(_cond('c1').toMap());
      await db.collection('ubicaciones').doc('c1').set({
        ..._ubi('c1', ahora).toMap(),
        'at': Timestamp.fromDate(ahora),
      });
      await db.collection('viajes').doc('noche').set({
        ..._viaje('noche', '22:00', EstadoViaje.enCurso, 'c1').toMap(),
        'fecha': '2026-12-09',
        'programadoPara': Timestamp.fromDate(
          instanteBogota('2026-12-09', '22:00'),
        ),
      });
      await tester.pumpWidget(
        panel(
          despachador,
          db,
          hoy: ahora,
          extra: [
            viajesRepoProvider.overrideWithValue(ViajesRepo(db, _AuthFalso())),
            constructorMapaProvider.overrideWithValue(
              (context, marcadores, alTocar) => Column(
                children: [
                  for (final m in marcadores)
                    Text('marcador-${m.conductorId}-${m.etiquetaEstado}'),
                ],
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mapa'));
      await tester.pumpAndSettle();
      expect(find.text('marcador-c1-en viaje'), findsOneWidget);
    },
  );
}
