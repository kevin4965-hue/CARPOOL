import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../rutas.dart';

/// Origen de las aperturas por notificación (FCM), inyectable para probar.
/// Cada mensaje es el mapa `data` de la notificación.
abstract class FuenteAperturas {
  /// Notificación tocada con la app en segundo plano.
  Stream<Map<String, dynamic>> get alAbrir;

  /// Notificación que arrancó la app desde cero (la primera vez; después
  /// `null`).
  Future<Map<String, dynamic>?> inicial();
}

class FuenteAperturasFirebase implements FuenteAperturas {
  FuenteAperturasFirebase(this._fcm);
  final FirebaseMessaging _fcm;

  @override
  Stream<Map<String, dynamic>> get alAbrir =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> inicial() async =>
      (await _fcm.getInitialMessage())?.data;
}

final fuenteAperturasProvider = Provider<FuenteAperturas>(
  (ref) => FuenteAperturasFirebase(ref.watch(messagingProvider)),
);

/// Ruta que abre el viaje [viajeId] según el rol: el conductor ve la pantalla
/// del viaje; admin y despachador, la agenda con la ficha abierta.
///
/// [solicitud] (único por apertura) va en la ruta del despachador para que
/// repetir la misma notificación vuelva a abrir la ficha.
String rutaDeViaje(Rol rol, String viajeId, [int solicitud = 0]) {
  final id = Uri.encodeComponent(viajeId);
  return rol == Rol.conductor
      ? '/conductor/viaje/$id'
      : '/despachador?viaje=$id&n=$solicitud';
}

/// Escucha las aperturas por notificación y navega. Si la sesión aún no está
/// lista (arranque en frío) o falta aceptar el aviso de privacidad, deja la
/// apertura pendiente y la ejecuta cuando se pueda. Ignora mensajes sin
/// `viajeId`.
final manejadorNotificacionesProvider = Provider<void>((ref) {
  final fuente = ref.watch(fuenteAperturasProvider);
  String? pendiente;
  var contador = 0;

  void intentar() {
    final id = pendiente;
    if (id == null) return;
    final s = ref.read(sesionProvider).value;
    if (s == null || !s.activo) return;
    final acepto =
        s.aceptoPrivacidadEn != null ||
        ref.read(privacidadAceptadaProvider).contains(s.uid);
    if (!acepto) return;
    pendiente = null;
    ref.read(routerProvider).go(rutaDeViaje(s.rol, id, ++contador));
  }

  void recibir(Map<String, dynamic>? datos) {
    final id = datos?['viajeId'];
    if (id is! String || id.isEmpty) return;
    pendiente = id;
    intentar();
  }

  ref.listen(sesionProvider, (_, __) => intentar());
  ref.listen(privacidadAceptadaProvider, (_, __) => intentar());
  final sub = fuente.alAbrir.listen(recibir, onError: (Object _) {});
  fuente.inicial().then(recibir, onError: (Object _) {});
  ref.onDispose(sub.cancel);
});
