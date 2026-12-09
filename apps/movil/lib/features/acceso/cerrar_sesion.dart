import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Quita el token FCM de este teléfono ANTES de `signOut` (las reglas exigen
/// sesión para escribir en `usuarios/{uid}`) y luego cierra la sesión. Si
/// quitar el token falla (p. ej. sin red) igual se cierra la sesión.
Future<void> cerrarSesion(WidgetRef ref) async {
  try {
    await ref
        .read(notificacionesProvider)
        .alCerrarSesion(ref.read(usuariosRepoProvider));
  } catch (_) {
    // No bloquear la salida por un token que no se pudo quitar.
  }
  await ref.read(authProvider).signOut();
}
