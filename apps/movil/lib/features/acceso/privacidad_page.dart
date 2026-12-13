import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../rutas.dart';
import 'aviso_privacidad.dart';
import 'cerrar_sesion.dart';

/// Primer ingreso: el usuario debe aceptar el aviso de privacidad (Ley 1581).
class PrivacidadPage extends ConsumerStatefulWidget {
  const PrivacidadPage({super.key});

  @override
  ConsumerState<PrivacidadPage> createState() => _PrivacidadPageState();
}

class _PrivacidadPageState extends ConsumerState<PrivacidadPage> {
  bool _guardando = false;
  String? _error;

  Future<void> _aceptar() async {
    final uid = ref.read(sesionProvider).value?.uid;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(usuariosRepoProvider)
          .aceptarPrivacidad(versionAvisoPrivacidad);
      if (uid != null) {
        ref.read(privacidadAceptadaProvider.notifier).marcar(uid);
      }
    } catch (_) {
      _error = 'No se pudo guardar tu aceptación; revisa tu conexión';
    }
    if (mounted) setState(() => _guardando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(tituloAvisoPrivacidad)),
      body: SafeArea(
        child: Column(
          children: [
            const Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Text(avisoPrivacidad),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _guardando ? null : () => cerrarSesion(ref),
                    child: const Text('Cerrar sesión'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _guardando ? null : _aceptar,
                    child: const Text('Acepto'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
