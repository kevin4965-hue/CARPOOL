import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'comun/marco.dart';
import 'comun/tabla.dart';
import 'features/acceso/aviso_conductor_page.dart';
import 'features/acceso/login_page.dart';
import 'features/catalogos/conductores_page.dart';
import 'features/catalogos/despachadores_page.dart';
import 'features/catalogos/estudiantes_page.dart';
import 'features/catalogos/tarifas_page.dart';
import 'features/catalogos/universidades_page.dart';
import 'features/festivos/festivos_banner.dart';
import 'features/horarios/horarios_page.dart';

/// Rutas que solo ve el administrador.
const rutasSoloAdmin = {
  '/conductores',
  '/universidades',
  '/tarifas',
  '/despachadores',
};

/// Decide a dónde va [ubicacion] según la sesión (`null` = se queda).
String? redirigirSegunSesion(AsyncValue<Sesion?> sesion, String ubicacion) {
  // Mientras carga la sesión se conserva la ruta pedida; el marco muestra
  // un indicador de carga.
  if (sesion.isLoading && !sesion.hasValue) return null;
  final s = sesion.value;
  if (s == null || !s.activo) return ubicacion == '/login' ? null : '/login';
  if (s.rol == Rol.conductor) {
    return ubicacion == '/conductor' ? null : '/conductor';
  }
  if (ubicacion == '/login' || ubicacion == '/conductor') return '/hoy';
  if (rutasSoloAdmin.contains(ubicacion) && s.rol != Rol.admin) return '/hoy';
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final cambios = ValueNotifier<int>(0);
  ref.listen(sesionProvider, (_, __) => cambios.value++);
  final router = GoRouter(
    initialLocation: '/hoy',
    refreshListenable: cambios,
    redirect: (context, state) =>
        redirigirSegunSesion(ref.read(sesionProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(
        path: '/conductor',
        builder: (_, __) => const AvisoConductorPage(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            Marco(ubicacion: state.matchedLocation, hijo: child),
        routes: [
          _ruta('/hoy', const _HoyProvisional()),
          _ruta('/mapa', const PaginaPendiente('Mapa')),
          _ruta('/nuevo', const PaginaPendiente('Nuevo viaje')),
          _ruta('/horarios', const HorariosPage()),
          _ruta('/finalizados', const PaginaPendiente('Finalizados')),
          _ruta('/estudiantes', const EstudiantesPage()),
          _ruta('/conductores', const ConductoresPage()),
          _ruta('/universidades', const UniversidadesPage()),
          _ruta('/tarifas', const TarifasPage()),
          _ruta('/despachadores', const DespachadoresPage()),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    cambios.dispose();
  });
  return router;
});

GoRoute _ruta(String ruta, Widget pagina) => GoRoute(
  path: ruta,
  pageBuilder: (_, state) =>
      NoTransitionPage(key: state.pageKey, child: pagina),
);

/// Marcador de «Hoy» hasta que se construya la pantalla; ya muestra festivos.
class _HoyProvisional extends StatelessWidget {
  const _HoyProvisional();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CabeceraPagina(titulo: 'Hoy'),
      FestivosBanner(),
      Padding(
        padding: EdgeInsets.all(16),
        child: Text('Esta pantalla se habilita en una próxima entrega.'),
      ),
    ],
  );
}
