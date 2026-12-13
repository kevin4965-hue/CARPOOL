import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:material_ui/material_ui.dart';

/// Ficha del conductor: estado, hora de la última posición, viaje actual y
/// siguiente.
class FichaConductor extends StatelessWidget {
  const FichaConductor({
    super.key,
    required this.marcador,
    required this.viajes,
    this.alCerrar,
  });

  final MarcadorModelo marcador;

  /// Viajes de hoy de este conductor.
  final List<Viaje> viajes;
  final VoidCallback? alCerrar;

  Widget _fila(String titulo, Viaje? v) {
    final texto = v == null
        ? 'Ninguno'
        : '${horaBogota(v.programadoPara)} · ${v.origen.texto} → '
              '${v.destino.texto}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$titulo: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: texto),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      key: ValueKey('ficha-${marcador.conductorId}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, size: 14, color: marcador.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(marcador.nombre, style: t.textTheme.titleMedium),
                ),
                if (alCerrar != null)
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: alCerrar,
                  ),
              ],
            ),
            Text(marcador.etiquetaEstado),
            Text('Última posición: ${marcador.hora}'),
            _fila('Viaje actual', viajeActualDe(viajes)),
            _fila('Siguiente', viajeSiguienteDe(viajes)),
          ],
        ),
      ),
    );
  }
}
