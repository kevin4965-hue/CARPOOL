import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'buscador_direcciones.dart';

/// Reloj inyectable (las pruebas fijan «hoy»).
final ahoraProvider = Provider<DateTime Function()>((_) => DateTime.now);

final buscadorProvider = Provider<BuscadorDirecciones>(
  (_) => BuscadorPlaces(clave: const String.fromEnvironment('MAPS_KEY')),
);

final almacenamientoProvider = Provider<FirebaseStorage>(
  (_) => FirebaseStorage.instance,
);

final universidadesProvider = StreamProvider<List<Universidad>>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Universidad>[]);
  return ref.watch(universidadesRepoProvider).lista(s.filtroUniversidades);
});

final estudiantesProvider = StreamProvider<List<Estudiante>>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Estudiante>[]);
  return ref.watch(estudiantesRepoProvider).lista(s.filtroUniversidades);
});

final conductoresProvider = StreamProvider<List<Conductor>>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Conductor>[]);
  return ref.watch(conductoresRepoProvider).lista(s.filtroUniversidades);
});

class Despachador {
  const Despachador({
    required this.uid,
    required this.nombre,
    required this.universidades,
    required this.activo,
  });
  final String uid;
  final String nombre;
  final List<String> universidades;
  final bool activo;
}

/// Solo el admin puede listar `usuarios` (reglas).
final despachadoresProvider = StreamProvider<List<Despachador>>((ref) {
  return ref
      .watch(firestoreProvider)
      .collection('usuarios')
      .where('rol', isEqualTo: Rol.despachador.name)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            Despachador(
              uid: d.id,
              nombre: d.data()['nombre'] as String? ?? '',
              universidades: List<String>.from(
                d.data()['universidades'] as List? ?? [],
              ),
              activo: d.data()['activo'] == true,
            ),
        ]..sort((a, b) => a.nombre.compareTo(b.nombre)),
      );
});

String nombreUniversidad(List<Universidad> todas, String id) {
  for (final u in todas) {
    if (u.id == id) return u.nombre;
  }
  return id;
}

final horariosProvider = StreamProvider<List<Horario>>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Horario>[]);
  return ref.watch(horariosRepoProvider).lista(s.filtroUniversidades);
});

/// Viajes de una fecha "yyyy-MM-dd" (según las universidades de la sesión).
final viajesDelDiaProvider = StreamProvider.family<List<Viaje>, String>((
  ref,
  fecha,
) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Viaje>[]);
  return ref.watch(viajesRepoProvider).delDia(fecha, s.filtroUniversidades);
});

/// Viajes finalizados entre dos instantes (según las universidades de la
/// sesión).
final finalizadosProvider =
    StreamProvider.family<List<Viaje>, ({DateTime desde, DateTime hasta})>((
      ref,
      rango,
    ) {
      final s = ref.watch(sesionProvider).value;
      if (s == null) return Stream.value(const <Viaje>[]);
      return ref
          .watch(viajesRepoProvider)
          .finalizados(rango.desde, rango.hasta, s.filtroUniversidades);
    });

final eventosViajeProvider = StreamProvider.family<List<EventoViaje>, String>(
  (ref, id) => ref.watch(viajesRepoProvider).eventos(id),
);
