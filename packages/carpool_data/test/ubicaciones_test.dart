// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('publicar escribe claves exactas y recorrido con TTL de 89 días',
      () async {
    final db = FakeFirebaseFirestore();
    await db.collection('conductores').doc('c1').set({
      'nombre': 'Ana',
      'universidades': ['u1'],
    });
    final ahora = DateTime.utc(2026, 12, 10, 12);
    final repo = UbicacionesRepo(db, ahora: () => ahora);
    final tel = DateTime.utc(2026, 12, 10, 11, 59);
    final u = Ubicacion(
        conductorId: 'c1', lat: 4.6, lng: -74.0, velocidad: 8, at: tel);
    await repo.publicar(u, viajeId: 'v1');
    await repo.publicar(u);

    final d = (await db.collection('ubicaciones').doc('c1').get()).data()!;
    expect(d.keys.toSet(), {'lat', 'lng', 'velocidad', 'at', 'universidades'});
    expect(d['universidades'], ['u1']);
    expect(d['at'], isA<Timestamp>());

    final r = await db.collection('viajes/v1/recorrido').get();
    expect(r.docs, hasLength(1));
    final p = r.docs.single.data();
    expect(p.keys.toSet(), {'lat', 'lng', 'at', 'expiraEn'});
    expect((p['at'] as Timestamp).toDate().toUtc(), tel);
    expect((p['expiraEn'] as Timestamp).toDate().toUtc(),
        ahora.add(const Duration(days: 89)));

    expect((await repo.enVivo(['u1']).first).single.conductorId, 'c1');
    expect(await repo.enVivo(['u2']).first, isEmpty);
    expect(await repo.enVivo(null).first, hasLength(1));
    await repo.borrar('c1');
    expect(await repo.enVivo(null).first, isEmpty);
  });

  test(
      'sin confirmación de ubicaciones, cada publicación emite igual su punto '
      'de recorrido', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('conductores').doc('c1').set({
      'universidades': ['u1'],
    });
    final ahora = DateTime.utc(2026, 12, 10, 12);
    final repo = _UbicacionSinAck(db, ahora: () => ahora);
    final pendientes = <Future<void>>[];
    for (var i = 0; i < 3; i++) {
      pendientes.add(repo.publicar(
          Ubicacion(
              conductorId: 'c1',
              lat: 4.6 + i,
              lng: -74.0,
              velocidad: 8,
              at: ahora.add(Duration(seconds: 15 * i))),
          viajeId: 'v1'));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(repo.escrituras, 3);
    final r = await db.collection('viajes/v1/recorrido').get();
    expect(r.docs, hasLength(3));
    for (final d in r.docs) {
      expect(d.data().keys.toSet(), {'lat', 'lng', 'at', 'expiraEn'});
    }
    // Ninguna publicación terminó: siguen esperando la confirmación.
    var terminadas = 0;
    for (final f in pendientes) {
      unawaited(f.then((_) => terminadas++));
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(terminadas, 0);
  });

  test('permission-denied: relee las universidades del conductor y reintenta',
      () async {
    final db = _DenegaUnaVez();
    await db.collection('conductores').doc('c1').set({
      'universidades': ['u1'],
    });
    final repo = UbicacionesRepo(db);
    final u = Ubicacion(
        conductorId: 'c1', lat: 1, lng: 2, velocidad: 0, at: DateTime.now());
    await repo.publicar(u); // llena la caché con ['u1']; primer set denegado
    expect(db.intentos, 2);
    // el admin cambia las universidades; la siguiente escritura se deniega y se corrige
    await db.collection('conductores').doc('c1').update({
      'universidades': ['u2'],
    });
    db.denegarProxima = true;
    await repo.publicar(u);
    final d = (await db.collection('ubicaciones').doc('c1').get()).data()!;
    expect(d['universidades'], ['u2']);
  });
}

/// `ubicaciones/{uid}` nunca se confirma (sin red).
class _UbicacionSinAck extends UbicacionesRepo {
  _UbicacionSinAck(super.db, {super.ahora});
  int escrituras = 0;

  @override
  Future<void> escribirUbicacion(Ubicacion u, List<String> unis) {
    escrituras++;
    return Completer<void>().future;
  }
}

/// Niega con permission-denied el primer `set` de `ubicaciones/*` y los que se
/// pidan con [denegarProxima].
class _DenegaUnaVez extends FakeFirebaseFirestore {
  int intentos = 0;
  bool denegarProxima = true;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    final c = super.collection(path);
    return path == 'ubicaciones' ? _Col(c, this) : c;
  }
}

class _Col implements CollectionReference<Map<String, dynamic>> {
  _Col(this._c, this._db);
  final CollectionReference<Map<String, dynamic>> _c;
  final _DenegaUnaVez _db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _Doc(_c.doc(path), _db);

  @override
  dynamic noSuchMethod(Invocation i) => Function.apply(
      (_c as dynamic).noSuchMethod, [i]);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this._d, this._db);
  final DocumentReference<Map<String, dynamic>> _d;
  final _DenegaUnaVez _db;

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) {
    _db.intentos++;
    if (_db.denegarProxima) {
      _db.denegarProxima = false;
      throw FirebaseException(
          plugin: 'cloud_firestore', code: 'permission-denied');
    }
    return _d.set(data, options);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      _d.get(options);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}
