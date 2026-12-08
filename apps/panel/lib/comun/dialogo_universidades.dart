import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'datos.dart';
import 'selector_universidades.dart';

/// Edita las universidades de un despachador o conductor (solo admin).
Future<void> editarUniversidades(
  BuildContext context,
  WidgetRef ref, {
  required String uid,
  required String nombre,
  required List<String> actuales,
}) async {
  final mensajero = ScaffoldMessenger.of(context);
  final elegidas = await showDialog<List<String>>(
    context: context,
    builder: (_) => _DialogoUniversidades(nombre: nombre, actuales: actuales),
  );
  if (elegidas == null) return;
  try {
    await ref.read(usuariosRepoProvider).cambiarUniversidades(uid, elegidas);
    mensajero.showSnackBar(
      const SnackBar(
        content: Text(
          'Universidades actualizadas; aplican en su próximo ingreso',
        ),
      ),
    );
  } catch (_) {
    mensajero.showSnackBar(
      const SnackBar(
        content: Text('No se pudieron actualizar las universidades'),
      ),
    );
  }
}

class _DialogoUniversidades extends ConsumerStatefulWidget {
  const _DialogoUniversidades({required this.nombre, required this.actuales});
  final String nombre;
  final List<String> actuales;

  @override
  ConsumerState<_DialogoUniversidades> createState() => _EstadoDialogo();
}

class _EstadoDialogo extends ConsumerState<_DialogoUniversidades> {
  late List<String> _sel = [...widget.actuales];

  @override
  Widget build(BuildContext context) {
    final unis = ref.watch(universidadesProvider).value ?? const [];
    return AlertDialog(
      title: Text('Universidades de ${widget.nombre}'),
      content: SizedBox(
        width: 460,
        child: SelectorUniversidades(
          universidades: unis,
          seleccion: _sel,
          alCambiar: (v) => setState(() => _sel = v),
          error: _sel.isEmpty ? 'Elige al menos una universidad' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _sel.isEmpty ? null : () => Navigator.pop(context, _sel),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
