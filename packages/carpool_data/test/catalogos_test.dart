import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Estudiante est({DateTime? aut}) => Estudiante(
    id: '',
    universidadId: 'u1',
    nombre: 'Luz',
    telefono: '300',
    autorizoDatosEn: aut);

void main() {
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  test('EstudiantesRepo.crear sin autorización lanza ArgumentError', () {
    final repo = EstudiantesRepo(db);
    expect(() => repo.crear(est()), throwsArgumentError);
  });

  test('EstudiantesRepo crea, lista, actualiza y desactiva', () async {
    final repo = EstudiantesRepo(db);
    final id = await repo.crear(est(aut: DateTime.utc(2026, 12, 1)));
    expect((await repo.lista(['u1']).first).single.nombre, 'Luz');
    expect(await repo.lista(['otra']).first, isEmpty);
    await repo.actualizar(id, {'nombre': 'Luz M'});
    expect((await repo.lista(null).first).single.nombre, 'Luz M');
    await repo.desactivar(id);
    expect((await repo.lista(null).first).single.activo, false);
  });

  test('ConductoresRepo filtra por universidades (array)', () async {
    final repo = ConductoresRepo(db);
    await db.collection('conductores').doc('c1').set({
      'nombre': 'Ana',
      'telefono': '1',
      'vehiculo': {'placa': 'AAA111'},
      'universidades': ['u1', 'u2'],
    });
    await db.collection('conductores').doc('c2').set({
      'nombre': 'Beto',
      'telefono': '2',
      'vehiculo': {'placa': 'BBB222'},
      'universidades': ['u3'],
    });
    expect((await repo.lista(['u2']).first).map((c) => c.id), ['c1']);
    expect((await repo.lista(null).first).length, 2);
    await repo.desactivar('c1');
    expect(
        (await db.collection('conductores').doc('c1').get()).data()!['activo'],
        false);
  });

  test('HorariosRepo y UniversidadesRepo listan y desactivan', () async {
    final h = HorariosRepo(db);
    final id = await h.crear(const Horario(
      id: '',
      universidadId: 'u1',
      estudianteIds: ['s1'],
      dias: [1, 3],
      horaRecogida: '06:30',
      origen: Lugar(texto: 'A', lat: 1, lng: 1),
      destino: Lugar(texto: 'B', lat: 2, lng: 2),
      desde: '2026-12-01',
      hasta: '2027-06-01',
      tarifaTrayecto: 8000,
    ));
    expect((await h.lista(['u1']).first).single.horaRecogida, '06:30');
    await h.desactivar(id);
    expect((await h.lista(['u1']).first).single.pausado, true);

    final u = UniversidadesRepo(db);
    final uid = await u.crear(const Universidad(
        id: '',
        nombre: 'U1',
        ciudad: 'Bogotá',
        dominioCorreo: 'u1.edu.co',
        campus: Coordenada(lat: 4, lng: -74)));
    await u.crear(const Universidad(
        id: '',
        nombre: 'U2',
        ciudad: 'Bogotá',
        dominioCorreo: 'u2.edu.co',
        campus: Coordenada(lat: 4, lng: -74)));
    expect((await u.lista(null).first).length, 2);
    expect((await u.lista([uid]).first).single.nombre, 'U1');
    await u.desactivar(uid);
    expect((await u.lista(null).first).single.nombre, 'U2');
  });
}
