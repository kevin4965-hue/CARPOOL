import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';

/// Festivos que caen desde hoy hasta dentro de 7 días (hora de Bogotá).
List<Festivo> festivosProximos(DateTime ahora, {int dias = 7}) {
  final hoy = fechaBogota(ahora);
  final limite = fechaBogota(ahora.add(Duration(days: dias)));
  final y = int.parse(hoy.substring(0, 4));
  return [
    for (final f in [...festivosColombia(y), ...festivosColombia(y + 1)])
      if (f.fecha.compareTo(hoy) >= 0 && f.fecha.compareTo(limite) <= 0) f,
  ];
}

/// Aviso de festivos próximos con cancelación en bloque de sus viajes.
class FestivosBanner extends ConsumerWidget {
  const FestivosBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pulsoProvider); // cambia de día a medianoche
    final proximos = festivosProximos(ref.watch(ahoraProvider)());
    if (proximos.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [for (final f in proximos) _AvisoFestivo(festivo: f)],
    );
  }
}

class _AvisoFestivo extends ConsumerWidget {
  const _AvisoFestivo({required this.festivo});
  final Festivo festivo;

  Future<void> _cancelar(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar los viajes de ese día?'),
        content: Text(
          'Se cancelarán los viajes del ${festivo.fecha} (${festivo.nombre}) '
          'que aún puedan cancelarse.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar cancelación'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final unis = ref.read(sesionProvider).value?.filtroUniversidades;
    await ref.read(viajesRepoProvider).cancelarDelDia(festivo.fecha, unis);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viajes =
        ref.watch(viajesDelDiaProvider(festivo.fecha)).value ?? const <Viaje>[];
    final n = viajes.where((v) => v.estado != EstadoViaje.cancelado).length;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.event_busy),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${festivo.fecha}: ${festivo.nombre}. $n viajes programados',
              ),
            ),
            TextButton(
              onPressed: () => _cancelar(context, ref),
              child: const Text('Cancelar viajes de ese día'),
            ),
          ],
        ),
      ),
    );
  }
}
