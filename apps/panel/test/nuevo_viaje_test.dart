import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/features/nuevo_viaje/nuevo_viaje_page.dart';

import 'ayudas.dart';

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class ViajesCrearEspia extends ViajesRepo {
  ViajesCrearEspia(FirebaseFirestore db) : super(db, _AuthFalso());
  final creados = <Viaje>[];

  @override
  Future<String> crearAPedido(Viaje v) async {
    creados.add(v);
    return 'nuevo';
  }
}

const _casa = Lugar(
  texto: 'Cra 7 # 45-10',
  lat: 4.62,
  lng: -74.06,
  etiqueta: 'Casa',
);
const _trabajo = Lugar(
  texto: 'Calle 100 # 15-20',
  lat: 4.68,
  lng: -74.04,
  etiqueta: 'Trabajo',
);
const _aeropuerto = Lugar(texto: 'Aeropuerto El Dorado', lat: 4.7, lng: -74.14);

// 07:10 en Bogotá, miércoles 2026-12-09.
final _ahora = DateTime.utc(2026, 12, 9, 12, 10);

Future<FakeFirebaseFirestore> _datos() async {
  final db = await baseDatos();
  await db
      .collection('estudiantes')
      .doc('e1')
      .set(
        const Estudiante(
          id: 'e1',
          universidadId: 'u1',
          nombre: 'Laura Gómez',
          telefono: '3001112233',
          // «Trabajo» primero para comprobar que se elige «Casa».
          direcciones: [_trabajo, _casa],
        ).toMap(),
      );
  return db;
}

Future<void> _abrir(
  WidgetTester tester,
  FakeFirebaseFirestore db,
  ViajesCrearEspia repo,
) async {
  pantallaGrande(tester);
  await tester.pumpWidget(
    panel(
      admin,
      db,
      hoy: _ahora,
      lugares: const {'dest': _aeropuerto},
      extra: [viajesRepoProvider.overrideWithValue(repo)],
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'Nuevo viaje'));
  await tester.pumpAndSettle();
}

Future<void> _elegirEstudiante(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextField, 'Buscar estudiante (nombre o teléfono)'),
    'laura',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Laura Gómez'));
  await tester.pumpAndSettle();
}

Future<void> _elegirDestino(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextField, 'Destino'), 'Aero');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Aeropuerto El Dorado'));
  await tester.pumpAndSettle();
}

