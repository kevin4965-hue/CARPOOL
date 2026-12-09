import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/features/horarios/horario_form.dart';

import 'ayudas.dart';

class HorariosEspia extends HorariosRepo {
  HorariosEspia(super.db);
  final actualizados = <Map<String, dynamic>>[];
  final creados = <Horario>[];

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) {
    actualizados.add(cambios);
    return super.actualizar(id, cambios);
  }

  @override
  Future<String> crear(Horario h) {
    creados.add(h);
    return super.crear(h);
  }
}

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class ViajesEspia extends ViajesRepo {
  ViajesEspia(FirebaseFirestore db) : super(db, _AuthFalso());
  final cancelaciones = <({String fecha, List<String>? unis})>[];

  @override
  Future<void> cancelarDelDia(String fecha, List<String>? unis) {
    cancelaciones.add((fecha: fecha, unis: unis));
    return super.cancelarDelDia(fecha, unis);
  }
}

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);

Future<void> _horario(
  FakeFirebaseFirestore db, {
  String id = 'h1',
  List<int> dias = const [1, 2, 3, 4, 5],
  String desde = '2026-12-01',
  String hasta = '2026-12-31',
  bool pausado = false,
}) => db
    .collection('horarios')
    .doc(id)
    .set(
      Horario(
        id: id,
        universidadId: 'u1',
        estudianteIds: const ['e1'],
        dias: dias,
        horaRecogida: '06:30',
        origen: _lugar,
        destino: _lugar,
        desde: desde,
        hasta: hasta,
        tarifaTrayecto: 6000,
        pausado: pausado,
      ).toMap(),
    );

Future<void> _viaje(
  FakeFirebaseFirestore db,
  String id,
  String fecha,
  EstadoViaje estado,
) => db.collection('viajes').doc(id).set({
  ...Viaje(
    id: id,
    universidadId: 'u1',
    servicio: Servicio.estudiantes,
    tipo: TipoViaje.fijo,
    fecha: fecha,
    programadoPara: instanteBogota(fecha, '06:30'),
    origen: _lugar,
    destino: _lugar,
    estado: estado,
  ).toMap(),
  'programadoPara': Timestamp.fromDate(instanteBogota(fecha, '06:30')),
});

Future<void> _irAHorarios(WidgetTester tester) async {
  await tester.tap(find.text('Horarios'));
  await tester.pumpAndSettle();
}

void main() {
  test('validarVigencia exige días y fechas en orden', () {
    expect(validarVigencia([], '2026-01-01', '2026-02-01'), errorSinDias);
    expect(validarVigencia([1], '2026-02-01', '2026-01-01'), errorVigencia);
    expect(validarVigencia([1], '2026-01-01', '2026-01-01'), isNull);
  });

  testWidgets('el formulario no guarda sin días', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _horario(db, dias: const []);
    final repo = HorariosEspia(db);
    await tester.pumpWidget(
      panel(admin, db, extra: [horariosRepoProvider.overrideWithValue(repo)]),
    );
    await tester.pumpAndSettle();
    await _irAHorarios(tester);
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text(errorSinDias), findsOneWidget);
    expect(repo.actualizados, isEmpty);
  });

  testWidgets('el formulario no guarda si hasta < desde', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await db
        .collection('estudiantes')
        .doc('e1')
        .set(
          Estudiante(
            id: 'e1',
            universidadId: 'u1',
            nombre: 'Laura',
            telefono: '300',
          ).toMap(),
        );
    await _horario(db, desde: '2026-12-20', hasta: '2026-12-10');
    final repo = HorariosEspia(db);
    await tester.pumpWidget(
      panel(admin, db, extra: [horariosRepoProvider.overrideWithValue(repo)]),
    );
    await tester.pumpAndSettle();
    await _irAHorarios(tester);
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text(errorVigencia), findsOneWidget);
    expect(repo.actualizados, isEmpty);

    // Corregida la vigencia, sí guarda.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Vigente hasta'),
      '2026-12-31',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(repo.actualizados, hasLength(1));
    expect(repo.actualizados.single['hasta'], '2026-12-31');
  });

  testWidgets('pausar y reanudar un horario', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _horario(db);
    await tester.pumpWidget(panel(admin, db));
    await tester.pumpAndSettle();
    await _irAHorarios(tester);
    await tester.tap(find.byTooltip('Pausar'));
    await tester.pumpAndSettle();
    expect((await db.collection('horarios').doc('h1').get())['pausado'], true);
    await tester.tap(find.byTooltip('Reanudar'));
    await tester.pumpAndSettle();
    expect((await db.collection('horarios').doc('h1').get())['pausado'], false);
  });

  testWidgets('el calendario semanal muestra el horario en sus días', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _horario(db, dias: const [1, 3]);
    await tester.pumpWidget(panel(admin, db));
    await tester.pumpAndSettle();
    await _irAHorarios(tester);
    await tester.tap(find.text('Calendario'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cal-1-h1')), findsOneWidget);
    expect(find.byKey(const ValueKey('cal-3-h1')), findsOneWidget);
    expect(find.byKey(const ValueKey('cal-2-h1')), findsNothing);
  });

  testWidgets('festivo a 3 días: banner con viajes y cancelación confirmada', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _viaje(db, 'v1', '2026-12-08', EstadoViaje.asignado);
    await _viaje(db, 'v2', '2026-12-08', EstadoViaje.pendiente);
    await _viaje(db, 'v3', '2026-12-08', EstadoViaje.cancelado);
    final repo = ViajesEspia(db);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        hoy: DateTime.utc(2026, 12, 5, 15),
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    await _irAHorarios(tester);

    expect(find.textContaining('2026-12-08: '), findsOneWidget);
    expect(find.textContaining('. 2 viajes programados'), findsOneWidget);
    await tester.tap(find.text('Cancelar viajes de ese día'));
    await tester.pumpAndSettle();
    expect(repo.cancelaciones, isEmpty); // falta confirmar
    await tester.tap(find.text('Confirmar cancelación'));
    await tester.pumpAndSettle();
    expect(repo.cancelaciones, hasLength(1));
    expect(repo.cancelaciones.single.fecha, '2026-12-08');
    expect(repo.cancelaciones.single.unis, isNull);
  });

  testWidgets('sin festivos próximos no aparece el banner', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await tester.pumpWidget(
      panel(admin, db, hoy: DateTime.utc(2026, 12, 10, 15)),
    );
    await tester.pumpAndSettle();
    await _irAHorarios(tester);
    expect(find.text('Cancelar viajes de ese día'), findsNothing);
  });

  test('validarTarifa exige pesos enteros no negativos', () {
    expect(validarTarifa(''), errorTarifa);
    expect(validarTarifa('abc'), errorTarifa);
    expect(validarTarifa('-1'), errorTarifaNegativa);
    expect(validarTarifa('0'), isNull);
    expect(validarTarifa(' 8000 '), isNull);
  });

  testWidgets(
    'un horario nuevo propone la tarifa por defecto de la universidad',
    (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      await db.collection('universidades').doc('u1').update({
        'tarifas.estudiantes.trayectoPorDefecto': 7500,
      });
      await tester.pumpWidget(panel(admin, db));
      await tester.pumpAndSettle();
      await _irAHorarios(tester);
      await tester.tap(find.text('Nuevo horario'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'Tarifa por trayecto (COP)'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextFormField, '7500'), findsOneWidget);

      // Un valor negativo se rechaza.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tarifa por trayecto (COP)'),
        '-100',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();
      expect(find.text(errorTarifaNegativa), findsOneWidget);
    },
  );
}
