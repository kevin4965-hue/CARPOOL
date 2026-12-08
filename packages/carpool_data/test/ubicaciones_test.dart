import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('publicar escribe claves exactas y recorrido con TTL de 90 días',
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
        ahora.add(const Duration(days: 90)));

    expect((await repo.enVivo(['u1']).first).single.conductorId, 'c1');
    expect(await repo.enVivo(['u2']).first, isEmpty);
    expect(await repo.enVivo(null).first, hasLength(1));
    await repo.borrar('c1');
    expect(await repo.enVivo(null).first, isEmpty);
  });
}
