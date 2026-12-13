import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:panel/app.dart';
import 'package:panel/comun/buscador_direcciones.dart';
import 'package:panel/comun/datos.dart';

const admin = Sesion(
  uid: 'a1',
  rol: Rol.admin,
  universidades: [],
  activo: true,
  nombre: 'Ana Admin',
);
const despachador = Sesion(
  uid: 'd1',
  rol: Rol.despachador,
  universidades: ['u1'],
  activo: true,
  nombre: 'Diego',
);
const conductor = Sesion(
  uid: 'c1',
  rol: Rol.conductor,
  universidades: ['u1'],
  activo: true,
  nombre: 'Carlos',
);

const uniEjemplo = Universidad(
  id: 'u1',
  nombre: 'Universidad Uno',
  ciudad: 'Bogotá',
  dominioCorreo: 'uno.edu.co',
  campus: Coordenada(lat: 4.6, lng: -74.07),
);

Future<FakeFirebaseFirestore> baseDatos() async {
  final db = FakeFirebaseFirestore();
  await db.collection('universidades').doc('u1').set(uniEjemplo.toMap());
  return db;
}

class EstudiantesEspia extends EstudiantesRepo {
  EstudiantesEspia(super.db);
  final creados = <Estudiante>[];

  @override
  Future<String> crear(Estudiante e) {
    creados.add(e);
    return super.crear(e);
  }
}

class UniversidadesEspia extends UniversidadesRepo {
  UniversidadesEspia(super.db);
  final llamadas = <({String id, Map<String, dynamic> cambios})>[];

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) {
    llamadas.add((id: id, cambios: cambios));
    return super.actualizar(id, cambios);
  }
}

Widget panel(
  Sesion sesion,
  FirebaseFirestore db, {
  List<Override> extra = const [],
  DateTime? hoy,
  Map<String, Lugar> lugares = const {},
}) => ProviderScope(
  overrides: [
    sesionProvider.overrideWith((ref) => Stream.value(sesion)),
    firestoreProvider.overrideWithValue(db),
    buscadorProvider.overrideWithValue(BuscadorFalso(lugares)),
    if (hoy != null) ahoraProvider.overrideWithValue(() => hoy),
    ...extra,
  ],
  child: const PanelApp(),
);

void pantallaGrande(WidgetTester tester) {
  tester.view.physicalSize = const Size(1500, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _AuthFalso implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class UsuariosEspia extends UsuariosRepo {
  UsuariosEspia(FirebaseFirestore db) : super(db, _AuthFalso());
  final cambios = <({String uid, List<String> unis})>[];

  @override
  Future<void> cambiarUniversidades(
    String uid,
    List<String> universidades,
  ) async {
    cambios.add((uid: uid, unis: universidades));
  }
}
