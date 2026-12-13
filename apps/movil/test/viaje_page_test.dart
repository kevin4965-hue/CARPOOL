import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movil/features/conductor/abrir_ruta.dart';
import 'package:movil/features/conductor/cronometro.dart';
import 'package:movil/features/conductor/resumen_cobro.dart';
import 'package:movil/features/conductor/viaje_page.dart';

import 'ayudas.dart';

final programado = DateTime.utc(2026, 12, 10, 15); // 10:00 Bogotá
final reloj = DateTime.utc(2026, 12, 10, 16, 5); // 11:05 Bogotá

/// Repo que registra llamadas y simula la escritura local de Firestore: lo
/// local se aplica al instante y la confirmación llega tarde o nunca.
class RepoEspia extends ViajesRepo {
  RepoEspia(
    this.db,
    FirebaseAuth auth, {
    this.demora,
    this.demoraGet,
    this.nuncaCompleta = false,
  })
    : super(db, auth);
  final FirebaseFirestore db;
  final Duration? demora;

  /// Como el `get()` previo del repo real: tarda antes de escribir en local.
  final Duration? demoraGet;
  final bool nuncaCompleta;
  final llamadas = <EstadoViaje>[];

  @override
  Future<void> cambiarEstado(
    String id,
    EstadoViaje nuevo,
    DateTime telefonoAt,
  ) async {
    llamadas.add(nuevo);
    if (demoraGet != null) await Future<void>.delayed(demoraGet!);
    final ref = db.collection('viajes').doc(id);
    await ref.update({'estado': nuevo.name});
    await ref.collection('eventos').add({
      'estado': nuevo.name,
      'telefonoAt': Timestamp.fromDate(telefonoAt),
    });
    if (nuncaCompleta) return Completer<void>().future;
    if (demora != null) await Future<void>.delayed(demora!);
  }
}

/// Repo que ni escribe ni completa.
class RepoColgado extends ViajesRepo {
  RepoColgado(super.db, super.auth);
  @override
  Future<void> cambiarEstado(String id, EstadoViaje n, DateTime t) =>
      Completer<void>().future;
}

class Lanzamientos implements Lanzador {
  final urls = <String>[];
  @override
  Future<bool> abrir(Uri url) async {
    urls.add(url.toString());
    return true;
  }
}

class Prueba {
  Prueba({
    EstadoViaje estado = EstadoViaje.asignado,
    Map<String, dynamic> Function(Map<String, dynamic>)? ajusta,
    Duration? demora,
    Duration? demoraGet,
    bool nuncaCompleta = false,
    this.sinConexion,
  }) : e = Entorno(sesionDe(Rol.conductor)) {
    var doc = viajeDoc(e.sesionActual.uid, estado, programado);
    if (ajusta != null) doc = ajusta(doc);
    e.db.collection('viajes').doc('v1').set(doc);
    repo = RepoEspia(
      e.db,
      e.auth,
      demora: demora,
      demoraGet: demoraGet,
      nuncaCompleta: nuncaCompleta,
    );
  }
  final Entorno e;
  late final RepoEspia repo;
  final lanzador = Lanzamientos();
  final bool? sinConexion;

  Future<void> evento(EstadoViaje est, DateTime at) =>
      e.db.collection('viajes').doc('v1').collection('eventos').add({
        'estado': est.name,
        'telefonoAt': Timestamp.fromDate(at),
      });

  List<Override> sobrescrituras(ViajesRepo r) => [
    ...e.overrides,
    viajesRepoProvider.overrideWithValue(r),
    lanzadorProvider.overrideWithValue(lanzador),
    ahoraProvider.overrideWithValue(() => reloj),
    esperaAckProvider.overrideWithValue(const Duration(seconds: 2)),
    if (sinConexion != null)
      sinConexionProvider.overrideWith((ref, id) => Stream.value(sinConexion!)),
  ];

