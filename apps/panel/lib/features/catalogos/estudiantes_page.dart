import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/etiquetas.dart';
import '../../comun/formulario_lugar.dart';
import '../../comun/tabla.dart';

const textoAutorizacion = 'El estudiante autorizó el tratamiento de sus datos';
const errorAutorizacion = 'Falta la autorización de datos';

class EstudiantesPage extends ConsumerStatefulWidget {
  const EstudiantesPage({super.key});

  @override
  ConsumerState<EstudiantesPage> createState() => _EstudiantesPageState();
}

class _EstudiantesPageState extends ConsumerState<EstudiantesPage> {
  String _busqueda = '';

  @override
  Widget build(BuildContext context) {
    final datos = ref.watch(estudiantesProvider);
    final unis = ref.watch(universidadesProvider).value ?? const [];
    final ahora = ref.watch(ahoraProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Estudiantes',
          acciones: [
            SizedBox(
              width: 280,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o teléfono',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (v) =>
                    setState(() => _busqueda = v.trim().toLowerCase()),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const FormularioEstudiante(),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo estudiante'),
            ),
          ],
        ),
        const FilaTabla(
          encabezado: true,
          pesos: [3, 2, 3, 2, 2, 2],
          celdas: [
            Text('Nombre'),
            Text('Teléfono'),
            Text('Plan'),
            Text('Método habitual'),
            Text('Universidad'),
            Text(''),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Center(child: Text('No se pudo cargar')),
            data: (lista) {
              final visibles = [
                for (final e in lista)
                  if (e.activo &&
                      (_busqueda.isEmpty ||
                          e.nombre.toLowerCase().contains(_busqueda) ||
                          e.telefono.contains(_busqueda)))
                    e,
              ]..sort((a, b) => a.nombre.compareTo(b.nombre));
              if (visibles.isEmpty) {
                return const Center(child: Text('No hay estudiantes'));
              }
              return ListView.separated(
                itemCount: visibles.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final e = visibles[i];
                  final vencido = planVencido(e.plan, e.planHasta, ahora);
                  return FilaTabla(
                    pesos: const [3, 2, 3, 2, 2, 2],
                    celdas: [
                      Text(e.nombre),
                      Text(e.telefono),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            e.planHasta == null
                                ? nombrePlan(e.plan)
                                : '${nombrePlan(e.plan)} hasta ${e.planHasta}',
                          ),
                          if (vencido)
                            Chip(
                              label: const Text('Plan vencido'),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .errorContainer,
                            ),
                        ],
                      ),
                      Text(
                        e.metodoPagoHabitual == null
                            ? '—'
                            : nombreMetodo(e.metodoPagoHabitual!),
                      ),
                      Text(nombreUniversidad(unis, e.universidadId)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Editar',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => FormularioEstudiante(actual: e),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Desactivar',
                            icon: const Icon(Icons.block),
                            onPressed: () => _desactivar(e),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _desactivar(Estudiante e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Desactivar a ${e.nombre}?'),
        content: const Text('Dejará de aparecer en las listas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(estudiantesRepoProvider).desactivar(e.id);
  }
}

String _fechaTexto(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class FormularioEstudiante extends ConsumerStatefulWidget {
  const FormularioEstudiante({super.key, this.actual});
  final Estudiante? actual;

  @override
  ConsumerState<FormularioEstudiante> createState() =>
      _FormularioEstudianteState();
}

class _FormularioEstudianteState extends ConsumerState<FormularioEstudiante> {
  final _clave = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.actual?.nombre);
  late final _telefono = TextEditingController(text: widget.actual?.telefono);
  late final _notas = TextEditingController(text: widget.actual?.notas);
  final _etiquetaDireccion = TextEditingController();
  late String? _uniId = widget.actual?.universidadId;
  late List<Lugar> _direcciones = [...?widget.actual?.direcciones];
  late Plan _plan = widget.actual?.plan ?? Plan.porViaje;
  late String? _planHasta = widget.actual?.planHasta;
  late MetodoPago? _metodo = widget.actual?.metodoPagoHabitual;
  late bool _autorizo = widget.actual?.autorizoDatosEn != null;
  bool _intentoGuardar = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    _notas.dispose();
    _etiquetaDireccion.dispose();
    super.dispose();
  }

  String? _obligatorio(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Obligatorio' : null;

  Future<void> _elegirFecha() async {
    final ahora = ref.read(ahoraProvider)();
    final f = await showDatePicker(
      context: context,
      initialDate: ahora,
      firstDate: DateTime(ahora.year - 1),
      lastDate: DateTime(ahora.year + 3),
    );
    if (f != null) setState(() => _planHasta = _fechaTexto(f));
  }

  Future<void> _guardar() async {
    setState(() => _intentoGuardar = true);
    final formularioOk = _clave.currentState!.validate();
    final fechaOk = !planRequiereFecha(_plan) || _planHasta != null;
    if (!formularioOk || !fechaOk || !_autorizo) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(estudiantesRepoProvider);
    final ahora = ref.read(ahoraProvider)();
    final planHasta = planRequiereFecha(_plan) ? _planHasta : null;
    try {
      if (widget.actual == null) {
        await repo.crear(
          Estudiante(
            id: '',
            universidadId: _uniId!,
            nombre: _nombre.text.trim(),
            telefono: _telefono.text.trim(),
            direcciones: _direcciones,
            notas: _notas.text.trim(),
            plan: _plan,
            planHasta: planHasta,
            metodoPagoHabitual: _metodo,
            autorizoDatosEn: ahora.toUtc(),
          ),
        );
      } else {
        await repo.actualizar(widget.actual!.id, {
          'nombre': _nombre.text.trim(),
          'telefono': _telefono.text.trim(),
          'direcciones': [for (final d in _direcciones) d.toMap()],
          'notas': _notas.text.trim(),
          'plan': _plan.name,
          'planHasta': planHasta,
          'metodoPagoHabitual': _metodo?.name,
          if (widget.actual!.autorizoDatosEn == null)
            'autorizoDatosEn': ahora.toUtc(),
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
    final errorColor = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: Text(
        widget.actual == null ? 'Nuevo estudiante' : 'Editar estudiante',
      ),
      content: SizedBox(
        width: 520,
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
                      ? (v) => setState(() => _uniId = v)
                      : null,
                  validator: (v) => v == null ? 'Elige la universidad' : null,
                ),
                TextFormField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: _obligatorio,
                ),
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono'),
                  validator: _obligatorio,
                ),
                TextFormField(
                  controller: _notas,
                  decoration: const InputDecoration(labelText: 'Notas'),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                Text(
                  'Direcciones guardadas',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final d in _direcciones)
                      InputChip(
                        label: Text(
                          d.etiqueta == null
                              ? d.texto
                              : '${d.etiqueta}: ${d.texto}',
                        ),
                        onDeleted: () => setState(
                          () => _direcciones = [
                            for (final x in _direcciones)
                              if (x != d) x,
                          ],
                        ),
                      ),
                  ],
                ),
                TextField(
                  controller: _etiquetaDireccion,
                  decoration: const InputDecoration(
                    labelText: 'Etiqueta (Casa, Trabajo…)',
                  ),
                ),
                FormularioLugar(
                  etiqueta: 'Agregar dirección',
                  cerca: uni?.campus,
                  limpiarAlElegir: true,
                  alElegir: (l) => setState(() {
                    final et = _etiquetaDireccion.text.trim();
                    _direcciones = [
                      ..._direcciones,
                      Lugar(
                        texto: l.texto,
                        lat: l.lat,
                        lng: l.lng,
                        etiqueta: et.isEmpty ? null : et,
                      ),
                    ];
                    _etiquetaDireccion.clear();
                  }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<Plan>(
                  initialValue: _plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: [
                    for (final p in Plan.values)
                      DropdownMenuItem(value: p, child: Text(nombrePlan(p))),
                  ],
                  onChanged: (v) => setState(() => _plan = v!),
                ),
                if (planRequiereFecha(_plan)) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _elegirFecha,
                        icon: const Icon(Icons.event),
                        label: Text(
                          _planHasta == null
                              ? 'Vence el…'
                              : 'Vence el $_planHasta',
                        ),
                      ),
                      if (_intentoGuardar && _planHasta == null)
                        Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text(
                            'Indica la fecha de vencimiento',
                            style: TextStyle(color: errorColor),
                          ),
                        ),
                    ],
                  ),
                ],
                DropdownButtonFormField<MetodoPago?>(
                  initialValue: _metodo,
                  decoration: const InputDecoration(
                    labelText: 'Método de pago habitual',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Sin definir'),
                    ),
                    for (final m in MetodoPago.values)
                      DropdownMenuItem(value: m, child: Text(nombreMetodo(m))),
                  ],
                  onChanged: (v) => setState(() => _metodo = v),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _autorizo,
                  onChanged: (v) => setState(() => _autorizo = v ?? false),
                  title: const Text(textoAutorizacion),
                ),
                if (_intentoGuardar && !_autorizo)
                  Text(errorAutorizacion, style: TextStyle(color: errorColor)),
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
