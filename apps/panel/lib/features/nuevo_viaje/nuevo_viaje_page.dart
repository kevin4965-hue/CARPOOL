import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/formulario_lugar.dart';
import '../../comun/horas.dart';
import '../../comun/tabla.dart';

const errorSinEstudiante = 'Elige al menos un estudiante';
const errorSinRecogida = 'Falta la dirección de recogida';
const errorSinDestino = 'Falta la dirección de destino';
const errorFecha = 'La fecha debe ser aaaa-mm-dd';
const errorHora = 'La hora debe ser HH:mm';
const errorTarifaNights = 'Revisa el valor hora y el valor del minuto extra';
const errorTarifaAirports = 'Revisa la tarifa fija';

/// La dirección «Casa» del estudiante; si no hay una con esa etiqueta, la
/// primera; `null` si no tiene direcciones.
Lugar? direccionCasa(Estudiante e) {
  for (final d in e.direcciones) {
    if (d.etiqueta?.trim().toLowerCase() == 'casa') return d;
  }
  return e.direcciones.isEmpty ? null : e.direcciones.first;
}

int? _pesos(String texto) =>
    int.tryParse(texto.replaceAll(RegExp(r'[^0-9]'), ''));

String _horasTexto(double h) => h == h.roundToDouble()
    ? h.toInt().toString()
    : h.toString().replaceAll('.', ',');

/// Carga de un viaje a pedido (Nights o Airports) pensada para ser rápida:
/// busca al estudiante, completa la recogida y la hora, y `Enter` guarda.
class NuevoViajePage extends ConsumerStatefulWidget {
  const NuevoViajePage({super.key});

  @override
  ConsumerState<NuevoViajePage> createState() => _NuevoViajePageState();
}

class _NuevoViajePageState extends ConsumerState<NuevoViajePage> {
  final _busqueda = TextEditingController();
  final _fecha = TextEditingController();
  final _hora = TextEditingController();
  final _valorHora = TextEditingController();
  final _valorMinuto = TextEditingController();
  final _tarifaFija = TextEditingController();
  final _focoFecha = FocusNode();
  final _focoHora = FocusNode();
  final _focoValorHora = FocusNode();
  final _focoValorMinuto = FocusNode();
  final _focoTarifaFija = FocusNode();

  List<FocusNode> get _camposQueGuardan => [
    _focoFecha,
    _focoHora,
    _focoValorHora,
    _focoValorMinuto,
    _focoTarifaFija,
  ];

  final _estudiantes = <Estudiante>[];
  Lugar? _origen;
  Lugar? _destino;
  var _paradas = <Lugar>[];
  var _origenVersion = 0;

