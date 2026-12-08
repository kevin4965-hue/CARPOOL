import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'abrir_ruta.dart';
import 'cronometro.dart';

/// Inicio (UTC) del día de Bogotá de [ahora].
DateTime inicioDeDiaBogota(DateTime ahora) =>
    instanteBogota(fechaBogota(ahora), '00:00');

/// Viajes del conductor desde ayer (un viaje de noche puede seguir en curso
/// pasada la medianoche). La lista filtra a hoy + 7 días.
final viajesConductorProvider = StreamProvider.autoDispose<List<Viaje>>((ref) {
  final uid = ref.watch(sesionProvider.select((s) => s.value?.uid));
  if (uid == null) return Stream.value(const <Viaje>[]);
  final desde = inicioDeDiaBogota(
    ref.read(ahoraProvider)(),
  ).subtract(const Duration(days: 1));
  return ref.watch(viajesRepoProvider).delConductor(uid, desde: desde);
});

bool _enMarcha(EstadoViaje e) => switch (e) {
  EstadoViaje.enCamino ||
  EstadoViaje.enElPunto ||
  EstadoViaje.enCurso ||
  EstadoViaje.enEspera => true,
  _ => false,
};

/// Hoy y los próximos 7 días, más cualquier viaje en marcha.
List<Viaje> viajesVisibles(List<Viaje> todos, DateTime ahora) {
  final hoy = inicioDeDiaBogota(ahora);
  final fin = hoy.add(const Duration(days: 8));
  return [
    for (final v in todos)
      if (v.estado != EstadoViaje.cancelado &&
          (_enMarcha(v.estado) ||
              (!v.programadoPara.isBefore(hoy) &&
                  v.programadoPara.isBefore(fin))))
        v,
  ];
}

const estiloBoton = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);

/// «Llamar» y «WhatsApp» de un estudiante.
class ContactoEstudiante extends ConsumerWidget {
  const ContactoEstudiante({super.key, required this.estudiante});
  final EstudianteEnViaje estudiante;

  Future<void> _abrir(BuildContext context, WidgetRef ref, Uri url) async {
    final ok = await ref.read(lanzadorProvider).abrir(url);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No se pudo abrir la app')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conTel = estudiante.telefono.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          estudiante.nombre,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        if (estudiante.notas.isNotEmpty)
          Text(
            'Notas: ${estudiante.notas}',
            style: const TextStyle(fontSize: 20),
          ),
        if (conTel)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      textStyle: estiloBoton,
                    ),
                    onPressed: () =>
                        _abrir(context, ref, urlLlamar(estudiante.telefono)),
                    child: const Text('Llamar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      textStyle: estiloBoton,
                    ),
                    onPressed: () =>
                        _abrir(context, ref, urlWhatsApp(estudiante.telefono)),
                    child: const Text('WhatsApp'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String horaBogota(DateTime t) {
  final l = t.toUtc().subtract(const Duration(hours: 5));
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

String estadoTexto(EstadoViaje e) => switch (e) {
  EstadoViaje.asignado => 'Asignado',
  EstadoViaje.enCamino => 'En camino',
  EstadoViaje.enElPunto => 'En el punto',
  EstadoViaje.enCurso => 'En curso',
  EstadoViaje.enEspera => 'En espera',
  EstadoViaje.finalizado => 'Finalizado',
  EstadoViaje.cancelado => 'Cancelado',
  EstadoViaje.pendiente => 'Pendiente',
};

class MisViajesPage extends ConsumerWidget {
  const MisViajesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viajes = ref.watch(viajesConductorProvider);
    final ahora = ref.watch(ahoraProvider)();
    return Scaffold(
      appBar: AppBar(title: const Text('Mis viajes')),
      body: SafeArea(
        child: viajes.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(
            child: Text(
              'No se pudieron cargar los viajes',
              style: TextStyle(fontSize: 20),
            ),
          ),
          data: (todos) {
            final lista = viajesVisibles(todos, ahora);
            if (lista.isEmpty) {
              return const Center(
                child: Text(
                  'No tienes viajes en los próximos 7 días',
                  style: TextStyle(fontSize: 20),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lista.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _TarjetaViaje(viaje: lista[i]),
            );
          },
        ),
      ),
    );
  }
}

class _TarjetaViaje extends StatelessWidget {
  const _TarjetaViaje({required this.viaje});
  final Viaje viaje;

  @override
  Widget build(BuildContext context) {
    const g = TextStyle(fontSize: 20);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${viaje.fecha}  ${horaBogota(viaje.programadoPara)}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            Text(estadoTexto(viaje.estado), style: g),
            const SizedBox(height: 8),
            Text('Recoger: ${viaje.origen.texto}', style: g),
            Text('Destino: ${viaje.destino.texto}', style: g),
            const SizedBox(height: 8),
            for (final e in viaje.estudiantes) ...[
              ContactoEstudiante(estudiante: e),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 4),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                textStyle: estiloBoton,
              ),
              onPressed: () => context.push('/conductor/viaje/${viaje.id}'),
              child: const Text('Abrir viaje'),
            ),
          ],
        ),
      ),
    );
  }
}
