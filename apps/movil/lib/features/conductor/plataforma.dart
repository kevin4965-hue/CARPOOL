import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Nivel de permiso de ubicación concedido.
enum NivelPermiso { denegado, mientrasSeUsa, siempre }

/// Una lectura del GPS ya desacoplada del plugin (para probar en la VM).
class Posicion {
  const Posicion({
    required this.lat,
    required this.lng,
    required this.velocidadMs,
    required this.at,
  });
  final double lat;
  final double lng;

  /// Metros por segundo (nunca negativa).
  final double velocidadMs;
  final DateTime at;
}

/// Permisos y ajustes del sistema que necesita el turno.
abstract class PermisosPlataforma {
  /// En iOS el turno exige «Siempre»; en Android basta «mientras se usa»
  /// porque la ubicación corre en un servicio en primer plano.
  bool get exigeSiempre;

  /// Pide (si hace falta) el permiso de ubicación y, en Android, el de
  /// notificaciones (el servicio en primer plano muestra una).
  Future<NivelPermiso> pedirUbicacion();

  /// Android: pide quitar la optimización de batería. No-op en iOS. Es
  /// opcional: si el usuario lo rechaza el turno sigue.
  Future<void> pedirExencionBateria();

  /// Abre los Ajustes de la app (para activar la ubicación a mano).
  Future<void> abrirAjustes();
}

/// Flujo de posiciones del GPS. El flujo de la implementación real mantiene
/// un servicio en primer plano (Android) o actualizaciones en segundo plano
/// (iOS) mientras haya un oyente.
abstract class FuenteUbicacion {
  Stream<Posicion> posiciones();
}

class PermisosReales implements PermisosPlataforma {
  const PermisosReales();

  @override
  bool get exigeSiempre => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<NivelPermiso> pedirUbicacion() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return NivelPermiso.denegado;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied ||
        p == LocationPermission.deniedForever ||
        p == LocationPermission.unableToDetermine) {
      return NivelPermiso.denegado;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android 13+: sin esto la notificación del servicio no se ve. Si lo
      // niegan el servicio igual funciona.
      await Permission.notification.request();
    }
    if (p == LocationPermission.always) return NivelPermiso.siempre;
    if (exigeSiempre) {
      final s = await Permission.locationAlways.request();
      if (s.isGranted) return NivelPermiso.siempre;
    }
    return NivelPermiso.mientrasSeUsa;
  }

  @override
  Future<void> pedirExencionBateria() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    if (await Permission.ignoreBatteryOptimizations.isGranted) return;
    await Permission.ignoreBatteryOptimizations.request();
  }

  @override
  Future<void> abrirAjustes() async {
    await openAppSettings();
  }
}

class FuenteGeolocator implements FuenteUbicacion {
  const FuenteGeolocator();

  @override
  Stream<Posicion> posiciones() {
    final LocationSettings ajustes = switch (defaultTargetPlatform) {
      TargetPlatform.android => AndroidSettings(
        accuracy: LocationAccuracy.high,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'En turno',
          notificationText: 'En turno: compartiendo tu ubicación',
          enableWakeLock: true,
          setOngoing: true,
        ),
      ),
      TargetPlatform.iOS => AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      ),
      _ => const LocationSettings(accuracy: LocationAccuracy.high),
    };
    return Geolocator.getPositionStream(locationSettings: ajustes).map(
      (p) => Posicion(
        lat: p.latitude,
        lng: p.longitude,
        velocidadMs: p.speed < 0 ? 0 : p.speed,
        at: p.timestamp,
      ),
    );
  }
}

final permisosProvider = Provider<PermisosPlataforma>(
  (ref) => const PermisosReales(),
);
final fuenteUbicacionProvider = Provider<FuenteUbicacion>(
  (ref) => const FuenteGeolocator(),
);
