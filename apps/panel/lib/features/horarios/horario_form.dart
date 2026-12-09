import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/formulario_lugar.dart';
import 'calendario_semanal.dart';

final _reHora = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final _reFecha = RegExp(r'^\d{4}-\d{2}-\d{2}$');

const errorSinDias = 'Elige al menos un día';
const errorVigencia = 'La fecha final no puede ser anterior a la inicial';

const errorTarifa = 'Escribe un valor en pesos';
const errorTarifaNegativa = 'La tarifa no puede ser negativa';

/// Valida la tarifa por trayecto (pesos enteros, no negativa).
String? validarTarifa(String? v) {
  final n = int.tryParse((v ?? '').trim());
  if (n == null) return errorTarifa;
  if (n < 0) return errorTarifaNegativa;
  return null;
}

/// Valida las reglas del horario; devuelve un mensaje o `null`.
String? validarVigencia(List<int> dias, String desde, String hasta) {
  if (dias.isEmpty) return errorSinDias;
  if (hasta.compareTo(desde) < 0) return errorVigencia;
  return null;
}

class FormularioHorario extends ConsumerStatefulWidget {
  const FormularioHorario({super.key, this.actual});
  final Horario? actual;

  @override
  ConsumerState<FormularioHorario> createState() => _FormularioHorarioState();
}

class _FormularioHorarioState extends ConsumerState<FormularioHorario> {
  final _clave = GlobalKey<FormState>();
  late final _hora = TextEditingController(text: widget.actual?.horaRecogida);
  late final _desde = TextEditingController(text: widget.actual?.desde);
  late final _hasta = TextEditingController(text: widget.actual?.hasta);
  late final _tarifa = TextEditingController(
    text: widget.actual?.tarifaTrayecto.toString(),
  );
  late String? _uniId = widget.actual?.universidadId;
  late Set<String> _estudiantes = {...?widget.actual?.estudianteIds};
  late Set<int> _dias = {...?widget.actual?.dias};
  late Lugar? _origen = widget.actual?.origen;
  late Lugar? _destino = widget.actual?.destino;
  late String? _conductor = widget.actual?.conductorId;
  bool _intento = false;
  bool _guardando = false;

  /// El usuario escribió la tarifa: ya no se propone la de la universidad.
  bool _tarifaTocada = false;

  /// Universidad cuya tarifa por defecto ya se propuso.
  String? _tarifaPropuestaDe;
  String? _error;

  @override
  void dispose() {
    _hora.dispose();
    _desde.dispose();
    _hasta.dispose();
    _tarifa.dispose();
    super.dispose();
  }

