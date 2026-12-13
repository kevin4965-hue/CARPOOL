import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

/// Selección múltiple de universidades con fichas.
class SelectorUniversidades extends StatelessWidget {
  const SelectorUniversidades({
    super.key,
    required this.universidades,
    required this.seleccion,
    required this.alCambiar,
    this.error,
  });

  final List<Universidad> universidades;
  final List<String> seleccion;
  final ValueChanged<List<String>> alCambiar;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Universidades', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final u in universidades)
              FilterChip(
                label: Text(u.nombre),
                selected: seleccion.contains(u.id),
                onSelected: (v) => alCambiar(
                  v
                      ? [...seleccion, u.id]
                      : [
                          for (final x in seleccion)
                            if (x != u.id) x,
                        ],
                ),
              ),
          ],
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
