import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../acceso/cerrar_sesion.dart';
import 'servicio_ubicacion.dart';
import 'turno_controller.dart';

/// Pantalla del conductor: turno y cierre de sesión. El viaje en curso llega
/// en la Task 16.
class ConductorPage extends ConsumerStatefulWidget {
  const ConductorPage({super.key});

  @override
  ConsumerState<ConductorPage> createState() => _ConductorPageState();
}

class _ConductorPageState extends ConsumerState<ConductorPage> {
  bool _ocupado = false;
  ResultadoTurno? _resultado;
  bool _reanudado = false;

  Future<void> _ejecutar(Future<ResultadoTurno?> Function() accion) async {
    setState(() => _ocupado = true);
    ResultadoTurno? r;
    try {
      r = await accion();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo cambiar el turno')),
        );
      }
    }
    if (mounted) {
      setState(() {
        _ocupado = false;
        _resultado = r;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final turno = ref.watch(turnoControllerProvider);
    final enTurno = ref.watch(enTurnoProvider).value ?? false;
    if (enTurno && !_reanudado && turno != null) {
      _reanudado = true;
      turno.reanudar();
    }
    final error = Theme.of(context).colorScheme.error;
    final avisoGps = enTurno ? ref.watch(avisoGpsProvider).value : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi turno')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                enTurno ? 'Estás en turno' : 'Fuera de turno',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  textStyle: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => context.push('/conductor/viajes'),
                child: const Text('Mis viajes'),
              ),
              const SizedBox(height: 12),
              if (enTurno)
                FilledButton(
                  onPressed: _ocupado || turno == null
                      ? null
                      : () => _ejecutar(() async {
                          await turno.salir();
                          return null;
                        }),
                  child: const Text('Salir de turno'),
                )
              else
                FilledButton(
                  onPressed: _ocupado || turno == null
                      ? null
                      : () => _ejecutar(turno.entrar),
                  child: const Text('Entrar en turno'),
                ),
              if (avisoGps != null) ...[
                const SizedBox(height: 16),
                Text(
                  avisoGps,
                  key: const ValueKey('aviso-gps'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: error),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: turno?.abrirAjustes,
                  child: const Text('Ir a Ajustes'),
                ),
              ],
              if (_resultado == ResultadoTurno.permisoDenegado) ...[
                const SizedBox(height: 16),
                Text(
                  'Activa la ubicación para entrar en turno',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: error),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: turno?.abrirAjustes,
                  child: const Text('Ir a Ajustes'),
                ),
              ],
              if (_resultado == ResultadoTurno.soloMientrasSeUsa) ...[
                const SizedBox(height: 16),
                Text(
                  'Para compartir tu ubicación con la app cerrada, elige '
                  '«Siempre» en los permisos de ubicación.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: error),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: turno?.abrirAjustes,
                  child: const Text('Ir a Ajustes'),
                ),
              ],
              const Spacer(),
              TextButton(
                onPressed: () async {
                  // Nunca dejar el turno (y el GPS) activo tras cerrar sesión.
                  if (enTurno && turno != null) {
                    try {
                      await turno.salir();
                    } catch (_) {}
                  }
                  await cerrarSesion(ref);
                },
                child: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
