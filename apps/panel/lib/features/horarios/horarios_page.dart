import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/tabla.dart';
import '../festivos/festivos_banner.dart';
import 'calendario_semanal.dart';
import 'horario_form.dart';

class HorariosPage extends ConsumerStatefulWidget {
  const HorariosPage({super.key});

  @override
  ConsumerState<HorariosPage> createState() => _HorariosPageState();
}

class _HorariosPageState extends ConsumerState<HorariosPage> {
  bool _calendario = false;

  void _editar([Horario? h]) => showDialog<void>(
    context: context,
    builder: (_) => FormularioHorario(actual: h),
  );

  Future<void> _alternarPausa(Horario h) {
    final repo = ref.read(horariosRepoProvider);
    return h.pausado
        ? repo.actualizar(h.id, {'pausado': false})
        : repo.desactivar(h.id);
  }

  @override
  Widget build(BuildContext context) {
    final datos = ref.watch(horariosProvider);
    final unis = ref.watch(universidadesProvider).value ?? const [];
    final estudiantes = {
      for (final e
          in ref.watch(estudiantesProvider).value ?? const <Estudiante>[])
        e.id: e.nombre,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Horarios',
          acciones: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Lista')),
                ButtonSegment(value: true, label: Text('Calendario')),
              ],
              selected: {_calendario},
              onSelectionChanged: (s) => setState(() => _calendario = s.first),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _editar,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo horario'),
            ),
          ],
        ),
        const FestivosBanner(),
        Expanded(
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Center(child: Text('No se pudo cargar')),
            data: (lista) {
              if (lista.isEmpty) {
                return const Center(child: Text('No hay horarios'));
              }
              if (_calendario) {
                return CalendarioSemanal(horarios: lista, alTocar: _editar);
              }
              return Column(
                children: [
                  const FilaTabla(
                    encabezado: true,
                    pesos: [3, 2, 1, 3, 2, 2],
                    celdas: [
                      Text('Estudiantes'),
                      Text('Días'),
                      Text('Hora'),
                      Text('Destino'),
                      Text('Vigencia'),
                      Text(''),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.separated(
                      itemCount: lista.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final h = lista[i];
                        final uni = unis.length > 1
                            ? ' · ${nombreUniversidad(unis, h.universidadId)}'
                            : '';
                        return FilaTabla(
                          pesos: const [3, 2, 1, 3, 2, 2],
                          celdas: [
                            Text(
                              [
                                for (final id in h.estudianteIds)
                                  estudiantes[id] ?? id,
                              ].join(', '),
                            ),
                            Text(
                              [for (final d in h.dias) nombresDias[d - 1]]
                                  .join(' '),
                            ),
                            Text(h.horaRecogida),
                            Text('${h.destino.texto}$uni'),
                            Text(
                              '${h.desde} a ${h.hasta}'
                              '${h.pausado ? ' (pausado)' : ''}',
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                IconButton(
                                  tooltip: 'Editar',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _editar(h),
                                ),
                                IconButton(
                                  tooltip: h.pausado ? 'Reanudar' : 'Pausar',
                                  icon: Icon(
                                    h.pausado ? Icons.play_arrow : Icons.pause,
                                  ),
                                  onPressed: () => _alternarPausa(h),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
