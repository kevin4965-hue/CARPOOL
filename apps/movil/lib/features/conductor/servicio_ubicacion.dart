// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plataforma.dart';

/// Estados en los que las posiciones también se guardan en el recorrido.
const estadosConRecorrido = {
  EstadoViaje.enCamino,
  EstadoViaje.enElPunto,
  EstadoViaje.enCurso,
  EstadoViaje.enEspera,
};

/// Publica la ubicación del conductor mientras está en turno: cada 15 s en
/// movimiento y cada 60 s detenido (`debeEnviarUbicacion`), siempre a través
/// de `UbicacionesRepo.publicar`.
class ServicioUbicacion {
  ServicioUbicacion({
    required FuenteUbicacion fuente,
    required UbicacionesRepo ubicaciones,
    required ViajesRepo viajes,
    DateTime Function()? ahora,
  }) : _fuente = fuente,
       _ubicaciones = ubicaciones,
       _viajes = viajes,
       _ahora = ahora ?? DateTime.now;

  final FuenteUbicacion _fuente;
  final UbicacionesRepo _ubicaciones;
  final ViajesRepo _viajes;
  final DateTime Function() _ahora;

  StreamSubscription<Posicion>? _posiciones;
  StreamSubscription<List<Viaje>>? _viajesSub;
  String? _viajeId;
  DateTime? _ultimoEnvio;
  Future<void>? _publicando;

  bool get activo => _posiciones != null;

  /// Viaje en curso del conductor (si lo hay) al que se asocia el recorrido.
  String? get viajeActivoId => _viajeId;

  void iniciar(String uid) {
    if (activo) return;
    _ultimoEnvio = null;
    _viajeId = null;
    // Un viaje en espera puede haber sido programado hace horas: margen de 1 día.
    _viajesSub = _viajes
        .delConductor(uid, desde: _ahora().subtract(const Duration(days: 1)))
        .listen((viajes) {
          _viajeId = viajes
              .where((v) => estadosConRecorrido.contains(v.estado))
              .map((v) => v.id)
              .firstOrNull;
        }, onError: (Object _) {});
    _posiciones = _fuente.posiciones().listen(
      (p) => _alPosicion(uid, p),
      onError: (Object _) {},
    );
  }

  void _alPosicion(String uid, Posicion p) {
    // Una publicación a la vez: si la anterior no termina, se descarta esta.
    // Tras `detener` no se emite ninguna publicación nueva.
    if (!activo || _publicando != null) return;
    final ahora = _ahora();
    if (!debeEnviarUbicacion(
      ultimoEnvio: _ultimoEnvio,
      ahora: ahora,
      velocidadMs: p.velocidadMs,
    )) {
      return;
    }
    _publicando = () async {
      try {
        await _ubicaciones.publicar(
          Ubicacion(
            conductorId: uid,
            lat: p.lat,
            lng: p.lng,
            velocidad: p.velocidadMs,
            at: ahora,
          ),
          viajeId: _viajeId,
        );
        _ultimoEnvio = ahora;
      } catch (_) {
        // Sin red o reglas: se reintenta con la siguiente posición.
      } finally {
        _publicando = null;
      }
    }();
  }

  /// Deja de escuchar y de emitir publicaciones nuevas. NO espera la
  /// publicación en vuelo: sin red Firestore no confirma hasta recuperar la
  /// conexión y bloquearía la salida de turno. Firestore aplica en orden las
  /// escrituras de un mismo cliente, así que un `borrar` posterior queda
  /// después de ella.
  Future<void> detener() async {
    final p = _posiciones;
    final v = _viajesSub;
    _posiciones = null;
    _viajesSub = null;
    unawaited(p?.cancel() ?? Future<void>.value());
    unawaited(v?.cancel() ?? Future<void>.value());
  }
}

final servicioUbicacionProvider = Provider<ServicioUbicacion>((ref) {
  final s = ServicioUbicacion(
    fuente: ref.watch(fuenteUbicacionProvider),
    ubicaciones: ref.watch(ubicacionesRepoProvider),
    viajes: ref.watch(viajesRepoProvider),
  );
  ref.onDispose(s.detener);
  return s;
});