void main() {
  test('direccionCasa prefiere «Casa» y si no la primera', () {
    const e = Estudiante(
      id: 'e',
      universidadId: 'u1',
      nombre: 'X',
      telefono: '1',
      direcciones: [_trabajo, _casa],
    );
    expect(direccionCasa(e), _casa);
    expect(
      direccionCasa(
        const Estudiante(
          id: 'e',
          universidadId: 'u1',
          nombre: 'X',
          telefono: '1',
          direcciones: [_trabajo],
        ),
      ),
      _trabajo,
    );
    expect(
      direccionCasa(
        const Estudiante(
          id: 'e',
          universidadId: 'u1',
          nombre: 'X',
          telefono: '1',
        ),
      ),
      isNull,
    );
  });

  testWidgets('rellena la casa del estudiante y la hora por defecto', (
    tester,
  ) async {
    final db = await _datos();
    await _abrir(tester, db, ViajesCrearEspia(db));
    // Con 07:10 el margen de 30 min llega a 07:40 -> 08:00.
    expect(find.widgetWithText(TextField, '08:00'), findsOneWidget);
    expect(find.widgetWithText(TextField, '2026-12-09'), findsOneWidget);
    await _elegirEstudiante(tester);
    expect(find.widgetWithText(TextField, 'Cra 7 # 45-10'), findsOneWidget);
    // Nights por defecto, con la tarifa de la universidad.
    expect(find.widgetWithText(TextField, '60000'), findsOneWidget);
    expect(find.widgetWithText(TextField, '1000'), findsOneWidget);
  });

  testWidgets('no guarda sin estudiante ni recogida', (tester) async {
    final db = await _datos();
    final repo = ViajesCrearEspia(db);
    await _abrir(tester, db, repo);
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text(errorSinEstudiante), findsOneWidget);
    expect(repo.creados, isEmpty);

    // Con estudiante sin direcciones tampoco hay recogida.
    await db
        .collection('estudiantes')
        .doc('e2')
        .set(
          const Estudiante(
            id: 'e2',
            universidadId: 'u1',
            nombre: 'Sin Casa',
            telefono: '3009998877',
          ).toMap(),
        );
    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar estudiante (nombre o teléfono)'),
      '3009998877',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sin Casa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text(errorSinRecogida), findsOneWidget);
    expect(repo.creados, isEmpty);
  });

  testWidgets(
    'Airports propone la tarifa según la fecha y respeta la edición',
    (tester) async {
      final db = await _datos();
      await _abrir(tester, db, ViajesCrearEspia(db));
      await _elegirEstudiante(tester);
      await tester.tap(find.text('Airports'));
      await tester.pumpAndSettle();

      final fecha = find.widgetWithText(TextField, 'Fecha');
      await tester.enterText(fecha, '2026-12-12'); // sábado
      await tester.pumpAndSettle();
      expect(find.text('\$ 80.000'), findsOneWidget);

      await tester.enterText(fecha, '2026-12-14'); // lunes
      await tester.pumpAndSettle();
      expect(find.text('\$ 70.000'), findsOneWidget);

      // El despachador escribe otro valor: cambiar la fecha ya no lo pisa.
      await tester.enterText(
        find.widgetWithText(TextField, 'Tarifa fija'),
        '75000',
      );
      await tester.pumpAndSettle();
      expect(find.text('\$ 75.000'), findsOneWidget);
      await tester.enterText(fecha, '2026-12-12');
      await tester.pumpAndSettle();
      expect(find.text('\$ 75.000'), findsOneWidget);
      expect(find.text('\$ 80.000'), findsNothing);
    },
  );

  testWidgets('Enter guarda el viaje y vuelve a «Hoy»', (tester) async {
    final db = await _datos();
    final repo = ViajesCrearEspia(db);
    await _abrir(tester, db, repo);
    await _elegirEstudiante(tester);
    await _elegirDestino(tester);
    // Dos horas pactadas (1 -> 2).
    await tester.tap(find.byTooltip('Más media hora'));
    await tester.tap(find.byTooltip('Más media hora'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextField, 'Hora'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(repo.creados, hasLength(1));
    final v = repo.creados.single;
    expect(v.servicio, Servicio.nights);
    expect(v.tipo, TipoViaje.aPedido);
    expect(v.universidadId, 'u1');
    expect(v.fecha, '2026-12-09');
    expect(v.programadoPara, instanteBogota('2026-12-09', '08:00'));
    expect(v.origen, _casa);
    expect(v.destino, _aeropuerto);
    expect(v.estudiantes.single.id, 'e1');
    expect(v.estado, EstadoViaje.pendiente);
    expect(v.conductorId, isNull);
    expect(v.tarifa!.minutosPactados, 120);
    expect(v.tarifa!.valorHora, 60000);
    expect(v.tarifa!.valorMinutoExtra, 1000);
    // De vuelta en «Hoy».
    expect(find.text('Guardar'), findsNothing);
    expect(find.text('Sin asignar (0)'), findsOneWidget);
  });

  testWidgets('Enter en la búsqueda de direcciones no guarda el viaje', (
    tester,
  ) async {
    final db = await _datos();
    final repo = ViajesCrearEspia(db);
    await _abrir(tester, db, repo);
    await _elegirEstudiante(tester);
    await _elegirDestino(tester); // el viaje ya estaría completo
    // Foco en la búsqueda de destino con sugerencias abiertas.
    await tester.enterText(find.widgetWithText(TextField, 'Destino'), 'Aero');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Aeropuerto El Dorado'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(repo.creados, isEmpty);
    // Tampoco desde un botón enfocado ni desde la búsqueda de estudiante.
    await tester.tap(
      find.widgetWithText(TextField, 'Buscar estudiante (nombre o teléfono)'),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(repo.creados, isEmpty);
  });

  Future<FakeFirebaseFirestore> datosDosUniversidades() async {
    final db = await _datos();
    await db
        .collection('universidades')
        .doc('u2')
        .set(
          const Universidad(
            id: 'u2',
            nombre: 'Universidad Dos',
            ciudad: 'Bogotá',
            dominioCorreo: 'dos.edu.co',
            campus: Coordenada(lat: 4.7, lng: -74.1),
            tarifas: Tarifas(
              nights: TarifaNights(valorHora: 50000, valorMinutoExtra: 700),
              airports: TarifaAirports(
                semana: 60000,
                finDeSemanaYFestivo: 65000,
              ),
              estudiantes: TarifaEstudiantes(trayectoPorDefecto: 0),
            ),
          ).toMap(),
        );
    await db
        .collection('estudiantes')
        .doc('e3')
        .set(
          const Estudiante(
            id: 'e3',
            universidadId: 'u2',
            nombre: 'Pedro Ruiz',
            telefono: '3205556677',
            direcciones: [
              Lugar(
                texto: 'Av 68 # 1-1',
                lat: 4.65,
                lng: -74.1,
                etiqueta: 'Casa',
              ),
            ],
          ).toMap(),
        );
    return db;
  }

  Future<void> quitarLaura(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(InputChip, 'Laura Gómez'),
        matching: find.byTooltip('Delete'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'quitar al primer estudiante rehace recogida, tarifas y universidad',
    (tester) async {
      final db = await datosDosUniversidades();
      final repo = ViajesCrearEspia(db);
      await _abrir(tester, db, repo);
      await _elegirEstudiante(tester); // Laura, u1
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar estudiante (nombre o teléfono)'),
        'pedro',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pedro Ruiz'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Cra 7 # 45-10'), findsOneWidget);
      expect(find.widgetWithText(TextField, '60000'), findsOneWidget);

      await quitarLaura(tester);
      expect(find.widgetWithText(TextField, 'Av 68 # 1-1'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Cra 7 # 45-10'), findsNothing);
      expect(find.widgetWithText(TextField, '50000'), findsOneWidget);
      expect(find.widgetWithText(TextField, '700'), findsOneWidget);

      await _elegirDestino(tester);
      await tester.tap(find.widgetWithText(TextField, 'Hora'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.creados, hasLength(1));
      expect(repo.creados.single.universidadId, 'u2');
      expect(repo.creados.single.origen.texto, 'Av 68 # 1-1');
      expect(repo.creados.single.tarifa!.valorHora, 50000);
    },
  );

  testWidgets(
    'quitar al primer estudiante conserva la recogida cambiada a mano',
    (tester) async {
      final db = await datosDosUniversidades();
      await _abrir(tester, db, ViajesCrearEspia(db));
      await _elegirEstudiante(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Recogida'),
        'Aero',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aeropuerto El Dorado'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar estudiante (nombre o teléfono)'),
        'pedro',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pedro Ruiz'));
      await tester.pumpAndSettle();
      await quitarLaura(tester);
      expect(
        find.widgetWithText(TextField, 'Aeropuerto El Dorado'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, '50000'), findsOneWidget);
    },
  );
}
