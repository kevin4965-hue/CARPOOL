import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../acceso/cerrar_sesion.dart';

/// Marcador de posición: la pantalla real llega en la Task 17.
class DespachadorPage extends ConsumerWidget {
  const DespachadorPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Despacho')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Despachador: próximamente'),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => cerrarSesion(ref),
              child: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}
