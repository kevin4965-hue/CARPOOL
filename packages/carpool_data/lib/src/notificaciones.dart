// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'repositorios/usuarios_repo.dart';

/// Envoltorio mínimo de FCM para poder probar [Notificaciones].
abstract class Mensajeria {
  Future<void> pedirPermiso();
  Future<String?> token();
  Stream<String> get alRenovarToken;
  Future<void> borrarToken();
}

// Se usan getToken/onTokenRefresh/deleteToken (obsoletos en firebase_messaging 17,
// que prefiere el FID de register()) porque las Functions envían a tokens FCM
// clásicos con el Admin SDK. Revisar al migrar el envío a FID.
class MensajeriaFirebase implements Mensajeria {
  MensajeriaFirebase(this._fcm);
  final FirebaseMessaging _fcm;

  @override
  Future<void> pedirPermiso() => _fcm.requestPermission();
  @override
  Future<String?> token() => _fcm.getToken();
  @override
  Stream<String> get alRenovarToken => _fcm.onTokenRefresh;
  @override
  Future<void> borrarToken() => _fcm.deleteToken();
}

class Notificaciones {
  Notificaciones(this._mensajeria,
      {this.esperaAck = const Duration(seconds: 3)});
  final Mensajeria _mensajeria;

  /// Tiempo máximo que `alCerrarSesion` espera la confirmación del servidor
  /// al quitar el token. Sin red la escritura queda pendiente (y se envía al
  /// volver la conexión) pero no debe impedir cerrar sesión.
  final Duration esperaAck;
  StreamSubscription<String>? _renovacion;

  /// Pide permiso, registra el token de este teléfono y escucha su renovación.
  Future<void> iniciar(UsuariosRepo repo) async {
    await _mensajeria.pedirPermiso();
    final token = await _mensajeria.token();
    if (token != null) await repo.registrarToken(token);
    await _renovacion?.cancel();
    _renovacion = _mensajeria.alRenovarToken.listen(repo.registrarToken);
  }

  /// Quita el token de este teléfono. Llamar ANTES de `signOut` (las reglas
  /// exigen sesión para escribir en `usuarios/{uid}`).
  Future<void> alCerrarSesion(UsuariosRepo repo) async {
    await _renovacion?.cancel();
    _renovacion = null;
    final token = await _mensajeria.token();
    // La escritura se emite ya (antes de `signOut`); solo se acota la espera.
    final quitando = token == null ? null : repo.quitarToken(token);
    try {
      await quitando?.timeout(esperaAck);
    } on TimeoutException {
      // Sin red: queda pendiente y se sincroniza después.
    }
    await _mensajeria.borrarToken();
  }
}
