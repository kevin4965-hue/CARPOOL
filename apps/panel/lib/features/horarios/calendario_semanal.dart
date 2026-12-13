import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

const nombresDias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

/// Horarios agrupados por día de la semana (1 = lunes ... 7 = domingo).
class CalendarioSemanal extends StatelessWidget {
  const CalendarioSemanal({super.key, required this.horarios, this.alTocar});
  final List<Horario> horarios;
  final ValueChanged<Horario>? alTocar;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var d = 1; d <= 7; d++)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    nombresDias[d - 1],
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const Divider(),
                  for (final h in ([
                    for (final h in horarios)
                      if (h.dias.contains(d)) h,
                  ]..sort((a, b) => a.horaRecogida.compareTo(b.horaRecogida))))
                    Card(
                      key: ValueKey('cal-$d-${h.id}'),
                      child: InkWell(
                        onTap: alTocar == null ? null : () => alTocar!(h),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                h.horaRecogida,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                h.destino.texto,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (h.pausado) const Text('Pausado'),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
