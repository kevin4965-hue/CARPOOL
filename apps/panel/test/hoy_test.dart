import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:panel/comun/datos.dart' show ahoraProvider;

import 'ayudas.dart';

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class ViajesAsignarEspia extends ViajesRepo {
  ViajesAsignarEspia(FirebaseFirestore db, {this.falla = false})
    : super(db, _AuthFalso());
  final bool falla;
  final asignaciones = <({String id, String? conductorId, String? nombre})>[];

  @override
  Future<void> asignar(String id, String? conductorId, String? nombre) async {
    asignaciones.add((id: id, conductorId: conductorId, nombre: nombre));
    if (falla) throw StateError('sin red');
  }
}

const _lugar = Lugar(texto: 'Calle 1', lat: 4.6, lng: -74.07);
const _fecha = '2026-12-09';

// 07:50 en Bogotá.
final _ahora = DateTime.utc(2026, 12, 9, 12, 50);

Viaje _modelo(
  String id,
  String hora,
  EstadoViaje estado, {
  String? conductorId,
  String? conductorNombre,
}) => Viaje(
  id: id,
  universidadId: 'u1',
  servicio: Servicio.nights,
  tipo: TipoViaje.aPedido,
  fecha: _fecha,
  programadoPara: instanteBogota(_fecha, hora),
  estudiantes: const [EstudianteEnViaje(id: 'e1', nombre: 'Laura')],
  origen: _lugar,
  destino: _lugar,
  conductorId: conductorId,
  conductorNombre: conductorNombre,
  estado: estado,
);

Future<void> _viaje(
  FakeFirebaseFirestore db,
  String id,
  String hora,
  EstadoViaje estado, {
  String? conductorId,
  String? conductorNombre,
}) => db.collection('viajes').doc(id).set({
  ..._modelo(
    id,
    hora,
    estado,
    conductorId: conductorId,
    conductorNombre: conductorNombre,
  ).toMap(),
  'programadoPara': Timestamp.fromDate(instanteBogota(_fecha, hora)),
});

Future<void> _conductor(FakeFirebaseFirestore db, String id, String nombre) =>
    db
        .collection('conductores')
        .doc(id)
        .set(
          Conductor(
            id: id,
            nombre: nombre,
            telefono: '300',
            vehiculo: const Vehiculo(
              placa: 'ABC123',
              marca: 'Kia',
              modelo: '2020',
              color: 'Gris',
              cupos: 3,
            ),
            universidades: const ['u1'],
          ).toMap(),
        );

