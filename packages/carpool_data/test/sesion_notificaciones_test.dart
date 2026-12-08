import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

class MensajeriaFalsa implements Mensajeria {
  MensajeriaFalsa(this.eventos);
  final List<String> eventos;
  final renovacion = StreamController<String>.broadcast();
  String? tokenActual = 'tok1';

  @override
  Future<void> pedirPermiso() async => eventos.add('permiso');
  @override
  Future<String?> token() async => tokenActual;
  @override
  Stream<String> get alRenovarToken => renovacion.stream;
  @override
  Future<void> borrarToken() async => eventos.add('borrarToken');
}

void main() {
  group('Notificaciones', () {
    late FakeFirebaseFirestore db;
    late MockFirebaseAuth auth;

    setUp(() async {
      db = FakeFirebaseFirestore();
      auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'c1'));
      await db.collection('usuarios').doc('c1').set({'tokens': <String>[]});
    });

    Future<List<dynamic>> tokens() async =>
        (await db.collection('usuarios').doc('c1').get()).data()!['tokens']
            as List;

    test('iniciar registra el token y sus renovaciones', () async {
      final eventos = <String>[];
      final m = MensajeriaFalsa(eventos);
      final n = Notificaciones(m);
      await n.iniciar(UsuariosRepo(db, auth));
      expect(await tokens(), ['tok1']);
      m.renovacion.add('tok2');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(await tokens(), containsAll(['tok1', 'tok2']));
    });

    test('alCerrarSesion quita el token antes de cerrar sesión', () async {
      final eventos = <String>[];
      final m = MensajeriaFalsa(eventos);
      final n = Notificaciones(m);
      await n.iniciar(UsuariosRepo(db, auth));

      final repo = _Espia(db, auth, eventos);
      await n.alCerrarSesion(repo);
      // el token se quitó mientras la sesión seguía abierta
      expect(eventos, contains('quitar:tok1:sesion=true'));
      expect(await tokens(), isEmpty);
      expect(auth.currentUser, isNotNull);
      await auth.signOut();
      expect(auth.currentUser, isNull);
    });

    test('alCerrarSesion no se bloquea si quitarToken nunca se confirma',
        () async {
      final eventos = <String>[];
      final m = MensajeriaFalsa(eventos);
      final n = Notificaciones(m, esperaAck: const Duration(milliseconds: 50));
      await n.iniciar(UsuariosRepo(db, auth));
      eventos.clear();

      final repo = _SinRed(db, auth, eventos);
      await n.alCerrarSesion(repo).timeout(const Duration(seconds: 2));
      // La escritura se emitió y el token local se borró igualmente.
      expect(eventos, ['quitar:tok1', 'borrarToken']);
      expect(auth.currentUser, isNotNull);
    });
  });

  group('sesionDesde', () {
    test('lee claims y usuarios/{uid}', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('usuarios').doc('d1').set(
          {'rol': 'despachador', 'nombre': 'Dora', 'activo': true});
      final auth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
              uid: 'd1', customClaim: {'rol': 'despachador', 'unis': ['u1']}));
      final s = await sesionDesde(auth, db).first;
      expect(s!.uid, 'd1');
      expect(s.rol, Rol.despachador);
      expect(s.universidades, ['u1']);
      expect(s.activo, true);
      expect(s.filtroUniversidades, ['u1']);
    });

    test('admin: filtroUniversidades es null', () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('usuarios')
          .doc('a1')
          .set({'rol': 'admin', 'activo': true});
      final auth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
              uid: 'a1', customClaim: {'rol': 'admin', 'unis': <String>[]}));
      final s = await sesionDesde(auth, db).first;
      expect(s!.rol, Rol.admin);
      expect(s.filtroUniversidades, isNull);
    });

    test('usuario desactivado o sin documento: activo=false', () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('usuarios')
          .doc('c1')
          .set({'rol': 'conductor', 'activo': false});
      final auth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
              uid: 'c1', customClaim: {'rol': 'conductor', 'unis': ['u1']}));
      expect((await sesionDesde(auth, db).first)!.activo, false);

      final auth2 = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
              uid: 'zz', customClaim: {'rol': 'conductor', 'unis': ['u1']}));
      expect((await sesionDesde(auth2, db).first)!.activo, false);
    });

    test('permission-denied al leer usuarios: activo=false', () async {
      final auth = MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(
              uid: 'c1', customClaim: {'rol': 'conductor', 'unis': ['u1']}));
      final s = await sesionDesde(auth, _FirestoreDenegado()).first;
      expect(s!.activo, false);
      expect(s.rol, Rol.conductor);
    });

    test('sin usuario: null', () async {
      final auth = MockFirebaseAuth();
      expect(await sesionDesde(auth, FakeFirebaseFirestore()).first, isNull);
    });
  });
}

class _Espia extends UsuariosRepo {
  // ignore: use_super_parameters
  _Espia(FirebaseFirestore db, MockFirebaseAuth auth, this.eventos)
      : _a = auth,
        super(db, auth);
  final List<String> eventos;
  final MockFirebaseAuth _a;

  @override
  Future<void> quitarToken(String token) {
    eventos.add('quitar:$token:sesion=${_a.currentUser != null}');
    return super.quitarToken(token);
  }
}

class _FirestoreDenegado extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
}

class _SinRed extends UsuariosRepo {
  _SinRed(super.db, super.auth, this.eventos);
  final List<String> eventos;

  @override
  Future<void> quitarToken(String token) {
    eventos.add('quitar:$token');
    return Completer<void>().future;
  }
}
