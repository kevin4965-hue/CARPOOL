// ignore_for_file: prefer_initializing_formals
import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plataforma.dart';
import 'servicio_ubicacion.dart';

enum ResultadoTurno {
  ok,

  /// No hay permiso de ubicación: no se entra en turno.
  permisoDenegado,

  /// iOS: se concedió «Mientras se usa» y no «Siempre». Se entra en turno,
  /// pero en segundo plano iOS puede dejar de enviar la ubicación.
  soloMientrasSeUsa,
}

class TurnoController {
  TurnoController({
    required this.uid,
    required PermisosPlataforma permisos,
    required ConductoresRepo conductores,
    required UbicacionesRepo ubicaciones,
    required ServicioUbicacion servicio,
    this.esperaAck = const Duration(seconds: 3),
  }) : _permisos = permisos,
       _conductores = conductores,
       _ubicaciones = ubicaciones,
       _servicio = servicio;

  final String uid;
  final PermisosPlataforma _permisos;
  final ConductoresRepo _conductores;
  final UbicacionesRepo _ubicaciones;
  final ServicioUbicacion _servicio;

  /// Tiempo máximo que se espera la confirmación del servidor de una
  /// escritura. Sin red Firestore la aplica en local y la sincroniza luego.
  final Duration esperaAck;

  Future<void> _acotar(Future<Object?> escritura) =>
      escritura.then<void>((_) {}).timeout(esperaAck, onTimeout: () {});

  Future<void> abrirAjustes() => _permisos.abrirAjustes();

  Future<ResultadoTurno> entrar() async {
    final nivel = await _permisos.pedirUbicacion();
    if (nivel == NivelPermiso.denegado) return ResultadoTurno.permisoDenegado;
    try {
      await _permisos.pedirExencionBateria();
    } catch (_) {
      // Opcional: el turno sigue sin la exención.
    }
    await _acotar(_conductores.ponerEnTurno(uid, true));
    _servicio.iniciar(uid);
    return nivel == NivelPermiso.mientrasSeUsa && _permisos.exigeSiempre
        ? ResultadoTurno.soloMientrasSeUsa
        : ResultadoTurno.ok;
  }

  /// Si la app se reinició con `enTurno: true`, vuelve a publicar la ubicación
  /// (sin pedir nada) siempre que el permiso siga vigente.
  Future<void> reanudar() async {
    if (_servicio.activo) return;
    if (await _permisos.pedirUbicacion() == NivelPermiso.denegado) return;
    _servicio.iniciar(uid);
  }

  Future<void> salir() async {
    await _servicio.detener();
    // Se emiten las dos escrituras (en este orden) y se espera la
    // confirmación una sola vez, acotada.
    await _acotar(
      Future.wait([
        _conductores.ponerEnTurno(uid, false),
        _ubicaciones.borrar(uid),
      ]),
    );
  }
}

/// `null` mientras no haya un conductor con sesión.
final turnoControllerProvider = Provider<TurnoController?>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null || !s.activo || s.rol != Rol.conductor) return null;
  return TurnoController(
    uid: s.uid,
    permisos: ref.watch(permisosProvider),
    conductores: ref.watch(conductoresRepoProvider),
    ubicaciones: ref.watch(ubicacionesRepoProvider),
    servicio: ref.watch(servicioUbicacionProvider),
  );
});

/// `conductores/{uid}.enTurno` en vivo.
final enTurnoProvider = StreamProvider<bool>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return const Stream.empty();
  return ref
      .watch(conductoresRepoProvider)
      .conductor(s.uid)
      .map((c) => c?.enTurno ?? false);
});
