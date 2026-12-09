import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'features/comun/manejador_notificaciones.dart';
import 'rutas.dart';

class MovilApp extends ConsumerWidget {
  const MovilApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Registra el token FCM de este teléfono cuando hay una sesión activa.
    ref.listen(sesionProvider, (_, siguiente) {
      final s = siguiente.value;
      if (s == null || !s.activo) return;
      ref
          .read(notificacionesProvider)
          .iniciar(ref.read(usuariosRepoProvider))
          .catchError((Object _) {});
    });
    // Abre el viaje de la notificación tocada (según el rol).
    ref.watch(manejadorNotificacionesProvider);
    return MaterialApp.router(
      title: 'Transporte U',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF37474F)),
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
