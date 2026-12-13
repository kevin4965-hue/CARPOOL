import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:movil/features/acceso/aviso_privacidad.dart';
import 'package:movil/rutas.dart';

import 'ayudas.dart';

void main() {
  testWidgets('primer ingreso: aviso de privacidad y «Acepto» lo registra', (
    tester,
  ) async {
    final e = Entorno(sesionDe(Rol.conductor, acepto: false));
    await e.sembrarConductor();
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();

    expect(find.text('Aviso de privacidad'), findsOneWidget);
    expect(find.textContaining('BORRADOR'), findsOneWidget);

    await tester.tap(find.text('Acepto'));
    await tester.pumpAndSettle();

    expect(e.usuarios.aceptaciones, 1);
    expect(e.usuarios.versionAceptada, versionAvisoPrivacidad);
    // Tras aceptar, el conductor pasa a su pantalla de turno.
    expect(find.text('Entrar en turno'), findsOneWidget);
  });

  testWidgets('un despachador cae en /despachador', (tester) async {
    final e = Entorno(sesionDe(Rol.despachador));
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();

    expect(find.text('Sin asignar (0)'), findsOneWidget);
    final ctx = tester.element(find.text('Sin asignar (0)'));
    expect(GoRouterState.of(ctx).matchedLocation, '/despachador');
  });

  testWidgets('el administrador también va a /despachador', (tester) async {
    final e = Entorno(sesionDe(Rol.admin));
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();
    expect(find.text('Sin asignar (0)'), findsOneWidget);
  });

  testWidgets('cuenta desactivada: «Cuenta desactivada» y Cerrar sesión', (
    tester,
  ) async {
    // sesionDesde devuelve activo:false cuando las reglas niegan la lectura
    // de usuarios/{uid} (PERMISSION_DENIED).
    final e = Entorno(sesionDe(Rol.conductor, activo: false));
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();

    expect(find.text('Cuenta desactivada'), findsOneWidget);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(e.eventos, ['alCerrarSesion', 'signOut']);
  });

  testWidgets('error al cargar la sesión: mensaje y Cerrar sesión', (
    tester,
  ) async {
    final e = Entorno(
      sesionDe(Rol.conductor),
      flujoSesion: () => Stream<Sesion?>.error(Exception('boom')),
    );
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar tu sesión'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsOneWidget);
  });

  testWidgets('Cerrar sesión llama alCerrarSesion ANTES de signOut', (
    tester,
  ) async {
    final e = Entorno(sesionDe(Rol.despachador));
    await tester.pumpWidget(e.app);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(e.eventos, ['alCerrarSesion', 'signOut']);
  });

  group('redirigirSegunSesion', () {
    String? ir(Sesion? s, String ruta, {Set<String> aceptadas = const {}}) =>
        redirigirSegunSesion(AsyncData(s), aceptadas, ruta);

    test('sin sesión va a /login', () {
      expect(ir(null, '/conductor'), '/login');
      expect(ir(null, '/login'), isNull);
    });
    test(
      'sin aceptación va a /privacidad salvo que ya la aceptó en memoria',
      () {
        final s = sesionDe(Rol.conductor, acepto: false);
        expect(ir(s, '/conductor'), '/privacidad');
        expect(ir(s, '/conductor', aceptadas: {s.uid}), isNull);
      },
    );
    test('si aceptó una versión anterior del aviso, se le vuelve a pedir', () {
      final vieja = sesionDe(Rol.conductor, version: 'borrador-1');
      expect(ir(vieja, '/conductor'), '/privacidad');
      expect(ir(vieja, '/conductor', aceptadas: {vieja.uid}), isNull);
      expect(ir(sesionDe(Rol.conductor), '/conductor'), isNull);
    });
    test('cada rol queda en su ruta', () {
      expect(ir(sesionDe(Rol.conductor), '/despachador'), '/conductor');
      expect(ir(sesionDe(Rol.conductor), '/login'), '/conductor');
      expect(ir(sesionDe(Rol.despachador), '/conductor'), '/despachador');
    });
  });
}