  Future<void> abrir(WidgetTester t, [ViajesRepo? r]) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: sobrescrituras(r ?? repo),
        child: const MaterialApp(home: ViajePage(viajeId: 'v1')),
      ),
    );
    await pasar(t);
  }

  Future<void> pasar(WidgetTester t, [int ms = 100]) async {
    await t.pump();
    await t.pump(Duration(milliseconds: ms));
  }
}

/// Desmonta el árbol (cancela el Timer del cronómetro).
Future<void> cerrar(WidgetTester t) => t.pumpWidget(const SizedBox());

Finder boton(String texto) => find.widgetWithText(FilledButton, texto);

void main() {
  testWidgets('doble toque no duplica el evento', (t) async {
    final p = Prueba(demora: const Duration(milliseconds: 500));
    await p.abrir(t);
    await t.tap(find.text('Voy en camino'));
    await t.tap(find.text('Voy en camino'));
    await t.pump(const Duration(seconds: 1));
    await p.pasar(t);
    expect(p.repo.llamadas, [EstadoViaje.enCamino]);
    await cerrar(t);
  });

  testWidgets('cada estado ofrece las acciones con los textos exactos', (
    t,
  ) async {
    final casos = {
      EstadoViaje.asignado: ['Voy en camino'],
      EstadoViaje.enCamino: ['Llegué'],
      EstadoViaje.enElPunto: ['Inicio del servicio'],
      EstadoViaje.enCurso: ['Parada / espera', 'Fin del servicio'],
      EstadoViaje.enEspera: ['Reanudar', 'Fin del servicio'],
    };
    for (final c in casos.entries) {
      final p = Prueba(estado: c.key);
      await p.abrir(t);
      for (final texto in c.value) {
        expect(boton(texto), findsOneWidget, reason: '${c.key} $texto');
        // Diseño al sol: botones de al menos 64 dp de alto.
        expect(t.getSize(boton(texto)).height, greaterThanOrEqualTo(64));
      }
      // Ningún texto propio por debajo de 20 sp.
      for (final w in t.widgetList<Text>(find.byType(Text))) {
        expect(w.style?.fontSize ?? 20, greaterThanOrEqualTo(20));
      }
      await cerrar(t);
    }
  });

  testWidgets('en enCurso no aparece Reanudar y en enEspera sí', (t) async {
    final p = Prueba(estado: EstadoViaje.enCurso);
    await p.abrir(t);
    expect(find.text('Reanudar'), findsNothing);
    await cerrar(t);
    final q = Prueba(estado: EstadoViaje.enEspera);
    await q.abrir(t);
    expect(find.text('Reanudar'), findsOneWidget);
    expect(find.text('Parada / espera'), findsNothing);
    await cerrar(t);
  });

  testWidgets('el cronómetro se reconstruye al reabrir', (t) async {
    final p = Prueba(estado: EstadoViaje.enCurso);
    await p.evento(EstadoViaje.enCurso, programado); // 10:00; reloj 11:05
    await p.abrir(t);
    expect(find.text('1:05:00'), findsOneWidget);
    await cerrar(t);
    // «Reabrir»: otra instancia, mismo resultado, porque sale de los eventos.
    await p.abrir(t);
    expect(find.text('1:05:00'), findsOneWidget);
    await cerrar(t);
  });

  testWidgets('Fin del servicio pide confirmación', (t) async {
    final p = Prueba(estado: EstadoViaje.enCurso);
    await p.evento(EstadoViaje.enCurso, programado);
    await p.abrir(t);
    await t.tap(find.text('Fin del servicio'));
    await p.pasar(t);
    expect(find.text('¿Terminar el servicio?'), findsOneWidget);
    expect(p.repo.llamadas, isEmpty);
    await t.tap(find.text('Cancelar'));
    await p.pasar(t);
    expect(p.repo.llamadas, isEmpty);
    await t.tap(find.text('Fin del servicio'));
    await p.pasar(t);
    await t.tap(find.text('Terminar'));
    await p.pasar(t, 500);
    expect(p.repo.llamadas, [EstadoViaje.finalizado]);
    await cerrar(t);
  });

  testWidgets(
    'sin señal (cambiarEstado nunca completa): aparece la siguiente acción '
    'y no escapa ningún TimeoutException',
    (t) async {
      final p = Prueba(nuncaCompleta: true);
      await p.abrir(t);
      await t.tap(find.text('Voy en camino'));
      await p.pasar(t);
      // La marca ya está en la caché local: la siguiente acción está lista.
      expect(boton('Llegué'), findsOneWidget);
      expect(t.widget<FilledButton>(boton('Llegué')).onPressed, isNotNull);
      await t.tap(find.text('Llegué'));
      await p.pasar(t);
      expect(boton('Inicio del servicio'), findsOneWidget);
      expect(p.repo.llamadas, [EstadoViaje.enCamino, EstadoViaje.enElPunto]);
      // Vence la espera del ack (2 s en la prueba): nada explota.
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 3));
      expect(t.takeException(), isNull);
      await cerrar(t);
    },
  );

  testWidgets(
    'get lento (más que el ack): repetir la misma acción tras el plazo no '
    'envía otra llamada ni muestra error',
    (t) async {
      final p = Prueba(demoraGet: const Duration(seconds: 5));
      await p.abrir(t);
      await t.tap(find.text('Voy en camino'));
      await p.pasar(t);
      // Vence el plazo del ack (2 s) con el estado local aún sin cambiar.
      await t.pump(const Duration(seconds: 3));
      expect(boton('Voy en camino'), findsOneWidget);
      expect(
        t.widget<FilledButton>(boton('Voy en camino')).onPressed,
        isNotNull,
      );
      await t.tap(find.text('Voy en camino'));
      await p.pasar(t);
      expect(p.repo.llamadas, [EstadoViaje.enCamino]);
      expect(find.text('No se pudo registrar la marca'), findsNothing);
      // Termina el get: se escribe una sola vez y aparece la siguiente acción.
      await t.pump(const Duration(seconds: 4));
      await p.pasar(t);
      expect(p.repo.llamadas, [EstadoViaje.enCamino]);
      expect(boton('Llegué'), findsOneWidget);
      expect(
        await p.e.db.collection('viajes/v1/eventos').get().then(
          (s) => s.docs.length,
        ),
        1,
      );
      expect(find.text('No se pudo registrar la marca'), findsNothing);
      expect(t.takeException(), isNull);
      await cerrar(t);
    },
  );

  testWidgets(
    'si ni el estado local cambia, el botón se rehabilita tras la espera',
    (t) async {
      final p = Prueba();
      await p.abrir(t, RepoColgado(p.e.db, p.e.auth));
      await t.tap(find.text('Voy en camino'));
      await p.pasar(t);
      expect(t.widget<FilledButton>(boton('Voy en camino')).onPressed, isNull);
      await t.pump(const Duration(seconds: 3));
      expect(
        t.widget<FilledButton>(boton('Voy en camino')).onPressed,
        isNotNull,
      );
      expect(t.takeException(), isNull);
      await cerrar(t);
    },
  );

  testWidgets('muestra la franja Sin conexión con el texto exacto', (t) async {
    final p = Prueba(sinConexion: true);
    await p.abrir(t);
    expect(
      find.text(
        'Sin conexión: tus marcas se guardan y se envían al volver la señal',
      ),
      findsOneWidget,
    );
    await cerrar(t);
    final q = Prueba(sinConexion: false);
    await q.abrir(t);
    expect(find.textContaining('Sin conexión'), findsNothing);
    await cerrar(t);
  });

  group('resumen', () {
    final casos =
        (jsonDecode(File('../../compartido/casos_cobro.json').readAsStringSync())
                as List)
            .cast<Map<String, dynamic>>();
    final entrada =
        casos.firstWhere((c) => c['nombre'] == 'minuto_empezado')['entrada']
            as Map<String, dynamic>;
    final eventos = [
      for (final m in entrada['eventos'] as List)
        EventoViaje(
          estado: EstadoViaje.values.byName(m['estado'] as String),
          telefonoAt: DateTime.parse(m['telefonoAt'] as String),
          servidorAt: DateTime.parse(m['servidorAt'] as String),
        ),
    ];

    testWidgets('el resumen muestra el total estimado de 124.000', (t) async {
      final p = Prueba(
        estado: EstadoViaje.finalizado,
        ajusta: (d) => {
          ...d,
          'servicio': 'nights',
          'tarifaFija': null,
          'tarifa': const TarifaViaje(
            valorHora: 60000,
            valorMinutoExtra: 1000,
            minutosPactados: 120,
          ).toMap(),
        },
      );
      for (final ev in eventos) {
        await p.evento(ev.estado, ev.telefonoAt);
      }
      await p.abrir(t);
      expect(find.text(r'$ 124.000'), findsWidgets);
      expect(find.text('Total a cobrar'), findsOneWidget);
      expect(find.text('Minutos extra'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('2 h'), findsOneWidget);
      expect(find.text('2:03:20'), findsNWidgets(2)); // cronómetro y resumen
      expect(
        find.text('Valor estimado; el definitivo lo confirma la oficina'),
        findsOneWidget,
      );
      await cerrar(t);
    });

    testWidgets('en Airports muestra la tarifa fija sin minutos extra', (
      t,
    ) async {
      final v = Viaje(
        id: 'v1',
        universidadId: 'u1',
        servicio: Servicio.airports,
        tipo: TipoViaje.aPedido,
        fecha: '2026-12-14',
        programadoPara: programado,
        origen: const Lugar(texto: 'A', lat: 4.6, lng: -74.0),
        destino: const Lugar(texto: 'B', lat: 4.7, lng: -74.1),
        estado: EstadoViaje.finalizado,
        tarifaFija: 70000,
        estudiantes: const [EstudianteEnViaje(id: 'e1', nombre: 'Ana')],
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ResumenCobro(viaje: v, eventos: eventos)),
        ),
      );
      expect(find.text('Tarifa fija'), findsOneWidget);
      expect(find.text(r'$ 70.000'), findsNWidgets(2));
      expect(find.text('Minutos extra'), findsNothing);
      expect(find.text('Tiempo pactado'), findsNothing);
      expect(find.text('Total a cobrar'), findsOneWidget);
    });
  });

  group('contacto y rutas', () {
    Map<String, dynamic> conEstudiante(Map<String, dynamic> d) => {
      ...d,
      'estudiantes': [
        const EstudianteEnViaje(
          id: 'e1',
          nombre: 'Ana',
          telefono: '300 123 4567',
        ).toMap(),
      ],
    };

    testWidgets('Llamar, WhatsApp, Google Maps y Waze abren las URL exactas', (
      t,
    ) async {
      final p = Prueba(ajusta: conEstudiante);
      await p.abrir(t);
      await t.ensureVisible(find.text('Llamar'));
      await t.tap(find.text('Llamar'));
      await t.tap(find.text('WhatsApp'));
      await t.ensureVisible(find.text('Google Maps'));
      await t.tap(find.text('Google Maps'));
      await t.tap(find.text('Waze'));
      await p.pasar(t);
      expect(p.lanzador.urls, [
        'tel:3001234567',
        'https://wa.me/573001234567',
        'https://www.google.com/maps/dir/?api=1&destination=4.6,-74.0',
        'https://waze.com/ul?ll=4.6,-74.0&navigate=yes',
      ]);
      await cerrar(t);
    });

    test('WhatsApp no duplica el 57', () {
      expect(
        urlWhatsApp('+57 300 123 4567').toString(),
        'https://wa.me/573001234567',
      );
      expect(
        urlWhatsApp('573001234567').toString(),
        'https://wa.me/573001234567',
      );
      expect(urlWhatsApp('3001234567').toString(), 'https://wa.me/573001234567');
    });

    testWidgets('en curso la navegación va al destino', (t) async {
      final p = Prueba(estado: EstadoViaje.enCurso);
      await p.abrir(t);
      await t.tap(find.text('Waze'));
      await p.pasar(t);
      expect(p.lanzador.urls, [
        'https://waze.com/ul?ll=4.7,-74.1&navigate=yes',
      ]);
      await cerrar(t);
    });
  });
}