  /// Horario nuevo: propone `tarifas.estudiantes.trayectoPorDefecto` de la
  /// universidad elegida mientras el usuario no haya escrito una tarifa.
  void _proponerTarifa(Universidad? uni) {
    if (widget.actual != null || uni == null || _tarifaTocada) return;
    if (_tarifaPropuestaDe == uni.id) return;
    _tarifaPropuestaDe = uni.id;
    final valor = '${uni.tarifas.estudiantes.trayectoPorDefecto}';
    // Fuera del build: cambiar el texto notifica al campo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_tarifaTocada) _tarifa.text = valor;
    });
  }

  String? _fecha(String? v) =>
      v != null && _reFecha.hasMatch(v.trim()) ? null : 'Usa AAAA-MM-DD';

  Future<void> _elegirFecha(TextEditingController c) async {
    final ahora = ref.read(ahoraProvider)();
    final f = await showDatePicker(
      context: context,
      initialDate: ahora,
      firstDate: DateTime(ahora.year - 1),
      lastDate: DateTime(ahora.year + 3),
    );
    if (f != null) {
      c.text =
          '${f.year.toString().padLeft(4, '0')}-'
          '${f.month.toString().padLeft(2, '0')}-'
          '${f.day.toString().padLeft(2, '0')}';
    }
  }

  String? get _errorGeneral {
    if (_dias.isEmpty) return errorSinDias;
    final d = _desde.text.trim();
    final h = _hasta.text.trim();
    if (_reFecha.hasMatch(d) && _reFecha.hasMatch(h)) {
      return validarVigencia(_dias.toList(), d, h);
    }
    return null;
  }

  Future<void> _guardar() async {
    setState(() => _intento = true);
    final ok = _clave.currentState!.validate();
    if (!ok ||
        _errorGeneral != null ||
        _estudiantes.isEmpty ||
        _origen == null ||
        _destino == null) {
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(horariosRepoProvider);
    final dias = _dias.toList()..sort();
    final tarifa = int.tryParse(_tarifa.text.trim()) ?? 0;
    try {
      if (widget.actual == null) {
        await repo.crear(
          Horario(
            id: '',
            universidadId: _uniId!,
            estudianteIds: _estudiantes.toList(),
            dias: dias,
            horaRecogida: _hora.text.trim(),
            origen: _origen!,
            destino: _destino!,
            conductorId: _conductor,
            desde: _desde.text.trim(),
            hasta: _hasta.text.trim(),
            tarifaTrayecto: tarifa,
          ),
        );
      } else {
        await repo.actualizar(widget.actual!.id, {
          'estudianteIds': _estudiantes.toList(),
          'dias': dias,
          'horaRecogida': _hora.text.trim(),
          'origen': _origen!.toMap(),
          'destino': _destino!.toMap(),
          'conductorId': _conductor,
          'desde': _desde.text.trim(),
          'hasta': _hasta.text.trim(),
          'tarifaTrayecto': tarifa,
        });
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No se pudo guardar';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unis = ref.watch(universidadesProvider).value ?? const [];
    _uniId ??= unis.length == 1 ? unis.first.id : null;
    final uni = unis.where((u) => u.id == _uniId).firstOrNull;
    _proponerTarifa(uni);
    final todos = ref.watch(estudiantesProvider).value ?? const <Estudiante>[];
    final estudiantes = [
      for (final e in todos)
        if (e.activo && e.universidadId == _uniId) e,
    ];
    final conductores = [
      for (final c
          in ref.watch(conductoresProvider).value ?? const <Conductor>[])
        if (c.activo && c.universidades.contains(_uniId)) c,
    ];
    final errorColor = Theme.of(context).colorScheme.error;
    final general = _intento ? _errorGeneral : null;
    return AlertDialog(
      title: Text(widget.actual == null ? 'Nuevo horario' : 'Editar horario'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: _clave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('uni-$_uniId'),
                  initialValue: _uniId,
                  decoration: const InputDecoration(labelText: 'Universidad'),
                  items: [
                    for (final u in unis)
                      DropdownMenuItem(value: u.id, child: Text(u.nombre)),
                  ],
                  onChanged: widget.actual == null
                      ? (v) => setState(() {
                          _uniId = v;
                          _estudiantes = {};
                          _conductor = null;
                        })
                      : null,
                  validator: (v) => v == null ? 'Elige la universidad' : null,
                ),
                const SizedBox(height: 12),
                Text(
                  'Estudiantes',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in estudiantes)
                      FilterChip(
                        label: Text(e.nombre),
                        selected: _estudiantes.contains(e.id),
                        onSelected: (v) => setState(
                          () => _estudiantes = v
                              ? {..._estudiantes, e.id}
                              : ({..._estudiantes}..remove(e.id)),
                        ),
                      ),
                  ],
                ),
                if (_intento && _estudiantes.isEmpty)
                  Text(
                    'Elige al menos un estudiante',
                    style: TextStyle(color: errorColor),
                  ),
                const SizedBox(height: 12),
                Text('Días', style: Theme.of(context).textTheme.titleSmall),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      FilterChip(
                        label: Text(nombresDias[d - 1]),
                        selected: _dias.contains(d),
                        onSelected: (v) => setState(
                          () => _dias = v
                              ? {..._dias, d}
                              : ({..._dias}..remove(d)),
                        ),
                      ),
                  ],
                ),
                if (general != null)
                  Text(general, style: TextStyle(color: errorColor)),
                TextFormField(
                  controller: _hora,
                  decoration: const InputDecoration(
                    labelText: 'Hora de recogida',
                    hintText: 'HH:mm',
                  ),
                  validator: (v) => v != null && _reHora.hasMatch(v.trim())
                      ? null
                      : 'Usa el formato HH:mm',
                ),
                FormularioLugar(
                  etiqueta: 'Origen',
                  cerca: uni?.campus,
                  inicial: _origen,
                  alElegir: (l) => setState(() => _origen = l),
                ),
                if (_intento && _origen == null)
                  Text('Elige el origen', style: TextStyle(color: errorColor)),
                FormularioLugar(
                  etiqueta: 'Destino',
                  cerca: uni?.campus,
                  inicial: _destino,
                  alElegir: (l) => setState(() => _destino = l),
                ),
                if (_intento && _destino == null)
                  Text('Elige el destino', style: TextStyle(color: errorColor)),
                DropdownButtonFormField<String?>(
                  key: ValueKey('cond-$_uniId'),
                  initialValue: _conductor,
                  decoration: const InputDecoration(
                    labelText: 'Conductor habitual',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Sin asignar'),
                    ),
                    for (final c in conductores)
                      DropdownMenuItem(value: c.id, child: Text(c.nombre)),
                  ],
                  onChanged: (v) => setState(() => _conductor = v),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _desde,
                        decoration: InputDecoration(
                          labelText: 'Vigente desde',
                          hintText: 'AAAA-MM-DD',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.event),
                            onPressed: () => _elegirFecha(_desde),
                          ),
                        ),
                        validator: _fecha,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _hasta,
                        decoration: InputDecoration(
                          labelText: 'Vigente hasta',
                          hintText: 'AAAA-MM-DD',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.event),
                            onPressed: () => _elegirFecha(_hasta),
                          ),
                        ),
                        validator: _fecha,
                      ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _tarifa,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tarifa por trayecto (COP)',
                  ),
                  onChanged: (_) => _tarifaTocada = true,
                  validator: validarTarifa,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: TextStyle(color: errorColor)),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
