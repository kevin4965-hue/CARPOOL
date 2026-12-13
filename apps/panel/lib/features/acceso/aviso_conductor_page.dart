import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Los conductores usan la app móvil, no el panel.
class AvisoConductorPage extends ConsumerWidget {
  const AvisoConductorPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.phone_android, size: 48),
            const SizedBox(height: 16),
            Text(
              'Esta cuenta es de conductor: usa la app móvil',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => ref.read(authProvider).signOut(),
              child: const Text('Salir'),
            ),
          ],
        ),
      ),
    );
  }
}
