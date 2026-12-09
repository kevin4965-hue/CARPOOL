import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/features/catalogos/estudiantes_page.dart';
import 'package:panel/rutas.dart';

import 'ayudas.dart';

void main() {
  testWidgets('guardar un estudiante sin autorización no llama al repo', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    final repo = EstudiantesEspia(db);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        extra: [estudiantesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Estudiantes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo estudiante'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Laura Pérez',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Teléfono'),
      '3001234567',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(find.text(errorAutorizacion), findsOneWidget);
    expect(find.text('Falta la autorización de datos'), findsOneWidget);
    expect(repo.creados, isEmpty);

    // Con la casilla marcada sí se guarda, con la fecha de autorización.
    await tester.tap(find.text(textoAutorizacion));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(repo.creados, hasLength(1));
    expect(repo.creados.single.autorizoDatosEn, isNotNull);
    expect(repo.creados.single.universidadId, 'u1');
    expect((await db.collection('estudiantes').get()).docs, hasLength(1));
  });

  testWidgets('la lista marca «Plan vencido» según la fecha de Bogotá', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    Estudiante e(String id, String nombre, Plan plan, String? hasta) =>
        Estudiante(
          id: id,
          universidadId: 'u1',
          nombre: nombre,
          telefono: '300',
          plan: plan,
          planHasta: hasta,
          metodoPagoHabitual: MetodoPago.efectivo,
          autorizoDatosEn: DateTime.utc(2026, 8, 1),
        );
    for (final x in [
      e('e1', 'Vencida', Plan.semestral, '2026-11-30'),
      e('e2', 'Vigente', Plan.mensualidad, '2026-12-31'),
      e('e3', 'Por viaje', Plan.porViaje, null),
    ]) {
      await db.collection('estudiantes').doc(x.id).set({
        ...x.toMap(),
        'autorizoDatosEn': x.autorizoDatosEn,
      });
    }
    await tester.pumpWidget(
      panel(admin, db, hoy: DateTime.utc(2026, 12, 8, 15)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Estudiantes'));
    await tester.pumpAndSettle();

    expect(find.text('Plan vencido'), findsOneWidget);
    expect(find.text('Efectivo'), findsNWidgets(3));
    // Buscar por nombre o teléfono.
    await tester.enterText(find.byType(TextField).first, 'vigente');
    await tester.pumpAndSettle();
    expect(find.text('Vigente'), findsOneWidget);
    expect(find.text('Vencida'), findsNothing);
  });

  testWidgets('un despachador no ve Universidades ni Tarifas', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await tester.pumpWidget(panel(despachador, db));
    await tester.pumpAndSettle();

    expect(find.text('Estudiantes'), findsOneWidget);
    expect(find.text('Universidades'), findsNothing);
    expect(find.text('Tarifas'), findsNothing);
    expect(find.text('Conductores'), findsNothing);
    expect(find.text('Despachadores'), findsNothing);
  });

  test('las rutas de admin redirigen al despachador y al conductor', () {
    const ok = AsyncData<Sesion?>(despachador);
    expect(redirigirSegunSesion(ok, '/tarifas'), '/hoy');
    expect(redirigirSegunSesion(ok, '/estudiantes'), isNull);
    expect(
      redirigirSegunSesion(const AsyncData<Sesion?>(admin), '/tarifas'),
      isNull,
    );
    expect(
      redirigirSegunSesion(const AsyncData<Sesion?>(conductor), '/hoy'),
      '/conductor',
    );
    expect(
      redirigirSegunSesion(const AsyncData<Sesion?>(null), '/hoy'),
      '/login',
    );
    expect(redirigirSegunSesion(const AsyncLoading<Sesion?>(), '/hoy'), isNull);
  });

  testWidgets('el admin cambia la hora de Nights y no toca viajes existentes', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await db.collection('viajes').doc('v1').set({
      'universidadId': 'u1',
      'servicio': 'nights',
      'tarifa': {
        'valorHora': 60000,
        'valorMinutoExtra': 1000,
        'minutosPactados': 120,
      },
    });
    final repo = UniversidadesEspia(db);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        extra: [universidadesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tarifas'));
    await tester.pumpAndSettle();
    expect(find.text(r'$ 60.000'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('tarifa-nights.valorHora')),
      '65000',
    );
    await tester.pump();
    expect(find.text(r'$ 65.000'), findsOneWidget);
    await tester.tap(find.text('Guardar tarifas'));
    await tester.pumpAndSettle();

    expect(repo.llamadas, hasLength(1));
    expect(repo.llamadas.single.id, 'u1');
    expect(repo.llamadas.single.cambios, {'tarifas.nights.valorHora': 65000});
    expect(
      find.text(
        'Los nuevos valores aplican a los viajes que se creen desde ahora',
      ),
      findsOneWidget,
    );

    final uni = (await db.doc('universidades/u1').get()).data()!;
    expect(uni['tarifas']['nights']['valorHora'], 65000);
    expect(uni['tarifas']['nights']['valorMinutoExtra'], 1000);
    final viaje = (await db.doc('viajes/v1').get()).data()!;
    expect(viaje['tarifa']['valorHora'], 60000);
  });

  testWidgets('un conductor ve el aviso de la app móvil', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await tester.pumpWidget(panel(conductor, db));
    await tester.pumpAndSettle();

    expect(
      find.text('Esta cuenta es de conductor: usa la app móvil'),
      findsOneWidget,
    );
    expect(find.text('Estudiantes'), findsNothing);
  });

  testWidgets('crear una universidad usa las tarifas iniciales', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await tester.pumpWidget(panel(admin, db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Universidades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva universidad'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Dos');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ciudad'),
      'Cali',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Latitud'),
      '3.45',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Longitud'),
      '-76.5',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    final docs = (await db.collection('universidades').get()).docs;
    final nueva = docs.firstWhere((d) => d.data()['nombre'] == 'Dos').data();
    expect(nueva['tarifas'], Tarifas.iniciales.toMap());
  });

  for (final pagina in ['Despachadores', 'Conductores']) {
    testWidgets('el admin edita las universidades en $pagina', (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      await db
          .collection('universidades')
          .doc('u2')
          .set(
            const Universidad(
              id: 'u2',
              nombre: 'Universidad Dos',
              ciudad: 'Cali',
              dominioCorreo: '',
              campus: Coordenada(lat: 3.4, lng: -76.5),
            ).toMap(),
          );
      if (pagina == 'Despachadores') {
        await db.collection('usuarios').doc('x1').set({
          'rol': 'despachador',
          'nombre': 'Dora',
          'universidades': ['u1'],
          'activo': true,
        });
      } else {
        await db
            .collection('conductores')
            .doc('x1')
            .set(
              Conductor(
                id: 'x1',
                nombre: 'Dora',
                telefono: '3',
                vehiculo: const Vehiculo(
                  placa: 'ABC123',
                  marca: 'K',
                  modelo: 'P',
                  color: 'R',
                  cupos: 4,
                ),
                universidades: const ['u1'],
              ).toMap(),
            );
      }
      final repo = UsuariosEspia(db);
      await tester.pumpWidget(
        panel(admin, db, extra: [usuariosRepoProvider.overrideWithValue(repo)]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(pagina));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Editar universidades'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Universidad Dos'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await tester.pumpAndSettle();

      expect(repo.cambios, hasLength(1));
      expect(repo.cambios.single.uid, 'x1');
      expect(repo.cambios.single.unis, ['u1', 'u2']);
    });
  }
}
