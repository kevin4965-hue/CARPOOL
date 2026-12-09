import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/features/finalizados/detalle_cobro.dart';
import 'package:panel/features/finalizados/finalizados_page.dart';

import 'ayudas.dart';

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class ViajesAjusteEspia extends ViajesRepo {
  ViajesAjusteEspia(FirebaseFirestore db, {this.falla = false})
    : super(db, _AuthFalso());
  final bool falla;
  final ajustes =
      <
        ({
          String id,
          String est,
          int? valor,
          MetodoPago? metodo,
          EstadoPago? pago,
        })
      >[];

  @override
  Future<void> ajustarLinea(
    String id,
    String estudianteId, {
    int? valor,
    MetodoPago? metodo,
    EstadoPago? estadoPago,
  }) async {
    ajustes.add((
      id: id,
      est: estudianteId,
      valor: valor,
      metodo: metodo,
      pago: estadoPago,
    ));
    if (falla) throw StateError('sin red');
  }
}

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);
const _fecha = '2026-12-09';
// Mediodía en Bogotá.
final _ahora = DateTime.utc(2026, 12, 9, 17);

Future<void> _finalizado(
  FakeFirebaseFirestore db,
  String id, {
  bool revisar = false,
  EstadoPago pago = EstadoPago.pendiente,
}) => db.collection('viajes').doc(id).set({
  ...Viaje(
    id: id,
    universidadId: 'u1',
    servicio: Servicio.nights,
    tipo: TipoViaje.aPedido,
    fecha: _fecha,
    programadoPara: instanteBogota(_fecha, '06:30'),
    estudiantes: const [EstudianteEnViaje(id: 'e1', nombre: 'Laura')],
    origen: _lugar,
    destino: _lugar,
    conductorNombre: 'Carlos',
    estado: EstadoViaje.finalizado,
    cobro: const ResultadoCobro(
      segundosServicio: 3000,
      minutosServicio: 50,
      minutosEsperaExcedente: 0,
      minutosCobrables: 50,
      minutosExtra: 0,
      totalViaje: 62400,
      lineas: [],
      revisar: false,
    ),
    lineas: [
      LineaCobro(
        estudianteId: 'e1',
        plan: Plan.porViaje,
        valor: 62400,
        metodo: MetodoPago.efectivo,
        estadoPago: pago,
      ),
    ],
    revisar: revisar,
  ).toMap(),
  'programadoPara': Timestamp.fromDate(instanteBogota(_fecha, '06:30')),
});

Future<void> _abrir(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Finalizados').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('editar el valor llama ajustarLinea con el valor', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1');
    final repo = ViajesAjusteEspia(db);
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.tap(find.text('Nights'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '62400'), '20000');
    await tester.tap(find.byTooltip('Guardar valor'));
    await tester.pumpAndSettle();
    expect(repo.ajustes.single.id, 'v1');
    expect(repo.ajustes.single.est, 'e1');
    expect(repo.ajustes.single.valor, 20000);
    expect(repo.ajustes.single.metodo, isNull);
  });

  testWidgets('marcar Pagado envía solo el estado de pago', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1');
    final repo = ViajesAjusteEspia(db);
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.tap(find.text('Nights'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(repo.ajustes.single.pago, EstadoPago.pagado);
    expect(repo.ajustes.single.valor, isNull);
  });

  testWidgets('si falla el ajuste se avisa con un SnackBar', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1');
    final repo = ViajesAjusteEspia(db, falla: true);
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.tap(find.text('Nights'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo guardar el ajuste'), findsOneWidget);
  });

  testWidgets('un viaje revisar muestra la insignia', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1', revisar: true);
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(ViajesAjusteEspia(db))],
      ),
    );
    expect(find.text('Revisar'), findsOneWidget);
  });

  testWidgets('sin revisar no hay insignia y el filtro Pagados oculta', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1');
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(ViajesAjusteEspia(db))],
      ),
    );
    expect(find.text('Revisar'), findsNothing);
    expect(find.text('Nights'), findsOneWidget);
    await tester.tap(find.text('Pagados'));
    await tester.pumpAndSettle();
    expect(find.text('Nights'), findsNothing);
  });

  testWidgets('exportar entrega el CSV a la descarga', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _finalizado(db, 'v1');
    final descargas = <(String, String)>[];
    await _abrir(
      tester,
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [
          viajesRepoProvider.overrideWithValue(ViajesAjusteEspia(db)),
          descargaProvider.overrideWithValue((n, c) => descargas.add((n, c))),
        ],
      ),
    );
    await tester.tap(find.text('Exportar CSV'));
    await tester.pumpAndSettle();
    expect(descargas.single.$1, endsWith('.csv'));
    expect(descargas.single.$2.startsWith('﻿'), isTrue);
    expect(descargas.single.$2, contains('Laura'));
  });

  group('LineaEditable con un valor nuevo desde el stream', () {
    LineaCobro linea(int valor) => LineaCobro(
      estudianteId: 'e1',
      plan: Plan.porViaje,
      valor: valor,
      metodo: MetodoPago.efectivo,
      estadoPago: EstadoPago.pendiente,
    );

    Future<ValueNotifier<LineaCobro>> montar(
      WidgetTester tester,
      List<int?> guardados,
    ) async {
      final actual = ValueNotifier(linea(62400));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<LineaCobro>(
              valueListenable: actual,
              builder: (_, l, _) => LineaEditable(
                nombre: 'Laura',
                linea: l,
                alAjustar: ({valor, metodo, estadoPago}) async =>
                    guardados.add(valor),
              ),
            ),
          ),
        ),
      );
      return actual;
    }

    testWidgets('sin editar, el campo toma el valor nuevo', (tester) async {
      final guardados = <int?>[];
      final actual = await montar(tester, guardados);
      actual.value = linea(50000);
      await tester.pump();
      expect(find.widgetWithText(TextField, '50000'), findsOneWidget);
      // Guardar no reescribe el valor viejo.
      await tester.tap(find.byTooltip('Guardar valor'));
      await tester.pump();
      expect(guardados, [50000]);
    });

    testWidgets('con foco pero sin cambios, también se actualiza', (
      tester,
    ) async {
      final actual = await montar(tester, []);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      actual.value = linea(50000);
      await tester.pump();
      expect(find.widgetWithText(TextField, '50000'), findsOneWidget);
    });

    testWidgets('mientras el usuario escribe otro valor, se respeta', (
      tester,
    ) async {
      final actual = await montar(tester, []);
      await tester.enterText(find.byType(TextField), '30000');
      actual.value = linea(50000);
      await tester.pump();
      expect(find.widgetWithText(TextField, '30000'), findsOneWidget);
    });
  });
}
