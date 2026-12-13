import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:movil/app.dart';
import 'package:movil/features/acceso/aviso_privacidad.dart';
import 'package:movil/features/comun/manejador_notificaciones.dart';
import 'package:movil/features/conductor/plataforma.dart';

final aceptoEn = DateTime.utc(2026, 12, 1);

Sesion sesionDe(
  Rol rol, {
  bool acepto = true,
  bool activo = true,
  String version = versionAvisoPrivacidad,
}) => Sesion(
  uid: 'u-${rol.name}',
  rol: rol,
  universidades: const ['u1'],
  activo: activo,
  nombre: 'Prueba',
  aceptoPrivacidadEn: acepto ? aceptoEn : null,
  versionPrivacidad: acepto ? version : null,
);

/// Auth que solo registra `signOut` en [eventos].
class AuthFalso implements FirebaseAuth {
  AuthFalso(this.eventos);
  final List<String> eventos;

  @override
  Future<void> signOut() async => eventos.add('signOut');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MensajeriaFalsa implements Mensajeria {
  @override
  Future<void> pedirPermiso() async {}
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get alRenovarToken => const Stream.empty();
  @override
  Future<void> borrarToken() async {}
}

class NotificacionesFalsas extends Notificaciones {
  NotificacionesFalsas(this.eventos) : super(_MensajeriaFalsa());
  final List<String> eventos;

  @override
  Future<void> iniciar(UsuariosRepo repo) async {}

  @override
  Future<void> alCerrarSesion(UsuariosRepo repo) async =>
      eventos.add('alCerrarSesion');
}

class UsuariosEspia extends UsuariosRepo {
  UsuariosEspia(super.db, super.auth);
  int aceptaciones = 0;
  String? versionAceptada;

  @override
  Future<void> aceptarPrivacidad(String version) async {
    aceptaciones++;
    versionAceptada = version;
  }
}

class PermisosFalsos implements PermisosPlataforma {
  PermisosFalsos({this.nivel = NivelPermiso.siempre, this.siempre = false});
  NivelPermiso nivel;
  final bool siempre;
  int exenciones = 0;
  int ajustes = 0;

  @override
  bool get exigeSiempre => siempre;
  @override
  Future<NivelPermiso> pedirUbicacion() async => nivel;
  @override
  Future<void> pedirExencionBateria() async => exenciones++;
  @override
  Future<void> abrirAjustes() async => ajustes++;
}

class FuenteFalsa implements FuenteUbicacion {
  final control = StreamController<Posicion>.broadcast();
  @override
  Stream<Posicion> posiciones() => control.stream;
}

/// Viaje de [uid] en [estado], listo para sembrar en Firestore.
Map<String, dynamic> viajeDoc(String uid, EstadoViaje estado, DateTime t) =>
    Viaje(
      id: 'v1',
      universidadId: 'u1',
      servicio: Servicio.estudiantes,
      tipo: TipoViaje.aPedido,
      fecha: '2026-12-10',
      programadoPara: t,
      origen: const Lugar(texto: 'A', lat: 4.6, lng: -74.0),
      destino: const Lugar(texto: 'B', lat: 4.7, lng: -74.1),
      estado: estado,
      conductorId: uid,
      tarifaFija: 10000,
    ).toMap().map(
      (k, v) => MapEntry(k, v is DateTime ? Timestamp.fromDate(v) : v),
    );

/// Fuente de aperturas por notificación que las pruebas alimentan a mano.
class AperturasFalsas implements FuenteAperturas {
  final control = StreamController<Map<String, dynamic>>.broadcast();
  Map<String, dynamic>? arranque;

  @override
  Stream<Map<String, dynamic>> get alAbrir => control.stream;
  @override
  Future<Map<String, dynamic>?> inicial() async => arranque;
}

class Entorno {
  Entorno(
    this.sesionActual, {
    NivelPermiso permiso = NivelPermiso.siempre,
    this.flujoSesion,
  }) {
    permisos = PermisosFalsos(nivel: permiso);
    usuarios = UsuariosEspia(db, auth);
    notificaciones = NotificacionesFalsas(eventos);
  }
  final Sesion sesionActual;
  final Stream<Sesion?> Function()? flujoSesion;
  final db = FakeFirebaseFirestore();
  final eventos = <String>[];
  late final auth = AuthFalso(eventos);
  late final PermisosFalsos permisos;
  late final UsuariosEspia usuarios;
  late final NotificacionesFalsas notificaciones;
  final fuente = FuenteFalsa();
  final aperturas = AperturasFalsas();

  Future<void> sembrarConductor({bool enTurno = false}) =>
      db.collection('conductores').doc(sesionActual.uid).set({
        'nombre': 'Prueba',
        'telefono': '3000000000',
        'vehiculo': const Vehiculo(
          placa: 'ABC123',
          marca: 'Kia',
          modelo: '2020',
          color: 'Gris',
          cupos: 4,
        ).toMap(),
        'universidades': ['u1'],
        'enTurno': enTurno,
        'activo': true,
      });

  List<Override> get overrides => [
    sesionProvider.overrideWith(
      (ref) => flujoSesion?.call() ?? Stream.value(sesionActual),
    ),
    firestoreProvider.overrideWithValue(db),
    authProvider.overrideWithValue(auth),
    usuariosRepoProvider.overrideWithValue(usuarios),
    notificacionesProvider.overrideWithValue(notificaciones),
    permisosProvider.overrideWithValue(permisos),
    fuenteUbicacionProvider.overrideWithValue(fuente),
    fuenteAperturasProvider.overrideWithValue(aperturas),
  ];

  Widget get app =>
      ProviderScope(overrides: overrides, child: const MovilApp());
}
