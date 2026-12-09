import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/horas.dart';
import '../../comun/tabla.dart';
import '../festivos/festivos_banner.dart';
import 'linea_tiempo.dart';
import 'tarjeta_viaje.dart';

const _anchoHora = 80.0;
const _anchoEtiqueta = 150.0;

/// Agenda de despacho del día: franja «Sin asignar» y una fila por conductor.
class HoyPage extends ConsumerStatefulWidget {
  const HoyPage({super.key});

  @override
  ConsumerState<HoyPage> createState() => _HoyPageState();
}

class _HoyPageState extends ConsumerState<HoyPage> {
  /// `null` = hoy (sigue al reloj).
  String? _fecha;

  String _fechaEfectiva() => _fecha ?? fechaBogota(ref.read(ahoraProvider)());

  void _mover(int dias) =>
      setState(() => _fecha = sumarDias(_fechaEfectiva(), dias));

  Future<void> _elegirFecha() async {
    final actual = parseFecha(_fechaEfectiva()) ?? DateTime.now();
    final r = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(actual.year - 1),
      lastDate: DateTime(actual.year + 2),
    );
    if (r == null || !mounted) return;
    setState(() {
      _fecha =
          '${r.year.toString().padLeft(4, '0')}-'
          '${r.month.toString().padLeft(2, '0')}-'
          '${r.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _asignar(Viaje v, Conductor? c) async {
    final mensajes = ScaffoldMessenger.of(context);
    try {
      await ref.read(viajesRepoProvider).asignar(v.id, c?.id, c?.nombre);
    } catch (e) {
      mensajes.showSnackBar(
        SnackBar(content: Text('No se pudo asignar el viaje: $e')),
      );
    }
  }

  Future<void> _menuAsignar(Viaje v, List<Conductor> conductores) async {
    final r = await showDialog<({Conductor? conductor})>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Asignar viaje de ${horaBogota(v.programadoPara)}'),
        children: [
          for (final c in conductores)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, (conductor: c)),
              child: Row(
                children: [
                  Expanded(child: Text(c.nombre)),
                  if (c.id == v.conductorId) const Icon(Icons.check, size: 18),
                ],
              ),
            ),
          if (v.conductorId != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, (conductor: null)),
              child: const Text('Quitar conductor'),
            ),
        ],
      ),
    );
    if (r == null || !mounted) return;
    await _asignar(v, r.conductor);
  }

  Widget _tarjeta(
    Viaje v,
    DateTime ahora,
    List<Conductor> conductores, {
    double? ancho,
  }) {
    final tarjeta = TarjetaViaje(
      key: ValueKey('tarjeta-${v.id}'),
      viaje: v,
      alerta: enAlerta(v, ahora),
      ancho: ancho ?? anchoTarjeta,
      alTocar: seAsigna(v) ? () => _menuAsignar(v, conductores) : null,
    );
    if (!seAsigna(v)) return tarjeta;
    return Draggable<Viaje>(
      data: v,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.85,
          child: TarjetaViaje(
            viaje: v,
            alerta: enAlerta(v, ahora),
            ancho: anchoTarjeta,
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: tarjeta),
      child: tarjeta,
    );
  }

  /// Zona donde se suelta una tarjeta para asignarla a [conductor]
  /// (`null` = dejarla sin asignar).
  Widget _destino(Conductor? conductor, Widget Function(bool) hijo) {
    return DragTarget<Viaje>(
      onWillAcceptWithDetails: (d) =>
          d.data.conductorId != conductor?.id && seAsigna(d.data),
      onAcceptWithDetails: (d) => _asignar(d.data, conductor),
      builder: (context, candidatos, _) => hijo(candidatos.isNotEmpty),
    );
  }

  @override
  Widget build(BuildContext context) {
    // El pulso refresca las alertas y pasa al día nuevo a medianoche.
    ref.watch(pulsoProvider);
    final ahora = ref.watch(ahoraProvider)();
    final hoy = fechaBogota(ahora);
    final fecha = _fecha ?? hoy;
    final viajesAsync = ref.watch(viajesDelDiaProvider(fecha));
    // Viendo hoy, también los de ayer que siguen en marcha (Nights que
    // cruzan la medianoche).
    final enMarchaDeAyer = fecha == hoy
        ? ref.watch(viajesDelDiaProvider(sumarDias(hoy, -1))).value ??
              const <Viaje>[]
        : const <Viaje>[];
    final conductores = [
      for (final c
          in ref.watch(conductoresProvider).value ?? const <Conductor>[])
        if (c.activo) c,
    ];
    final viajes = [
      for (final v in conEnMarchaDeAyer(
        viajesAsync.value ?? const <Viaje>[],
        enMarchaDeAyer,
      ))
        if (v.estado != EstadoViaje.cancelado) v,
    ];
    final sinAsignar = [
      for (final v in viajes)
        if (v.conductorId == null) v,
    ];
    final porConductor = <String, List<Viaje>>{};
    for (final v in viajes) {
      if (v.conductorId != null) {
        porConductor.putIfAbsent(v.conductorId!, () => []).add(v);
      }
    }
    // Conductores con viajes que no están en el catálogo activo.
    final extras = <Conductor>[
      for (final e in porConductor.entries)
        if (!conductores.any((c) => c.id == e.key))
          Conductor(
            id: e.key,
            nombre: e.value.first.conductorNombre ?? e.key,
            telefono: '',
            vehiculo: const Vehiculo(
              placa: '',
              marca: '',
              modelo: '',
              color: '',
              cupos: 0,
            ),
          ),
    ];
    final filas = [...conductores, ...extras];
    final t = Theme.of(context);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN): () =>
            context.go('/nuevo'),
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CabeceraPagina(
              titulo: 'Hoy',
              acciones: [
                IconButton(
                  tooltip: 'Día anterior',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _mover(-1),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(fecha),
                  onPressed: _elegirFecha,
                ),
                IconButton(
                  tooltip: 'Día siguiente',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _mover(1),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo viaje'),
                  onPressed: () => context.go('/nuevo'),
                ),
              ],
            ),
            const FestivosBanner(),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _destino(
                      null,
                      (encima) => Container(
                        key: const ValueKey('sin-asignar'),
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: encima
                              ? t.colorScheme.primaryContainer
                              : t.colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: t.dividerColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sin asignar (${sinAsignar.length})',
                              style: t.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            if (sinAsignar.isEmpty)
                              const Text('Todos los viajes tienen conductor')
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final v in sinAsignar)
                                    _tarjeta(v, ahora, conductores, ancho: 240),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (filas.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No hay conductores activos.'),
                      )
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const SizedBox(width: _anchoEtiqueta + 16),
                                const EncabezadoHoras(anchoHora: _anchoHora),
                              ],
                            ),
                            for (final c in filas)
                              _destino(
                                c,
                                (encima) => Container(
                                  key: ValueKey('fila-${c.id}'),
                                  color: encima
                                      ? t.colorScheme.primaryContainer
                                      : null,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(width: 16),
                                      SizedBox(
                                        width: _anchoEtiqueta,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            top: 12,
                                          ),
                                          child: Text(
                                            c.nombre,
                                            style: t.textTheme.titleSmall,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      LineaTiempo(
                                        viajes: porConductor[c.id] ?? const [],
                                        anchoHora: _anchoHora,
                                        construir: (v) =>
                                            _tarjeta(v, ahora, conductores),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
