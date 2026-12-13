import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ayudas.dart';

void main() {
  late FakeFirebaseFirestore db;
  late ViajesRepo repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(
        signedIn: true, mockUser: MockUser(uid: 'c1', email: 'c@x.co'));
    repo = ViajesRepo(db, auth);
  });

  Future<Map<String, dynamic>> leer(String id) async =>
      (await db.collection('viajes').doc(id).get()).data()!;

  test('asignar deja asignado y desasignar deja pendiente', () async {
    await sembrar(db, viajeDe());
    await repo.asignar('v1', 'c1', 'Ana');
    var d = await leer('v1');
    expect(d['estado'], 'asignado');
    expect(d['conductorId'], 'c1');
    expect(d['conductorNombre'], 'Ana');
    expect(d['editadoManual'], false);

    await repo.asignar('v1', null, null);
    d = await leer('v1');
    expect(d['estado'], 'pendiente');
    expect(d['conductorId'], isNull);
  });

  test('asignar un viaje fijo marca editadoManual', () async {
    await sembrar(db, viajeDe(tipo: TipoViaje.fijo));
    await repo.asignar('v1', 'c1', 'Ana');
    expect((await leer('v1'))['editadoManual'], true);
  });

  test('asignar rechaza viajes ya en marcha', () async {
    await sembrar(db, viajeDe(estado: EstadoViaje.enCurso));
    expect(() => repo.asignar('v1', 'c1', 'Ana'), throwsStateError);
  });

  test('editar marca editadoManual y convierte DateTime', () async {
    await sembrar(db, viajeDe());
    await repo.editar('v1', {'programadoPara': DateTime.utc(2026, 12, 10, 15)});
    final d = await leer('v1');
    expect(d['editadoManual'], true);
    expect(d['programadoPara'], isA<Timestamp>());
  });

  test('cambiarEstado escribe viaje y evento con las claves exactas', () async {
    await sembrar(db, viajeDe(estado: EstadoViaje.asignado, conductorId: 'c1'));
    final tel = DateTime.utc(2026, 12, 10, 12, 1);
    await repo.cambiarEstado('v1', EstadoViaje.enCamino, tel);

    final v = await leer('v1');
    expect(v['estado'], 'enCamino');
    expect(v['actualizadoEn'], isA<Timestamp>());

    final ev = await db.collection('viajes/v1/eventos').get();
    expect(ev.docs, hasLength(1));
    final e = ev.docs.single.data();
    expect(e.keys.toSet(), {'estado', 'telefonoAt', 'servidorAt', 'autorUid'});
    expect(e['estado'], 'enCamino');
    expect(e['autorUid'], 'c1');
    expect((e['telefonoAt'] as Timestamp).toDate().toUtc(), tel);
    expect(e['servidorAt'], isA<Timestamp>());
  });

  test('cambiarEstado no escribe nada si la transición no es válida', () async {
    await sembrar(db, viajeDe(estado: EstadoViaje.asignado, conductorId: 'c1'));
    await expectLater(
        repo.cambiarEstado('v1', EstadoViaje.finalizado, DateTime.now()),
        throwsStateError);
    expect((await leer('v1'))['estado'], 'asignado');
    expect((await db.collection('viajes/v1/eventos').get()).docs, isEmpty);
  });

  // fake_cloud_firestore ignora `Source`: aquí solo se comprueba que la lectura
  // con origen caché no cambia la validación ni las formas de escritura (la
  // preferencia por la caché se verifica en el dispositivo).
  test('cambiarEstado con viaje inexistente lanza StateError', () async {
    await expectLater(
        repo.cambiarEstado('nada', EstadoViaje.enCamino, DateTime.now()),
        throwsStateError);
  });

  test('cancelarDelDia no cancela viajes enCurso', () async {
    await sembrar(db, viajeDe(id: 'a', estado: EstadoViaje.pendiente));
    await sembrar(db, viajeDe(id: 'b', estado: EstadoViaje.asignado));
    await sembrar(db, viajeDe(id: 'c', estado: EstadoViaje.enCurso));
    await sembrar(db, viajeDe(id: 'd', uni: 'otra'));
    await sembrar(db, viajeDe(id: 'e', fecha: '2026-12-11'));
    await repo.cancelarDelDia('2026-12-10', ['u1']);
    expect((await leer('a'))['estado'], 'cancelado');
    expect((await leer('b'))['estado'], 'cancelado');
    expect((await leer('c'))['estado'], 'enCurso');
    expect((await leer('d'))['estado'], 'pendiente');
    expect((await leer('e'))['estado'], 'pendiente');
  });

  test('delDia: admin (unis null) ve todo; despachador solo sus unis',
      () async {
    await sembrar(db, viajeDe(id: 'a'));
    await sembrar(db, viajeDe(id: 'b', uni: 'u2'));
    expect((await repo.delDia('2026-12-10', null).first).length, 2);
    expect((await repo.delDia('2026-12-10', ['u2']).first).map((v) => v.id),
        ['b']);
    expect(await repo.delDia('2026-12-10', []).first, isEmpty);
  });

  test('un documento malformado se omite sin romper el stream', () async {
    await sembrar(db, viajeDe(id: 'ok'));
    await db
        .collection('viajes')
        .doc('mal')
        .set(docDe(viajeDe(id: 'mal'), {'estado': 'inventado'}));
    final l = await repo.delDia('2026-12-10', null).first;
    expect(l.map((v) => v.id), ['ok']);
  });

  test('crearAPedido crea y devuelve el id', () async {
    final id = await repo.crearAPedido(viajeDe(id: ''));
    final d = await leer(id);
    expect(d['tipo'], 'aPedido');
    expect(d['programadoPara'], isA<Timestamp>());
  });

  test('delConductor, eventos y finalizados', () async {
    await sembrar(db, viajeDe(id: 'a', conductorId: 'c1'));
    await sembrar(db, viajeDe(id: 'b', conductorId: 'c2'));
    final l =
        await repo.delConductor('c1', desde: DateTime.utc(2026, 12, 10)).first;
    expect(l.map((v) => v.id), ['a']);

    await db.collection('viajes/a/eventos').add({
      'estado': 'enCamino',
      'telefonoAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10, 12)),
      'servidorAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10, 12)),
      'autorUid': 'c1',
    });
    final ev = await repo.eventos('a').first;
    expect(ev.single.estado, EstadoViaje.enCamino);

    await sembrar(db, viajeDe(id: 'f', estado: EstadoViaje.finalizado));
    final f = await repo
        .finalizados(DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 31), null)
        .first;
    expect(f.map((v) => v.id), ['f']);
  });

  test('ajustarLinea cambia solo esa línea y la marca ajustada', () async {
    Map<String, dynamic> linea(String id) => {
          'estudianteId': id,
          'plan': 'porViaje',
          'valor': 5000,
          'metodo': 'efectivo',
          'estadoPago': 'pendiente',
          'ajustadoManual': false,
        };
    await db.collection('viajes').doc('v1').set(docDe(
        viajeDe(estado: EstadoViaje.finalizado),
        {'lineas': [linea('s1'), linea('s2')]}));
    await repo.ajustarLinea('v1', 's2',
        valor: 3000, metodo: MetodoPago.nequi, estadoPago: EstadoPago.pagado);
    final l = (await leer('v1'))['lineas'] as List;
    expect(l[0]['valor'], 5000);
    expect(l[0]['ajustadoManual'], false);
    expect(l[1]['valor'], 3000);
    expect(l[1]['metodo'], 'nequi');
    expect(l[1]['estadoPago'], 'pagado');
    expect(l[1]['ajustadoManual'], true);
  });

  test('ajustarLinea sin valor no marca ajustadoManual', () async {
    await db.collection('viajes').doc('v1').set(docDe(
        viajeDe(estado: EstadoViaje.finalizado), {
      'lineas': [
        {
          'estudianteId': 's1',
          'plan': 'porViaje',
          'valor': 5000,
          'metodo': 'efectivo',
          'estadoPago': 'pendiente',
          'ajustadoManual': false,
        }
      ]
    }));
    await repo.ajustarLinea('v1', 's1', estadoPago: EstadoPago.pagado);
    final l = ((await leer('v1'))['lineas'] as List).single;
    expect(l['estadoPago'], 'pagado');
    expect(l['valor'], 5000);
    expect(l['ajustadoManual'], false);
  });
}
