import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/horas.dart';
import '../../comun/tabla.dart';
import '../hoy/tarjeta_viaje.dart';
import 'descarga_stub.dart' if (dart.library.js_interop) 'descarga_web.dart';
import 'detalle_cobro.dart';
import 'exportar_csv.dart';

/// Descarga de archivos; las pruebas la sustituyen.
final descargaProvider = Provider<void Function(String, String)>(
  (_) => descargarArchivo,
);

enum _FiltroPago { todos, pendiente, pagado }

bool _pendiente(Viaje v) => (v.lineas ?? const <LineaCobro>[]).any(
  (l) => l.estadoPago != EstadoPago.pagado,
);

bool _pagado(Viaje v) {
  final l = v.lineas ?? const <LineaCobro>[];
  return l.isNotEmpty && l.every((x) => x.estadoPago == EstadoPago.pagado);
}

String _fechaTexto(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class FinalizadosPage extends ConsumerStatefulWidget {
  const FinalizadosPage({super.key});

  @override
  ConsumerState<FinalizadosPage> createState() => _FinalizadosPageState();
}

class _FinalizadosPageState extends ConsumerState<FinalizadosPage> {
  /// `null` = por defecto (últimos 7 días hasta hoy, según el reloj).
  String? _desde;
  String? _hasta;
  String? _uni;
  _FiltroPago _pago = _FiltroPago.todos;

  String _hastaEfectivo() => _hasta ?? fechaBogota(ref.read(ahoraProvider)());
  String _desdeEfectivo() => _desde ?? sumarDias(_hastaEfectivo(), -7);

  ({DateTime desde, DateTime hasta}) _rango() => (
    desde: instanteBogota(_desdeEfectivo(), '00:00'),
    hasta: instanteBogota(
      sumarDias(_hastaEfectivo(), 1),
      '00:00',
    ).subtract(const Duration(milliseconds: 1)),
  );

  Future<void> _elegir(bool desde) async {
    final actual =
        parseFecha(desde ? _desdeEfectivo() : _hastaEfectivo()) ??
        DateTime.now();
    final r = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(actual.year - 3),
      lastDate: DateTime(actual.year + 1),
    );
    if (r == null || !mounted) return;
    setState(() {
      if (desde) {
        _desde = _fechaTexto(r);
      } else {
        _hasta = _fechaTexto(r);
      }
    });
  }

  Future<void> _ajustar(
    String id,
    String estudianteId, {
    int? valor,
    MetodoPago? metodo,
    EstadoPago? estadoPago,
  }) async {
    final mensajes = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(viajesRepoProvider)
          .ajustarLinea(
            id,
            estudianteId,
            valor: valor,
            metodo: metodo,
            estadoPago: estadoPago,
          );
    } catch (e) {
      mensajes.showSnackBar(
        SnackBar(content: Text('No se pudo guardar el ajuste: $e')),
      );
    }
  }

  void _abrir(Viaje v) {
    final rango = _rango();
    showDialog<void>(
      context: context,
      builder: (_) => DetalleCobro(
        inicial: v,
        buscar: (ref) => ref
            .watch(finalizadosProvider(rango))
            .value
            ?.where((x) => x.id == v.id)
            .firstOrNull,
        alAjustar: _ajustar,
      ),
    );
  }

  void _exportar(List<Viaje> viajes, List<Universidad> unis) {
    final csv = generarCsv(viajes, {for (final u in unis) u.id: u.nombre});
    ref.read(descargaProvider)(
      'finalizados_${_desdeEfectivo()}_${_hastaEfectivo()}.csv',
      csv,
    );
  }

  @override
  Widget build(BuildContext context) {
    final datos = ref.watch(finalizadosProvider(_rango()));
    final unis = ref.watch(universidadesProvider).value ?? const [];
    final todos = datos.value ?? const <Viaje>[];
    final lista = [
      for (final v in todos)
        if ((_uni == null || v.universidadId == _uni) &&
            switch (_pago) {
              _FiltroPago.todos => true,
              _FiltroPago.pendiente => _pendiente(v),
              _FiltroPago.pagado => _pagado(v),
            })
          v,
    ];
    final varias = unis.length > 1;
    final pesos = varias
        ? const [2, 1, 2, 2, 2, 2, 2]
        : const [2, 1, 2, 2, 2, 2];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Finalizados',
          acciones: [
            FilledButton.icon(
              onPressed: lista.isEmpty ? null : () => _exportar(lista, unis),
              icon: const Icon(Icons.download),
              label: const Text('Exportar CSV'),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => _elegir(true),
                icon: const Icon(Icons.event),
                label: Text('Desde ${_desdeEfectivo()}'),
              ),
              OutlinedButton.icon(
                onPressed: () => _elegir(false),
                icon: const Icon(Icons.event),
                label: Text('Hasta ${_hastaEfectivo()}'),
              ),
              if (varias)
                DropdownButton<String?>(
                  value: _uni,
                  hint: const Text('Universidad'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las universidades'),
                    ),
                    for (final u in unis)
                      DropdownMenuItem(value: u.id, child: Text(u.nombre)),
                  ],
                  onChanged: (u) => setState(() => _uni = u),
                ),
              SegmentedButton<_FiltroPago>(
                segments: const [
                  ButtonSegment(value: _FiltroPago.todos, label: Text('Todos')),
                  ButtonSegment(
                    value: _FiltroPago.pendiente,
                    label: Text('Pendientes'),
                  ),
                  ButtonSegment(
                    value: _FiltroPago.pagado,
                    label: Text('Pagados'),
                  ),
                ],
                selected: {_pago},
                onSelectionChanged: (s) => setState(() => _pago = s.first),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Center(child: Text('No se pudo cargar')),
            data: (_) {
              if (lista.isEmpty) {
                return const Center(child: Text('No hay viajes finalizados'));
              }
              return Column(
                children: [
                  FilaTabla(
                    encabezado: true,
                    pesos: pesos,
                    celdas: [
                      const Text('Fecha'),
                      const Text('Hora'),
                      const Text('Servicio'),
                      const Text('Conductor'),
                      if (varias) const Text('Universidad'),
                      const Text('Total'),
                      const Text('Pago'),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.separated(
                      itemCount: lista.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final v = lista[i];
                        return InkWell(
                          onTap: () => _abrir(v),
                          child: FilaTabla(
                            pesos: pesos,
                            celdas: [
                              Text(v.fecha),
                              Text(horaBogota(v.programadoPara)),
                              Text(nombreServicio(v.servicio)),
                              Text(v.conductorNombre ?? '—'),
                              if (varias)
                                Text(nombreUniversidad(unis, v.universidadId)),
                              Text(
                                v.cobro == null
                                    ? '—'
                                    : formatoPesos(v.cobro!.totalViaje),
                              ),
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    _pagado(v)
                                        ? 'Pagado'
                                        : _pendiente(v)
                                        ? 'Pendiente'
                                        : '—',
                                  ),
                                  if (v.revisar) const InsigniaRevisar(),
                                ],
                              ),
                            ],
                          ),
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