void main() {
  group('enAlerta', () {
    final v8 = _modelo('v', '08:00', EstadoViaje.asignado, conductorId: 'c1');
    test('a 10 min: asignado sí, enCamino no, sin conductor sí', () {
      expect(enAlerta(v8, _ahora), isTrue);
      expect(
        enAlerta(
          _modelo('v', '08:00', EstadoViaje.enCamino, conductorId: 'c1'),
          _ahora,
        ),
        isFalse,
      );
      expect(
        enAlerta(_modelo('v', '08:00', EstadoViaje.pendiente), _ahora),
        isTrue,
      );
    });
    test('a más de 15 min o ya terminado no es alerta', () {
      expect(
        enAlerta(v8, DateTime.utc(2026, 12, 9, 12, 40)), // 07:40 -> 20 min
        isFalse,
      );
      expect(
        enAlerta(_modelo('v', '08:00', EstadoViaje.finalizado), _ahora),
        isFalse,
      );
      expect(
        enAlerta(_modelo('v', '08:00', EstadoViaje.cancelado), _ahora),
        isFalse,
      );
    });
    test('exactamente a 15 min sí es alerta', () {
      expect(enAlerta(v8, DateTime.utc(2026, 12, 9, 12, 45)), isTrue);
    });
  });

  testWidgets('un viaje sin conductor se asigna con el menú', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _conductor(db, 'c1', 'Ana');
    await _conductor(db, 'c2', 'Beto');
    await _viaje(db, 'v1', '18:00', EstadoViaje.pendiente);
    final repo = ViajesAsignarEspia(db);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sin-asignar')),
        matching: find.byKey(const ValueKey('tarjeta-v1')),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('tarjeta-v1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Ana'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.asignaciones, hasLength(1));
    expect(repo.asignaciones.single.id, 'v1');
    expect(repo.asignaciones.single.conductorId, 'c1');
    expect(repo.asignaciones.single.nombre, 'Ana');
  });

  testWidgets('un viaje asignado aparece en la fila de su conductor', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _conductor(db, 'c1', 'Ana');
    await _viaje(
      db,
      'v1',
      '09:00',
      EstadoViaje.asignado,
      conductorId: 'c1',
      conductorNombre: 'Ana',
    );
    await tester.pumpWidget(
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(ViajesAsignarEspia(db))],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('fila-c1')),
        matching: find.byKey(const ValueKey('tarjeta-v1')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sin-asignar')),
        matching: find.byKey(const ValueKey('tarjeta-v1')),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'a las 7:50 el viaje de las 8:00 asignado es alerta; enCamino no',
    (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      await _conductor(db, 'c1', 'Ana');
      await _conductor(db, 'c2', 'Beto');
      await _viaje(
        db,
        'v1',
        '08:00',
        EstadoViaje.asignado,
        conductorId: 'c1',
        conductorNombre: 'Ana',
      );
      await _viaje(
        db,
        'v2',
        '08:00',
        EstadoViaje.enCamino,
        conductorId: 'c2',
        conductorNombre: 'Beto',
      );
      await tester.pumpWidget(
        panel(
          admin,
          db,
          hoy: _ahora,
          extra: [viajesRepoProvider.overrideWithValue(ViajesAsignarEspia(db))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('alerta-v1')), findsOneWidget);
      expect(find.byKey(const ValueKey('alerta-v2')), findsNothing);
    },
  );

  testWidgets('si falla la asignación se avisa con un SnackBar', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _conductor(db, 'c1', 'Ana');
    await _viaje(db, 'v1', '18:00', EstadoViaje.pendiente);
    final repo = ViajesAsignarEspia(db, falla: true);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tarjeta-v1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Ana'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo asignar el viaje'), findsOneWidget);
  });

  testWidgets('el selector de fecha cambia de día y la tecla N abre /nuevo', (
    tester,
  ) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    await _viaje(db, 'v1', '18:00', EstadoViaje.pendiente);
    await tester.pumpWidget(
      panel(
        admin,
        db,
        hoy: _ahora,
        extra: [viajesRepoProvider.overrideWithValue(ViajesAsignarEspia(db))],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tarjeta-v1')), findsOneWidget);
    await tester.tap(find.byTooltip('Día siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('2026-12-10'), findsOneWidget);
    expect(find.byKey(const ValueKey('tarjeta-v1')), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.text('Guardar'), findsOneWidget);
  });

  testWidgets(
    'viendo hoy, un Nights de ayer aún en curso sale en la fila de su conductor',
    (tester) async {
      pantallaGrande(tester);
      final db = await baseDatos();
      await _conductor(db, 'c1', 'Ana');
      Future<void> deAyer(String id, EstadoViaje estado) =>
          db.collection('viajes').doc(id).set({
            ..._modelo(
              id,
              '22:00',
              estado,
              conductorId: 'c1',
              conductorNombre: 'Ana',
            ).toMap(),
            'fecha': '2026-12-08',
            'programadoPara': Timestamp.fromDate(
              instanteBogota('2026-12-08', '22:00'),
            ),
          });
      await deAyer('noche', EstadoViaje.enCurso);
      await deAyer('terminado', EstadoViaje.finalizado);
      await tester.pumpWidget(
        panel(
          admin,
          db,
          hoy: _ahora,
          extra: [viajesRepoProvider.overrideWithValue(ViajesAsignarEspia(db))],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('fila-c1')),
          matching: find.byKey(const ValueKey('tarjeta-noche')),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tarjeta-terminado')), findsNothing);

      // Viendo otro día no se mezclan.
      await tester.tap(find.byTooltip('Día siguiente'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tarjeta-noche')), findsNothing);
    },
  );

  testWidgets('a medianoche «Hoy» pasa solo al día nuevo', (tester) async {
    pantallaGrande(tester);
    final db = await baseDatos();
    var reloj = DateTime.utc(2026, 12, 10, 4, 59, 50); // 23:59:50 del 9
    await tester.pumpWidget(
      panel(
        admin,
        db,
        extra: [
          ahoraProvider.overrideWithValue(() => reloj),
          viajesRepoProvider.overrideWithValue(ViajesAsignarEspia(db)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026-12-09'), findsOneWidget);

    reloj = reloj.add(const Duration(minutes: 1));
    await tester.pump(intervaloPulso);
    await tester.pumpAndSettle();
    expect(find.text('2026-12-10'), findsOneWidget);
  });
}
