import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movil/app.dart';
import 'package:movil/features/conductor/cronometro.dart' show ahoraProvider;
import 'package:movil/features/despachador/agenda_page.dart';
import 'package:movil/features/despachador/mapa_page.dart';

import 'ayudas.dart';

// 09:00 en Bogotá.
final reloj = DateTime.utc(2026, 12, 10, 14);
const fecha = '2026-12-10';

Map<String, dynamic> viaje(
  String id,
  DateTime t, {
  String? conductor,
  String? nombreConductor,
  EstadoViaje estado = EstadoViaje.pendiente,
}) {
  final m = Viaje(
    id: id,
    universidadId: 'u1',
    servicio: Servicio.estudiantes,
    tipo: TipoViaje.aPedido,
    fecha: fecha,
    programadoPara: t,
    origen: Lugar(texto: 'Origen $id', lat: 4.6, lng: -74.0),
    destino: const Lugar(texto: 'Destino', lat: 4.7, lng: -74.1),
    estado: estado,
    conductorId: conductor,
    conductorNombre: nombreConductor,
    tarifaFija: 10000,
  ).toMap().map((k, v) => MapEntry(k, v is DateTime ? Timestamp.fromDate(v) : v));
  if (conductor == null) {
    m.remove('conductorId');
    m.remove('conductorNombre');
  }
  return m;
}

Future<void> sembrarConductor(Entorno e, String id, {bool enTurno = true}) =>
    e.db.collection('conductores').doc(id).set({
      'nombre': 'Cond $id',
      'telefono': '300',
      'vehiculo': const Vehiculo(
        placa: 'ABC123',
        marca: 'Kia',
        modelo: '2020',
        color: 'Gris',
        cupos: 4,
      ).toMap(),
      'universidades': ['u1'],
      'enTurno': enTurno,
      'activo': true,
    });

class RepoAsignar extends ViajesRepo {
  RepoAsignar(super.db, super.auth, {this.modo = 'ok'});
  final String modo;
  final llamadas = <List<String?>>[];

  @override
  Future<void> asignar(String id, String? cid, String? nombre) {
    llamadas.add([id, cid, nombre]);
    if (modo == 'falla') return Future.error(StateError('sin permiso'));
    if (modo == 'cuelga') return Completer<void>().future;
    return Future.value();
  }
}

Widget app(Entorno e, {List<Override> extra = const []}) => ProviderScope(
  overrides: [
    ...e.overrides,
    ahoraProvider.overrideWithValue(() => reloj),
    esperaAsignarProvider.overrideWithValue(const Duration(seconds: 1)),
    ...extra,
  ],
  child: const MovilApp(),
);

/// Entorno de despachador con tres viajes: uno asignado temprano, uno sin
/// asignar tarde y uno sin asignar a 10 min (alerta).
Future<Entorno> escenario({Rol rol = Rol.despachador}) async {
  final e = Entorno(sesionDe(rol));
  await sembrarConductor(e, 'c1');
  await sembrarConductor(e, 'c2');
  final v = e.db.collection('viajes');
  await v
      .doc('asig')
      .set(
        viaje(
          'asig',
          DateTime.utc(2026, 12, 10, 17), // 12:00
          conductor: 'c1',
          nombreConductor: 'Cond c1',
          estado: EstadoViaje.asignado,
        ),
      );
  await v.doc('tarde').set(viaje('tarde', DateTime.utc(2026, 12, 10, 20)));
  await v.doc('ya').set(viaje('ya', DateTime.utc(2026, 12, 10, 14, 10)));
  return e;
}

String ruta(WidgetTester t) => GoRouterState.of(
  t.element(find.byType(Scaffold).first),
).uri.toString();

