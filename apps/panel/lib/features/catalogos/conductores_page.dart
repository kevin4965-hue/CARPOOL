import 'dart:typed_data';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/dialogo_universidades.dart';
import '../../comun/selector_universidades.dart';
import '../../comun/tabla.dart';
import 'despachadores_page.dart' show mensajeError;

const maxBytesFoto = 2 * 1024 * 1024;

class ConductoresPage extends ConsumerWidget {
  const ConductoresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(conductoresProvider);
    final unis = ref.watch(universidadesProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CabeceraPagina(
          titulo: 'Conductores',
          acciones: [
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _FormularioConductor(),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo conductor'),
            ),
          ],
        ),
        const FilaTabla(
          encabezado: true,
          pesos: [3, 2, 3, 3, 2, 3],
          celdas: [
            Text('Nombre'),
            Text('Teléfono'),
            Text('Vehículo'),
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
                return const Center(child: Text('Aún no hay conductores'));
              }
              final orden = [...lista]
                ..sort((a, b) => a.nombre.compareTo(b.nombre));
              return ListView.separated(
                itemCount: orden.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final c = orden[i];
                  final v = c.vehiculo;
                  return FilaTabla(
                    pesos: const [3, 2, 3, 3, 2, 3],
                    celdas: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundImage: c.fotoUrl == null
                                ? null
                                : NetworkImage(c.fotoUrl!),
                            child: c.fotoUrl == null
                                ? const Icon(Icons.person, size: 18)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(c.nombre)),
                        ],
                      ),
                      Text(c.telefono),
                      Text(
                        '${v.placa} · ${v.marca} ${v.modelo} · ${v.cupos} cupos',
                      ),
                      Text(
                        c.universidades
                            .map((id) => nombreUniversidad(unis, id))
                            .join(', '),
                      ),
                      Text(
                        !c.activo
                            ? 'Desactivado'
                            : c.enTurno
                            ? 'En turno'
                            : 'Fuera de turno',
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Editar universidades',
                            icon: const Icon(Icons.apartment_outlined),
                            onPressed: () => editarUniversidades(
                              context,
                              ref,
                              uid: c.id,
                              nombre: c.nombre,
                              actuales: c.universidades,
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              final m = ScaffoldMessenger.of(context);
                              try {
                                await ref
                                    .read(usuariosRepoProvider)
                                    .cambiarActivo(c.id, !c.activo);
                              } catch (e) {
                                m.showSnackBar(
                                  SnackBar(content: Text(mensajeError(e))),
                                );
                              }
                            },
                            child: Text(c.activo ? 'Desactivar' : 'Reactivar'),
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
}

class _FormularioConductor extends ConsumerStatefulWidget {
  const _FormularioConductor();

  @override
  ConsumerState<_FormularioConductor> createState() =>
      _FormularioConductorState();
}

class _FormularioConductorState extends ConsumerState<_FormularioConductor> {
  final _clave = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  final _placa = TextEditingController();
  final _marca = TextEditingController();
  final _modelo = TextEditingController();
  final _color = TextEditingController();
  final _cupos = TextEditingController(text: '4');
  List<String> _unis = [];
  Uint8List? _foto;
  String? _nombreFoto;
  String? _errorFoto;
  bool _intento = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _nombre,
      _telefono,
      _correo,
      _contrasena,
      _placa,
      _marca,
      _modelo,
      _color,
      _cupos,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _obligatorio(String? v) =>
      (v ?? '').trim().isEmpty ? 'Obligatorio' : null;

  Future<void> _elegirFoto() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg'],
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() {
      if (bytes.length > maxBytesFoto) {
        _errorFoto = 'La foto pesa más de 2 MB';
        _foto = null;
        _nombreFoto = null;
      } else {
        _errorFoto = null;
        _foto = bytes;
        _nombreFoto = f.name;
      }
    });
  }

  Future<void> _guardar() async {
    setState(() => _intento = true);
    if (!_clave.currentState!.validate() || _unis.isEmpty) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    String uid;
    try {
      uid = await ref
          .read(usuariosRepoProvider)
          .crearUsuario(
            email: _correo.text.trim(),
            password: _contrasena.text,
            nombre: _nombre.text.trim(),
            rol: Rol.conductor,
            universidades: _unis,
            telefono: _telefono.text.trim(),
            vehiculo: Vehiculo(
              placa: _placa.text.trim().toUpperCase(),
              marca: _marca.text.trim(),
              modelo: _modelo.text.trim(),
              color: _color.text.trim(),
              cupos: int.parse(_cupos.text.trim()),
            ),
          );
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeError(e);
        });
      }
      return;
    }
    // La cuenta ya existe; si la foto falla, el conductor queda creado.
    String? aviso;
    if (_foto != null) {
      try {
        final ref0 = ref
            .read(almacenamientoProvider)
            .ref('conductores/$uid.jpg');
        await ref0.putData(_foto!, SettableMetadata(contentType: 'image/jpeg'));
        await ref.read(conductoresRepoProvider).actualizar(uid, {
          'fotoUrl': await ref0.getDownloadURL(),
        });
      } catch (_) {
        aviso = 'El conductor se creó, pero no se pudo subir la foto';
      }
    }
    if (!mounted) return;
    final mensajero = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    if (aviso != null) mensajero.showSnackBar(SnackBar(content: Text(aviso)));
  }

  @override
  Widget build(BuildContext context) {
    final unis = ref.watch(universidadesProvider).value ?? const [];
    final errorColor = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: const Text('Nuevo conductor'),
      content: SizedBox(
        width: 520,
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
                  validator: _obligatorio,
                ),
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono'),
                  validator: _obligatorio,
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
                Text('Vehículo', style: Theme.of(context).textTheme.titleSmall),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _placa,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'Placa'),
                        validator: _obligatorio,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _cupos,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Cupos'),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          return n == null || n <= 0 ? 'Número > 0' : null;
                        },
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _marca,
                        decoration: const InputDecoration(labelText: 'Marca'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _modelo,
                        decoration: const InputDecoration(labelText: 'Modelo'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _color,
                        decoration: const InputDecoration(labelText: 'Color'),
                      ),
                    ),
                  ],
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _elegirFoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Foto (opcional, JPG ≤ 2 MB)'),
                    ),
                    if (_nombreFoto != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text(_nombreFoto!),
                      ),
                  ],
                ),
                if (_errorFoto != null)
                  Text(_errorFoto!, style: TextStyle(color: errorColor)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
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
          child: const Text('Crear'),
        ),
      ],
    );
  }
}
