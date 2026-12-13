import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/acceso/aviso_privacidad.dart';
import 'features/acceso/login_page.dart';
import 'features/acceso/privacidad_page.dart';
import 'features/conductor/conductor_page.dart';
import 'features/conductor/mis_viajes_page.dart';
import 'features/conductor/viaje_page.dart';
import 'features/despachador/agenda_page.dart';
import 'features/despachador/mapa_page.dart';

/// Uids que ya aceptaron el aviso en este arranque. `sesionProvider` solo se
/// recalcula al cambiar el token, así que sin esto el ruteo no vería la
/// aceptación recién escrita en `usuarios/{uid}`.
class PrivacidadAceptada extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void marcar(String uid) => state = {...state, uid};
}

final privacidadAceptadaProvider =
    NotifierProvider<PrivacidadAceptada, Set<String>>(PrivacidadAceptada.new);

/// `true` si [s] aceptó la versión vigente del aviso de privacidad, o la
/// acaba de aceptar en esta sesión ([aceptadas]). Si el aviso cambia de
/// versión, se vuelve a pedir.
bool aceptoAvisoVigente(Sesion s, Set<String> aceptadas) =>
    s.versionPrivacidad == versionAvisoPrivacidad || aceptadas.contains(s.uid);

/// Decide a dónde va [ubicacion] según la sesión (`null` = se queda).
String? redirigirSegunSesion(
  AsyncValue<Sesion?> sesion,
  Set<String> aceptadas,
  String ubicacion,
) {
  // Mientras carga la sesión se conserva la ruta pedida.
  if (sesion.isLoading && !sesion.hasValue && !sesion.hasError) return null;
  final s = sesion.value;
  // Sin sesión, con la cuenta desactivada o con error: /login (que explica).
  if (s == null || !s.activo) return ubicacion == '/login' ? null : '/login';
  final acepto = aceptoAvisoVigente(s, aceptadas);
  if (!acepto) return ubicacion == '/privacidad' ? null : '/privacidad';
  final destino = s.rol == Rol.conductor ? '/conductor' : '/despachador';
  // Las subrutas del rol (/conductor/viajes...) también valen.
  if (ubicacion == destino || ubicacion.startsWith('$destino/')) return null;
  return destino;
}

final routerProvider = Provider<GoRouter>((ref) {
  final cambios = ValueNotifier<int>(0);
  ref.listen(sesionProvider, (_, __) => cambios.value++);
  ref.listen(privacidadAceptadaProvider, (_, __) => cambios.value++);
  final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: cambios,
    redirect: (context, state) => redirigirSegunSesion(
      ref.read(sesionProvider),
      ref.read(privacidadAceptadaProvider),
      state.matchedLocation,
    ),
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/privacidad', builder: (_, __) => const PrivacidadPage()),
      GoRoute(
        path: '/conductor',
        builder: (_, __) => const ConductorPage(),
        routes: [
          GoRoute(path: 'viajes', builder: (_, __) => const MisViajesPage()),
          GoRoute(
            path: 'viaje/:id',
            builder: (_, s) => ViajePage(viajeId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/despachador',
        builder: (_, s) => AgendaPage(
          viajeAbierto: s.uri.queryParameters['viaje'],
          solicitud: s.uri.queryParameters['n'],
        ),
        routes: [GoRoute(path: 'mapa', builder: (_, __) => const MapaPage())],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    cambios.dispose();
  });
  return router;
});
