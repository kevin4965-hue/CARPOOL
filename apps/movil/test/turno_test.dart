import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:movil/features/conductor/plataforma.dart';
import 'package:movil/features/conductor/servicio_ubicacion.dart';
import 'package:movil/features/conductor/turno_controller.dart';

import 'ayudas.dart';

Future<bool> enTurnoEnDb(Entorno e) async =>
    (await e.db.collection('conductores').doc(e.sesionActual.uid).get())
            .data()!['enTurno']
        as bool;

TurnoController controlador(
  Entorno e, {
  DateTime Function()? ahora,
  PermisosFalsos? permisos,
}) {
  final ubic = UbicacionesRepo(e.db, ahora: ahora);
  return TurnoController(
    uid: e.sesionActual.uid,
    permisos: permisos ?? e.permisos,
    conductores: ConductoresRepo(e.db),
    ubicaciones: ubic,
    servicio: ServicioUbicacion(
      fuente: e.fuente,
      ubicaciones: ubic,
      viajes: ViajesRepo(e.db, e.auth),
      ahora: ahora,
    ),
  );
}

Future<void> pausa() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  test(
    'permiso denegado: entrar() devuelve permisoDenegado y sigue fuera',
    () async {
      final e = Entorno(
        sesionDe(Rol.conductor),
        permiso: NivelPermiso.denegado,
      );
      await e.sembrarConductor();
      final c = controlador(e);

      expect(await c.entrar(), ResultadoTurno.permisoDenegado);
      expect(await enTurnoEnDb(e), isFalse);
      expect(e.permisos.exenciones, 0);
      expect(e.fuente.control.hasListener, isFalse);
    },
  );

  test(
    'entrar con permiso: enTurno true, exención de batería, servicio activo',
    () async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      final c = controlador(e);

      expect(await c.entrar(), ResultadoTurno.ok);
      expect(await enTurnoEnDb(e), isTrue);
      expect(e.permisos.exenciones, 1);
      expect(e.fuente.control.hasListener, isTrue);
      await c.salir();
    },
  );

  test('iOS con solo «mientras se usa»: entra pero avisa', () async {
    final e = Entorno(sesionDe(Rol.conductor));
    await e.sembrarConductor();
    final c = controlador(
      e,
      permisos: PermisosFalsos(
        nivel: NivelPermiso.mientrasSeUsa,
        siempre: true,
      ),
    );
    expect(await c.entrar(), ResultadoTurno.soloMientrasSeUsa);
    expect(await enTurnoEnDb(e), isTrue);
    await c.salir();
  });

  test(
    'salir() detiene el servicio, pone enTurno false y borra la ubicación',
    () async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      final uid = e.sesionActual.uid;
      await e.db.collection('ubicaciones').doc(uid).set({
        'lat': 4.6,
        'lng': -74.0,
        'velocidad': 0,
        'at': Timestamp.now(),
        'universidades': ['u1'],
      });
      final c = controlador(e);
      await c.entrar();
      await c.salir();

      expect(await enTurnoEnDb(e), isFalse);
      expect(
        (await e.db.collection('ubicaciones').doc(uid).get()).exists,
        isFalse,
      );
      expect(e.fuente.control.hasListener, isFalse);
    },
  );

  test(
    'sin red: salir() termina aunque una publicación nunca se confirme',
    () async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      final eventos = <String>[];
      final ubic = _UbicacionesSinRed(e.db, eventos, e.fuente);
      final c = TurnoController(
        uid: e.sesionActual.uid,
        permisos: e.permisos,
        conductores: ConductoresRepo(e.db),
        ubicaciones: ubic,
        servicio: ServicioUbicacion(
          fuente: e.fuente,
          ubicaciones: ubic,
          viajes: ViajesRepo(e.db, e.auth),
        ),
        esperaAck: const Duration(milliseconds: 50),
      );
      await c.entrar();
      await pausa();
      e.fuente.control.add(
        Posicion(
          lat: 4.6,
          lng: -74.0,
          velocidadMs: 8,
          at: DateTime.now().toUtc(),
        ),
      );
      await pausa();
      expect(eventos, ['publicar']); // en vuelo y sin confirmar

      await c.salir().timeout(const Duration(seconds: 2));

      // borrar se emitió después de cancelar la suscripción y de publicar.
      expect(eventos, ['publicar', 'sinOyentes', 'borrar']);
      // Ninguna posición posterior genera publicaciones nuevas.
      e.fuente.control.add(
        Posicion(
          lat: 4.6,
          lng: -74.0,
          velocidadMs: 8,
          at: DateTime.now().toUtc(),
        ),
      );
      await pausa();
      expect(eventos, ['publicar', 'sinOyentes', 'borrar']);
    },
  );

  group('ServicioUbicacion', () {
    test(
      'publica según debeEnviarUbicacion y pasa viajeId si hay viaje activo',
      () async {
        final e = Entorno(sesionDe(Rol.conductor));
        await e.sembrarConductor();
        final uid = e.sesionActual.uid;
        var ahora = DateTime.utc(2026, 12, 10, 12);
        await e.db
            .collection('viajes')
            .doc('v1')
            .set(viajeDoc(uid, EstadoViaje.enCamino, ahora));
        final c = controlador(e, ahora: () => ahora);
        await c.entrar();
        await pausa();

        Future<void> emitir(DateTime t, {double v = 8}) async {
          ahora = t;
          e.fuente.control.add(
            Posicion(lat: 4.6, lng: -74.0, velocidadMs: v, at: t),
          );
          await pausa();
        }

        Future<int> puntos() async =>
            (await e.db.collection('viajes/v1/recorrido').get()).size;

        await emitir(ahora); // primer envío
        expect(await puntos(), 1);
        await emitir(DateTime.utc(2026, 12, 10, 12, 0, 5)); // < 15 s: no
        expect(await puntos(), 1);
        await emitir(DateTime.utc(2026, 12, 10, 12, 0, 15)); // 15 s: sí
        expect(await puntos(), 2);
        // Detenido: hace falta 60 s desde el último envío.
        await emitir(DateTime.utc(2026, 12, 10, 12, 0, 40), v: 0);
        expect(await puntos(), 2);
        await emitir(DateTime.utc(2026, 12, 10, 12, 1, 20), v: 0);
        expect(await puntos(), 3);

        final u = (await e.db.collection('ubicaciones').doc(uid).get()).data()!;
        expect(u.keys.toSet(), {
          'lat',
          'lng',
          'velocidad',
          'at',
          'universidades',
        });
        await c.salir();
      },
    );

    test(
      'sin red: una publicación sin confirmar no descarta las siguientes y '
      'el recorrido sigue emitiéndose',
      () async {
        final e = Entorno(sesionDe(Rol.conductor));
        await e.sembrarConductor();
        final uid = e.sesionActual.uid;
        var ahora = DateTime.utc(2026, 12, 10, 12);
        await e.db
            .collection('viajes')
            .doc('v1')
            .set(viajeDoc(uid, EstadoViaje.enCurso, ahora));
        final ubic = _UbicacionSinAck(e.db, ahora: () => ahora);
        final c = TurnoController(
          uid: uid,
          permisos: e.permisos,
          conductores: ConductoresRepo(e.db),
          ubicaciones: ubic,
          servicio: ServicioUbicacion(
            fuente: e.fuente,
            ubicaciones: ubic,
            viajes: ViajesRepo(e.db, e.auth),
            ahora: () => ahora,
          ),
          esperaAck: const Duration(milliseconds: 50),
        );
        await c.entrar();
        await pausa();
        for (var i = 0; i < 4; i++) {
          ahora = DateTime.utc(2026, 12, 10, 12, 0, 15 * i);
          e.fuente.control.add(
            Posicion(lat: 4.6, lng: -74.0, velocidadMs: 8, at: ahora),
          );
          await pausa();
        }
        expect(ubic.escrituras, 4);
        final r = await e.db.collection('viajes/v1/recorrido').get();
        expect(r.size, 4);
        for (final d in r.docs) {
          expect(d.data().keys.toSet(), {'lat', 'lng', 'at', 'expiraEn'});
        }
        await c.salir().timeout(const Duration(seconds: 2));
      },
    );

    test('un error del GPS se avisa y se limpia con la siguiente posición', () async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      final ubic = UbicacionesRepo(e.db);
      final s = ServicioUbicacion(
        fuente: e.fuente,
        ubicaciones: ubic,
        viajes: ViajesRepo(e.db, e.auth),
      );
      final avisos = <String?>[];
      final sub = s.avisosGps.listen(avisos.add);
      s.iniciar(e.sesionActual.uid);
      await pausa();
      e.fuente.control.addError(Exception('GPS apagado'));
      await pausa();
      e.fuente.control.add(
        Posicion(lat: 4.6, lng: -74.0, velocidadMs: 0, at: DateTime.now()),
      );
      await pausa();
      expect(avisos, [null, avisoErrorGps, null]);
      await s.detener();
      await sub.cancel();
    });

    test('sin viaje activo no escribe recorrido', () async {
      final e = Entorno(sesionDe(Rol.conductor));
      await e.sembrarConductor();
      final uid = e.sesionActual.uid;
      final ahora = DateTime.utc(2026, 12, 10, 12);
      await e.db
          .collection('viajes')
          .doc('v1')
          .set(viajeDoc(uid, EstadoViaje.asignado, ahora));
      final c = controlador(e, ahora: () => ahora);
      await c.entrar();
      await pausa();
      e.fuente.control.add(
        Posicion(lat: 4.6, lng: -74.0, velocidadMs: 8, at: ahora),
      );
      await pausa();

      expect(
        (await e.db.collection('ubicaciones').doc(uid).get()).exists,
        isTrue,
      );
      expect((await e.db.collection('viajes/v1/recorrido').get()).size, 0);
      await c.salir();
    });
  });

  testWidgets(
    'pantalla: con el permiso denegado muestra el aviso y el botón a Ajustes',
    (tester) async {
      final e = Entorno(
        sesionDe(Rol.conductor),
        permiso: NivelPermiso.denegado,
      );
      await e.sembrarConductor();
      await tester.pumpWidget(e.app);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Entrar en turno'));
      await tester.pumpAndSettle();

      expect(
        find.text('Activa la ubicación para entrar en turno'),
        findsOneWidget,
      );
      expect(await enTurnoEnDb(e), isFalse);
      await tester.tap(find.text('Ir a Ajustes'));
      expect(e.permisos.ajustes, 1);
    },
  );

  testWidgets('pantalla: en turno, un error del GPS se muestra al conductor', (
    tester,
  ) async {
    final e = Entorno(sesionDe(Rol.conductor));
    await e.sembrarConductor();
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrar en turno'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('aviso-gps')), findsNothing);

    e.fuente.control.addError(Exception('GPS apagado'));
    await tester.pumpAndSettle();
    expect(find.text(avisoErrorGps), findsOneWidget);

    e.fuente.control.add(
      Posicion(lat: 4.6, lng: -74.0, velocidadMs: 0, at: DateTime.now()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('aviso-gps')), findsNothing);

    await tester.tap(find.text('Salir de turno'));
    await tester.pumpAndSettle();
  });

  testWidgets('pantalla: entrar y salir de turno', (tester) async {
    final e = Entorno(sesionDe(Rol.conductor));
    await e.sembrarConductor();
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Entrar en turno'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cambiar el turno'), findsNothing);
    expect(find.text('Salir de turno'), findsOneWidget);
    expect(await enTurnoEnDb(e), isTrue);

    await tester.tap(find.text('Salir de turno'));
    await tester.pumpAndSettle();
    expect(find.text('Entrar en turno'), findsOneWidget);
    expect(await enTurnoEnDb(e), isFalse);
  });
}

/// `ubicaciones/{uid}` nunca se confirma (sin red); el recorrido sí se
/// escribe en la base falsa.
class _UbicacionSinAck extends UbicacionesRepo {
  _UbicacionSinAck(super.db, {super.ahora});
  int escrituras = 0;

  @override
  Future<void> escribirUbicacion(Ubicacion u, List<String> unis) {
    escrituras++;
    return Completer<void>().future;
  }
}

/// `publicar` y `borrar` nunca se confirman (sin red).
class _UbicacionesSinRed extends UbicacionesRepo {
  _UbicacionesSinRed(super.db, this.eventos, this.fuente);
  final List<String> eventos;
  final FuenteFalsa fuente;

  @override
  Future<void> publicar(Ubicacion u, {String? viajeId}) {
    eventos.add('publicar');
    return Completer<void>().future;
  }

  @override
  Future<void> borrar(String uid) {
    if (!fuente.control.hasListener) eventos.add('sinOyentes');
    eventos.add('borrar');
    return Completer<void>().future;
  }
}
