import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/dialogo_universidades.dart';
import '../../comun/selector_universidades.dart';
import '../../comun/tabla.dart';

/// Mensaje legible de un error de callable.
String mensajeError(Object e) =>
    e is FirebaseFunctionsException && (e.message ?? '').isNotEmpty
    ? e.message!
    : 'No se pudo completar la operación';

class DespachadoresPage extends ConsumerWidget {
  const DespachadoresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(despachadoresProvider);
    final unis = ref.watch(universidadesProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Despachadores',
          acciones: [
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _FormularioDespachador(),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo despachador'),
            ),
          ],
        ),
        const FilaTabla(
          encabezado: true,
          pesos: [3, 4, 2, 3],
          celdas: [
            Text('Nombre'),
            Text('Universidades'),
            Text('Estado'),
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
                return const Center(child: Text('Aún no hay despachadores'));
              }
              return ListView.separated(
                itemCount: lista.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final d = lista[i];
                  return FilaTabla(
                    pesos: const [3, 4, 2, 3],
                    celdas: [
                      Text(d.nombre),
                      Text(
                        d.universidades
                            .map((id) => nombreUniversidad(unis, id))
                            .join(', '),
                      ),
                      Text(d.activo ? 'Activo' : 'Desactivado'),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Editar universidades',
                            icon: const Icon(Icons.apartment_outlined),
                            onPressed: () => editarUniversidades(
                              context,
                              ref,
                              uid: d.uid,
                              nombre: d.nombre,
                              actuales: d.universidades,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _cambiar(context, ref, d),
                            child: Text(d.activo ? 'Desactivar' : 'Reactivar'),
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

  Future<void> _cambiar(
    BuildContext context,
    WidgetRef ref,
    Despachador d,
  ) async {
    final mensajero = ScaffoldMessenger.of(context);
    try {
      await ref.read(usuariosRepoProvider).cambiarActivo(d.uid, !d.activo);
    } catch (e) {
      mensajero.showSnackBar(SnackBar(content: Text(mensajeError(e))));
    }
  }
}

class _FormularioDespachador extends ConsumerStatefulWidget {
  const _FormularioDespachador();

  @override
  ConsumerState<_FormularioDespachador> createState() =>
      _FormularioDespachadorState();
}

class _FormularioDespachadorState
    extends ConsumerState<_FormularioDespachador> {
  final _clave = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  List<String> _unis = [];
  bool _intento = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _intento = true);
    if (!_clave.currentState!.validate() || _unis.isEmpty) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(usuariosRepoProvider)
          .crearUsuario(
            email: _correo.text.trim(),
            password: _contrasena.text,
            nombre: _nombre.text.trim(),
            rol: Rol.despachador,
            universidades: _unis,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unis = ref.watch(universidadesProvider).value ?? const [];
    return AlertDialog(
      title: const Text('Nuevo despachador'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _clave,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
                ),
                TextFormField(
                  controller: _correo,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                  ),
                  validator: (v) =>
                      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch((v ?? '').trim())
                      ? null
                      : 'Correo no válido',
                ),
                TextFormField(
                  controller: _contrasena,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña temporal (mín. 8 caracteres)',
                  ),
                  validator: (v) =>
                      (v ?? '').length < 8 ? 'Mínimo 8 caracteres' : null,
                ),
                const SizedBox(height: 16),
                SelectorUniversidades(
                  universidades: unis,
                  seleccion: _unis,
                  alCambiar: (v) => setState(() => _unis = v),
                  error: _intento && _unis.isEmpty
                      ? 'Elige al menos una universidad'
                      : null,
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
          child: const Text('Crear'),
        ),
      ],
    );
  }
}
