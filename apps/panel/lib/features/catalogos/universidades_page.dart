import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/formulario_lugar.dart';
import '../../comun/tabla.dart';

class UniversidadesPage extends ConsumerWidget {
  const UniversidadesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(universidadesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Universidades',
          acciones: [
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _FormularioUniversidad(),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nueva universidad'),
            ),
          ],
        ),
        const FilaTabla(
          encabezado: true,
          pesos: [3, 2, 3, 2],
          celdas: [
            Text('Nombre'),
            Text('Ciudad'),
            Text('Dominio de correo'),
            Text(''),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Center(child: Text('No se pudo cargar')),
            data: (lista) {
              if (lista.isEmpty) {
                return const Center(child: Text('Aún no hay universidades'));
              }
              final orden = [...lista]
                ..sort((a, b) => a.nombre.compareTo(b.nombre));
              return ListView.separated(
                itemCount: orden.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final u = orden[i];
                  return FilaTabla(
                    pesos: const [3, 2, 3, 2],
                    celdas: [
                      Text(u.nombre),
                      Text(u.ciudad),
                      Text(u.dominioCorreo),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Editar',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => _FormularioUniversidad(actual: u),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Desactivar',
                            icon: const Icon(Icons.block),
                            onPressed: () => _desactivar(context, ref, u),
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

  Future<void> _desactivar(
    BuildContext context,
    WidgetRef ref,
    Universidad u,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('¿Desactivar ${u.nombre}?'),
        content: const Text('Dejará de aparecer en las listas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(universidadesRepoProvider).desactivar(u.id);
  }
}

class _FormularioUniversidad extends ConsumerStatefulWidget {
  const _FormularioUniversidad({this.actual});
  final Universidad? actual;

  @override
  ConsumerState<_FormularioUniversidad> createState() =>
      _FormularioUniversidadState();
}

class _FormularioUniversidadState
    extends ConsumerState<_FormularioUniversidad> {
  final _clave = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.actual?.nombre);
  late final _ciudad = TextEditingController(text: widget.actual?.ciudad);
  late final _dominio = TextEditingController(
    text: widget.actual?.dominioCorreo,
  );
  late final _lat = TextEditingController(
    text: widget.actual?.campus.lat.toString(),
  );
  late final _lng = TextEditingController(
    text: widget.actual?.campus.lng.toString(),
  );
  String? _error;
  bool _guardando = false;

  String? _obligatorio(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Obligatorio' : null;

  String? _coordenada(String? v) =>
      double.tryParse((v ?? '').trim()) == null ? 'Número inválido' : null;

  Future<void> _guardar() async {
    if (!_clave.currentState!.validate()) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(universidadesRepoProvider);
    final campus = Coordenada(
      lat: double.parse(_lat.text.trim()),
      lng: double.parse(_lng.text.trim()),
    );
    try {
      if (widget.actual == null) {
        await repo.crear(
          Universidad(
            id: '',
            nombre: _nombre.text.trim(),
            ciudad: _ciudad.text.trim(),
            dominioCorreo: _dominio.text.trim(),
            campus: campus,
            tarifas: Tarifas.iniciales,
          ),
        );
      } else {
        await repo.actualizar(widget.actual!.id, {
          'nombre': _nombre.text.trim(),
          'ciudad': _ciudad.text.trim(),
          'dominioCorreo': _dominio.text.trim(),
          'campus': campus.toMap(),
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
    return AlertDialog(
      title: Text(
        widget.actual == null ? 'Nueva universidad' : 'Editar universidad',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _clave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: _obligatorio,
                ),
                TextFormField(
                  controller: _ciudad,
                  decoration: const InputDecoration(labelText: 'Ciudad'),
                  validator: _obligatorio,
                ),
                TextFormField(
                  controller: _dominio,
                  decoration: const InputDecoration(
                    labelText: 'Dominio de correo (ej. uni.edu.co)',
                  ),
                ),
                const SizedBox(height: 8),
                FormularioLugar(
                  etiqueta: 'Buscar el campus',
                  alElegir: (l) => setState(() {
                    _lat.text = l.lat.toString();
                    _lng.text = l.lng.toString();
                  }),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _lat,
                        decoration: const InputDecoration(labelText: 'Latitud'),
                        validator: _coordenada,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _lng,
                        decoration: const InputDecoration(
                          labelText: 'Longitud',
                        ),
                        validator: _coordenada,
                      ),
                    ),
                  ],
                ),
                if (widget.actual == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Se crea con las tarifas iniciales; edítalas en Tarifas.',
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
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