  /// Recogida rellenada sola con la «Casa» de un estudiante (no tocada).
  Lugar? _origenAuto;
  var _servicio = Servicio.nights;
  var _horas = 1.0;
  Conductor? _conductor;
  var _nightsEditado = false;
  var _tarifaFijaEditada = false;
  var _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final inicio = horaPorDefecto(ref.read(ahoraProvider)());
    _fecha.text = fechaBogota(inicio);
    _hora.text = horaBogota(inicio);
    ref.listenManual(
      universidadesProvider,
      (_, __) => _sincronizarTarifas(),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _busqueda,
      _fecha,
      _hora,
      _valorHora,
      _valorMinuto,
      _tarifaFija,
    ]) {
      c.dispose();
    }
    for (final f in _camposQueGuardan) {
      f.dispose();
    }
    super.dispose();
  }

  /// Universidad del primer estudiante; si aún no hay y existe una sola, esa.
  Universidad? _universidad() {
    final todas = ref.read(universidadesProvider).value ?? const [];
    if (_estudiantes.isNotEmpty) {
      for (final u in todas) {
        if (u.id == _estudiantes.first.universidadId) return u;
      }
      return null;
    }
    return todas.length == 1 ? todas.first : null;
  }

  /// Copia las tarifas de la universidad a los campos que el despachador no
  /// haya tocado.
  void _sincronizarTarifas() {
    final u = _universidad();
    if (u == null) return;
    if (!_nightsEditado) {
      _valorHora.text = u.tarifas.nights.valorHora.toString();
      _valorMinuto.text = u.tarifas.nights.valorMinutoExtra.toString();
    }
    if (!_tarifaFijaEditada) {
      final f = parseFecha(_fecha.text);
      if (f != null) {
        _tarifaFija.text = tarifaAirports(
          u.tarifas.airports,
          _fecha.text.trim(),
        ).toString();
      }
    }
  }

  /// Quita un estudiante. Si era el primero, la universidad (y con ella las
  /// tarifas) y la recogida automática pasan a ser las del nuevo primero.
  void _quitarEstudiante(Estudiante e) {
    setState(() {
      final eraPrimero = _estudiantes.isNotEmpty && _estudiantes.first == e;
      _estudiantes.remove(e);
      if (!eraPrimero) return;
      if (_origenAuto != null && _origen == _origenAuto) {
        final casa = _estudiantes.isEmpty
            ? null
            : direccionCasa(_estudiantes.first);
        _origen = casa;
        _origenAuto = casa;
        _origenVersion++;
      }
      _sincronizarTarifas();
    });
  }

  /// `Enter` guarda solo desde los campos corrientes (no desde las
  /// búsquedas de direcciones ni desde botones).
  KeyEventResult _alTeclear(FocusNode _, KeyEvent ev) {
    final enter =
        ev.logicalKey == LogicalKeyboardKey.enter ||
        ev.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (ev is! KeyDownEvent || !enter) return KeyEventResult.ignored;
    if (!_camposQueGuardan.any((n) => n.hasFocus)) {
      return KeyEventResult.ignored;
    }
    _guardar();
    return KeyEventResult.handled;
  }

  void _elegirEstudiante(Estudiante e) {
    setState(() {
      _estudiantes.add(e);
      _busqueda.clear();
      _error = null;
      if (_estudiantes.length == 1 && _origen == null) {
        final casa = direccionCasa(e);
        if (casa != null) {
          _origen = casa;
          _origenAuto = casa;
          _origenVersion++;
        }
      }
      _sincronizarTarifas();
    });
  }

  Future<void> _elegirFecha() async {
    final actual = parseFecha(_fecha.text) ?? DateTime.now();
    final r = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(actual.year - 1),
      lastDate: DateTime(actual.year + 2),
    );
    if (r == null || !mounted) return;
    setState(() {
      _fecha.text =
          '${r.year.toString().padLeft(4, '0')}-'
          '${r.month.toString().padLeft(2, '0')}-'
          '${r.day.toString().padLeft(2, '0')}';
      _sincronizarTarifas();
    });
  }

  Viaje? _construir() {
    String? fallo;
    final fecha = _fecha.text.trim();
    final hora = normalizarHora(_hora.text);
    if (_estudiantes.isEmpty) {
      fallo = errorSinEstudiante;
    } else if (_origen == null) {
      fallo = errorSinRecogida;
    } else if (_destino == null) {
      fallo = errorSinDestino;
    } else if (parseFecha(fecha) == null) {
      fallo = errorFecha;
    } else if (hora == null) {
      fallo = errorHora;
    }
    final vh = _pesos(_valorHora.text);
    final vm = _pesos(_valorMinuto.text);
    final fija = _pesos(_tarifaFija.text);
    if (fallo == null) {
      if (_servicio == Servicio.nights && (vh == null || vm == null)) {
        fallo = errorTarifaNights;
      } else if (_servicio == Servicio.airports && fija == null) {
        fallo = errorTarifaAirports;
      }
    }
    if (fallo != null) {
      setState(() => _error = fallo);
      return null;
    }
    return Viaje(
      id: '',
      universidadId: _estudiantes.first.universidadId,
      servicio: _servicio,
      tipo: TipoViaje.aPedido,
      fecha: fecha,
      programadoPara: instanteBogota(fecha, hora!),
      estudiantes: [
        for (final e in _estudiantes)
          EstudianteEnViaje(
            id: e.id,
            nombre: e.nombre,
            telefono: e.telefono,
            notas: e.notas,
            plan: e.plan,
            planHasta: e.planHasta,
            metodoPagoHabitual: e.metodoPagoHabitual,
          ),
      ],
      origen: _origen!,
      paradas: _paradas,
      destino: _destino!,
      conductorId: _conductor?.id,
      conductorNombre: _conductor?.nombre,
      estado: _conductor == null ? EstadoViaje.pendiente : EstadoViaje.asignado,
      tarifa: _servicio == Servicio.nights
          ? TarifaViaje(
              valorHora: vh!,
              valorMinutoExtra: vm!,
              minutosPactados: (_horas * 60).round(),
            )
          : null,
      tarifaFija: _servicio == Servicio.airports ? fija : null,
    );
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final viaje = _construir();
    if (viaje == null) return;
    final mensajes = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final repo = ref.read(viajesRepoProvider);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await repo.crearAPedido(viaje);
    } catch (e) {
      mensajes.showSnackBar(
        SnackBar(content: Text('No se pudo guardar el viaje: $e')),
      );
      if (mounted) setState(() => _guardando = false);
      return;
    }
    mensajes.showSnackBar(const SnackBar(content: Text('Viaje creado')));
    if (mounted) router.go('/hoy');
  }

  List<Estudiante> _resultados() {
    final q = _busqueda.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final digitos = q.replaceAll(RegExp(r'[^0-9]'), '');
    final todos = ref.watch(estudiantesProvider).value ?? const <Estudiante>[];
    return [
      for (final e in todos)
        if (e.activo &&
            !_estudiantes.any((x) => x.id == e.id) &&
            (e.nombre.toLowerCase().contains(q) ||
                (digitos.isNotEmpty &&
                    e.telefono
                        .replaceAll(RegExp(r'[^0-9]'), '')
                        .contains(digitos))))
          e,
    ].take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final conductores = [
      for (final c
          in ref.watch(conductoresProvider).value ?? const <Conductor>[])
        if (c.activo) c,
    ];
    final uni = _universidad();
    final t = Theme.of(context);
    return Focus(
      autofocus: true,
      onKeyEvent: _alTeclear,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CabeceraPagina(titulo: 'Nuevo viaje'),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    TextField(
                      controller: _busqueda,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Buscar estudiante (nombre o teléfono)',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    for (final e in _resultados())
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_outline),
                        title: Text(e.nombre),
                        subtitle: Text(e.telefono),
                        onTap: () => _elegirEstudiante(e),
                      ),
                    if (_estudiantes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Wrap(
                          spacing: 8,
                          children: [
                            for (final e in _estudiantes)
                              InputChip(
                                label: Text(e.nombre),
                                onDeleted: () => _quitarEstudiante(e),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    FormularioLugar(
                      key: ValueKey('origen-$_origenVersion'),
                      etiqueta: 'Recogida',
                      cerca: uni?.campus,
                      inicial: _origen,
                      alElegir: (l) => setState(() {
                        _origen = l;
                        _origenAuto = null;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 8),
                    FormularioLugar(
                      etiqueta: 'Destino',
                      cerca: uni?.campus,
                      alElegir: (l) => setState(() {
                        _destino = l;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final p in _paradas)
                          InputChip(
                            label: Text('Parada: ${p.texto}'),
                            onDeleted: () => setState(
                              () => _paradas = [
                                for (final x in _paradas)
                                  if (x != p) x,
                              ],
                            ),
                          ),
                      ],
                    ),
                    FormularioLugar(
                      etiqueta: 'Agregar parada',
                      cerca: uni?.campus,
                      limpiarAlElegir: true,
                      alElegir: (l) =>
                          setState(() => _paradas = [..._paradas, l]),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<Servicio>(
                      segments: const [
                        ButtonSegment(
                          value: Servicio.nights,
                          label: Text('Nights'),
                        ),
                        ButtonSegment(
                          value: Servicio.airports,
                          label: Text('Airports'),
                        ),
                      ],
                      selected: {_servicio},
                      onSelectionChanged: (s) => setState(() {
                        _servicio = s.first;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _fecha,
                            focusNode: _focoFecha,
                            onChanged: (_) => setState(_sincronizarTarifas),
                            decoration: InputDecoration(
                              labelText: 'Fecha',
                              hintText: 'aaaa-mm-dd',
                              suffixIcon: IconButton(
                                tooltip: 'Elegir fecha',
                                icon: const Icon(Icons.calendar_today_outlined),
                                onPressed: _elegirFecha,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _hora,
                            focusNode: _focoHora,
                            decoration: const InputDecoration(
                              labelText: 'Hora',
                              hintText: 'HH:mm',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_servicio == Servicio.nights)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Horas pactadas',
                                style: t.textTheme.labelMedium,
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Menos media hora',
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                    onPressed: _horas <= 0.5
                                        ? null
                                        : () => setState(() => _horas -= 0.5),
                                  ),
                                  Text(
                                    _horasTexto(_horas),
                                    style: t.textTheme.titleMedium,
                                  ),
                                  IconButton(
                                    tooltip: 'Más media hora',
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () =>
                                        setState(() => _horas += 0.5),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _CampoPesos(
                              controlador: _valorHora,
                              foco: _focoValorHora,
                              etiqueta: 'Valor hora',
                              alEditar: () => _nightsEditado = true,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _CampoPesos(
                              controlador: _valorMinuto,
                              foco: _focoValorMinuto,
                              etiqueta: 'Valor minuto extra',
                              alEditar: () => _nightsEditado = true,
                            ),
                          ),
                        ],
                      )
                    else
                      SizedBox(
                        width: 260,
                        child: _CampoPesos(
                          controlador: _tarifaFija,
                          foco: _focoTarifaFija,
                          etiqueta: 'Tarifa fija',
                          alEditar: () => _tarifaFijaEditada = true,
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 320,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _conductor?.id,
                        decoration: const InputDecoration(
                          labelText: 'Conductor (opcional)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Sin asignar'),
                          ),
                          for (final c in conductores)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(c.nombre),
                            ),
                        ],
                        onChanged: (id) => setState(() {
                          _conductor = conductores
                              .where((c) => c.id == id)
                              .firstOrNull;
                        }),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _error!,
                          style: TextStyle(color: t.colorScheme.error),
                        ),
                      ),
                    Row(
                      children: [
                        FilledButton(
                          onPressed: _guardando ? null : _guardar,
                          child: const Text('Guardar'),
                        ),
                        const SizedBox(width: 12),
                        TextButton(
                          onPressed: () => context.go('/hoy'),
                          child: const Text('Cancelar'),
                        ),
                        const SizedBox(width: 12),
                        Text('Enter guarda', style: t.textTheme.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Campo de pesos enteros; muestra debajo el valor como `$ 80.000`.
class _CampoPesos extends StatelessWidget {
  const _CampoPesos({
    required this.controlador,
    required this.etiqueta,
    required this.alEditar,
    required this.foco,
  });

  final TextEditingController controlador;
  final String etiqueta;
  final VoidCallback alEditar;
  final FocusNode foco;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controlador,
      builder: (context, v, _) {
        final n = _pesos(v.text);
        return TextField(
          controller: controlador,
          focusNode: foco,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => alEditar(),
          decoration: InputDecoration(
            labelText: etiqueta,
            helperText: n == null ? null : formatoPesos(n),
          ),
        );
      },
    );
  }
}