void main() {
  testWidgets('la agenda muestra los no asignados arriba', (t) async {
    final e = await escenario();
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();

    expect(find.text('Sin asignar (2)'), findsOneWidget);
    final yaY = t.getTopLeft(find.byKey(const ValueKey('tarjeta-ya'))).dy;
    final tardeY = t.getTopLeft(find.byKey(const ValueKey('tarjeta-tarde'))).dy;
    final asigY = t.getTopLeft(find.byKey(const ValueKey('tarjeta-asig'))).dy;
    expect(yaY, lessThan(tardeY));
    expect(tardeY, lessThan(asigY));
  });

  testWidgets('la alerta se pinta en rojo solo donde corresponde', (t) async {
    final e = await escenario();
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('alerta-ya')), findsOneWidget);
    expect(find.byKey(const ValueKey('alerta-tarde')), findsNothing);
    expect(find.byKey(const ValueKey('alerta-asig')), findsNothing);
    final c = Theme.of(t.element(find.byType(Scaffold).first)).colorScheme;
    Color? fondo(String id) => t
        .widget<Card>(
          find.descendant(
            of: find.byKey(ValueKey('tarjeta-$id')),
            matching: find.byType(Card),
          ),
        )
        .color;
    expect(fondo('ya'), c.errorContainer);
    expect(fondo('tarde'), c.secondaryContainer);
  });

  testWidgets('tocar una tarjeta y elegir conductor llama a asignar', (
    t,
  ) async {
    final e = await escenario();
    final repo = RepoAsignar(e.db, e.auth);
    await t.pumpWidget(
      app(e, extra: [viajesRepoProvider.overrideWithValue(repo)]),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('tarjeta-tarde')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('conductor-c2')));
    await t.pumpAndSettle();

    expect(repo.llamadas, [
      ['tarde', 'c2', 'Cond c2'],
    ]);
  });

  testWidgets('reasignar: «Quitar conductor» llama a asignar con null', (
    t,
  ) async {
    final e = await escenario();
    final repo = RepoAsignar(e.db, e.auth);
    await t.pumpWidget(
      app(e, extra: [viajesRepoProvider.overrideWithValue(repo)]),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('tarjeta-asig')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('quitar-conductor')));
    await t.pumpAndSettle();

    expect(repo.llamadas, [
      ['asig', null, null],
    ]);
  });

  testWidgets('si asignar falla se avisa con un SnackBar', (t) async {
    final e = await escenario();
    final repo = RepoAsignar(e.db, e.auth, modo: 'falla');
    await t.pumpWidget(
      app(e, extra: [viajesRepoProvider.overrideWithValue(repo)]),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('tarjeta-tarde')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('conductor-c1')));
    await t.pumpAndSettle();

    expect(find.textContaining('No se pudo asignar el viaje'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sin red asignar no bloquea ni lanza: avisa tras la espera', (
    t,
  ) async {
    final e = await escenario();
    final repo = RepoAsignar(e.db, e.auth, modo: 'cuelga');
    await t.pumpWidget(
      app(e, extra: [viajesRepoProvider.overrideWithValue(repo)]),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('tarjeta-tarde')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('conductor-c1')));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump();

    expect(find.textContaining('Sin conexión'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  group('notificaciones', () {
    testWidgets('despachador: abre la agenda con la ficha del viaje', (
      t,
    ) async {
      final e = await escenario();
      await t.pumpWidget(app(e));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsNothing);

      e.aperturas.control.add({'viajeId': 'tarde', 'tipo': 'alerta'});
      await t.pumpAndSettle();

      expect(ruta(t), '/despachador?viaje=tarde&n=1');
      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);
    });

    testWidgets('conductor: abre la pantalla de su viaje', (t) async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      await e.db
          .collection('viajes')
          .doc('v1')
          .set(viajeDoc(e.sesionActual.uid, EstadoViaje.asignado, reloj));
      await t.pumpWidget(app(e));
      await t.pumpAndSettle();

      e.aperturas.control.add({'viajeId': 'v1'});
      await t.pumpAndSettle();

      expect(ruta(t), '/conductor/viaje/v1');
      expect(find.textContaining('Hora:'), findsOneWidget);
    });

    testWidgets('arranque en frío con la sesión aún sin lista: espera', (
      t,
    ) async {
      final sesion = StreamController<Sesion?>();
      addTearDown(sesion.close);
      final e = Entorno(
        sesionDe(Rol.despachador),
        flujoSesion: () => sesion.stream,
      );
      await sembrarConductor(e, 'c1');
      await e.db
          .collection('viajes')
          .doc('tarde')
          .set(viaje('tarde', DateTime.utc(2026, 12, 10, 20)));
      e.aperturas.arranque = {'viajeId': 'tarde'};
      await t.pumpWidget(app(e));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsNothing);

      sesion.add(e.sesionActual);
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);
    });

    testWidgets('repetir la notificación del mismo viaje reabre la ficha', (
      t,
    ) async {
      final e = await escenario();
      await t.pumpWidget(app(e));
      await t.pumpAndSettle();

      e.aperturas.control.add({'viajeId': 'tarde'});
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);
      // Repetida con la ficha abierta: no se apila otra hoja.
      e.aperturas.control.add({'viajeId': 'tarde'});
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);

      await t.tapAt(const Offset(10, 10)); // cierra la hoja
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsNothing);

      e.aperturas.control.add({'viajeId': 'tarde'});
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);
    });

    testWidgets('el primer snapshot sin el viaje no da falso «no está»', (
      t,
    ) async {
      final e = await escenario();
      final viajes = StreamController<List<Viaje>>();
      addTearDown(viajes.close);
      await t.pumpWidget(
        app(
          e,
          extra: [
            viajesDelDiaProvider(fecha).overrideWith((ref) => viajes.stream),
          ],
        ),
      );
      viajes.add(const []); // snapshot de caché sin el viaje
      await t.pumpAndSettle();
      e.aperturas.control.add({'viajeId': 'tarde'});
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('no está en la agenda'), findsNothing);

      viajes.add([
        Viaje(
          id: 'tarde',
          universidadId: 'u1',
          servicio: Servicio.estudiantes,
          tipo: TipoViaje.aPedido,
          fecha: fecha,
          programadoPara: DateTime.utc(2026, 12, 10, 20),
          origen: const Lugar(texto: 'O', lat: 4.6, lng: -74.0),
          destino: const Lugar(texto: 'D', lat: 4.7, lng: -74.1),
          estado: EstadoViaje.pendiente,
          tarifaFija: 10000,
        ),
      ]);
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('ficha-tarde')), findsOneWidget);
      expect(find.textContaining('no está en la agenda'), findsNothing);
    });

    testWidgets('un viaje que nunca llega avisa pasado el plazo', (t) async {
      final e = await escenario();
      await t.pumpWidget(
        app(
          e,
          extra: [
            esperaViajeProvider.overrideWithValue(const Duration(seconds: 2)),
          ],
        ),
      );
      await t.pumpAndSettle();
      e.aperturas.control.add({'viajeId': 'no-existe'});
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('no está en la agenda'), findsNothing);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(find.textContaining('no está en la agenda'), findsOneWidget);
    });

    testWidgets('un mensaje sin viajeId se ignora', (t) async {
      final e = await escenario();
      await t.pumpWidget(app(e));
      await t.pumpAndSettle();

      e.aperturas.control.add({'tipo': 'alerta'});
      e.aperturas.control.add({'viajeId': ''});
      await t.pumpAndSettle();

      expect(ruta(t), '/despachador');
      expect(find.byType(FichaViaje), findsNothing);
    });
  });

  group('mapa', () {
    testWidgets('marcadores con el color por estado del panel', (t) async {
      final e = await escenario();
      await e.db.collection('ubicaciones').doc('c1').set({
        'lat': 4.65,
        'lng': -74.08,
        'velocidad': 0,
        'at': Timestamp.fromDate(reloj.subtract(const Duration(seconds: 30))),
        'universidades': ['u1'],
      });
      List<MarcadorModelo> vistos = const [];
      await t.pumpWidget(
        app(
          e,
          extra: [
            constructorMapaProvider.overrideWithValue((
              context,
              marcadores,
              alTocar,
            ) {
              vistos = marcadores;
              return Column(
                children: [
                  for (final m in marcadores)
                    TextButton(
                      key: ValueKey('pin-${m.conductorId}'),
                      onPressed: () => alTocar(m.conductorId),
                      child: Text(m.nombre),
                    ),
                ],
              );
            }),
          ],
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mapa'));
      await t.pumpAndSettle();

      expect(vistos, hasLength(1));
      // c1 tiene un viaje asignado => color de «asignado».
      expect(vistos.single.color, colorAsignado);
      await t.tap(find.byKey(const ValueKey('pin-c1')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('ficha-c1')), findsOneWidget);
      expect(find.textContaining('Origen asig'), findsOneWidget);
    });
  });

  group('reloj y medianoche', () {
    Future<void> ubicacion(Entorno e, DateTime at) =>
        e.db.collection('ubicaciones').doc('c1').set({
          'lat': 4.65,
          'lng': -74.08,
          'velocidad': 0,
          'at': Timestamp.fromDate(at),
          'universidades': ['u1'],
        });

    Widget conReloj(Entorno e, DateTime Function() ahora) => ProviderScope(
      overrides: [
        ...e.overrides,
        ahoraProvider.overrideWithValue(ahora),
        esperaAsignarProvider.overrideWithValue(const Duration(seconds: 1)),
        constructorMapaProvider.overrideWithValue(
          (context, marcadores, alTocar) => Column(
            children: [
              for (final m in marcadores)
                Text('pin-${m.conductorId}-${m.etiquetaEstado}'),
            ],
          ),
        ),
      ],
      child: const MovilApp(),
    );

    testWidgets('el pin pasa a «sin señal» solo con el paso del tiempo', (
      t,
    ) async {
      final e = Entorno(sesionDe(Rol.despachador));
      await sembrarConductor(e, 'c1');
      await ubicacion(e, reloj);
      var ahora = reloj;
      await t.pumpWidget(conReloj(e, () => ahora));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mapa'));
      await t.pumpAndSettle();
      expect(find.text('pin-c1-disponible'), findsOneWidget);

      ahora = reloj.add(const Duration(minutes: 4));
      await t.pump(intervaloPulso);
      await t.pump();
      expect(find.text('pin-c1-sin señal'), findsOneWidget);
    });

    testWidgets(
      'pasada la medianoche, un Nights de ayer en curso sigue en la agenda y '
      'su conductor en viaje',
      (t) async {
        // 00:30 del 11 en Bogotá; el viaje es del 10 a las 22:00.
        final ahora = DateTime.utc(2026, 12, 11, 5, 30);
        final e = Entorno(sesionDe(Rol.despachador));
        await sembrarConductor(e, 'c1');
        await ubicacion(e, ahora);
        await e.db
            .collection('viajes')
            .doc('noche')
            .set(
              viaje(
                'noche',
                DateTime.utc(2026, 12, 11, 3),
                conductor: 'c1',
                nombreConductor: 'Cond c1',
                estado: EstadoViaje.enCurso,
              ),
            );
        await e.db
            .collection('viajes')
            .doc('fin')
            .set(
              viaje(
                'fin',
                DateTime.utc(2026, 12, 11, 1),
                conductor: 'c1',
                nombreConductor: 'Cond c1',
                estado: EstadoViaje.finalizado,
              ),
            );
        await t.pumpWidget(conReloj(e, () => ahora));
        await t.pumpAndSettle();
        expect(find.text('Hoy · 2026-12-11'), findsOneWidget);
        expect(find.byKey(const ValueKey('tarjeta-noche')), findsOneWidget);
        expect(find.byKey(const ValueKey('tarjeta-fin')), findsNothing);

        await t.tap(find.byTooltip('Mapa'));
        await t.pumpAndSettle();
        expect(find.text('pin-c1-en viaje'), findsOneWidget);
      },
    );
  });
}
