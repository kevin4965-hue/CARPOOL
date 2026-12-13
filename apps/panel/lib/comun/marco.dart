import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Destino {
  const _Destino(this.ruta, this.titulo, this.icono, {this.soloAdmin = false});
  final String ruta;
  final String titulo;
  final IconData icono;
  final bool soloAdmin;
}

const _destinos = [
  _Destino('/hoy', 'Hoy', Icons.today_outlined),
  _Destino('/mapa', 'Mapa', Icons.map_outlined),
  _Destino('/nuevo', 'Nuevo viaje', Icons.add_road_outlined),
  _Destino('/horarios', 'Horarios', Icons.schedule_outlined),
  _Destino('/finalizados', 'Finalizados', Icons.task_alt_outlined),
  _Destino('/estudiantes', 'Estudiantes', Icons.school_outlined),
  _Destino(
    '/conductores',
    'Conductores',
    Icons.local_taxi_outlined,
    soloAdmin: true,
  ),
  _Destino(
    '/universidades',
    'Universidades',
    Icons.apartment_outlined,
    soloAdmin: true,
  ),
  _Destino('/tarifas', 'Tarifas', Icons.payments_outlined, soloAdmin: true),
  _Destino(
    '/despachadores',
    'Despachadores',
    Icons.support_agent_outlined,
    soloAdmin: true,
  ),
];

/// Estructura común: menú lateral según el rol y la página en el centro.
class Marco extends ConsumerWidget {
  const Marco({super.key, required this.ubicacion, required this.hijo});

  final String ubicacion;
  final Widget hijo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionProvider).value;
    if (sesion == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final esAdmin = sesion.rol == Rol.admin;
    final visibles = [
      for (final d in _destinos)
        if (esAdmin || !d.soloAdmin) d,
    ];
    final t = Theme.of(context);
    return Scaffold(
      body: Row(
        children: [
          Material(
            color: t.colorScheme.surfaceContainerLow,
            child: SizedBox(
              width: 232,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Despacho', style: t.textTheme.titleLarge),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final d in visibles)
                          ListTile(
                            dense: true,
                            leading: Icon(d.icono),
                            title: Text(d.titulo),
                            selected: ubicacion == d.ruta,
                            onTap: () => context.go(d.ruta),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      sesion.nombre ?? 'Usuario',
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(esAdmin ? 'Administrador' : 'Despachador'),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.logout),
                    title: const Text('Salir'),
                    onTap: () => ref.read(authProvider).signOut(),
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: hijo),
        ],
      ),
    );
  }
}
