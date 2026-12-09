import 'dart:ui' as ui;

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../conductor/cronometro.dart' show ahoraProvider;
import 'agenda_page.dart'
    show conductoresProvider, nombreEstadoViaje, viajesDelDiaProvider;

/// Ubicaciones en vivo de las universidades de la sesión (admin = todas).
final ubicacionesEnVivoProvider = StreamProvider.autoDispose<List<Ubicacion>>((
  ref,
) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Ubicacion>[]);
  return ref.watch(ubicacionesRepoProvider).enVivo(s.filtroUniversidades);
});

/// Construye el mapa a partir de los marcadores. Se sobreescribe en pruebas
/// para no instanciar el mapa de la plataforma.
typedef ConstructorMapa =
    Widget Function(
      BuildContext context,
      List<MarcadorModelo> marcadores,
      void Function(String conductorId) alTocar,
    );

final constructorMapaProvider = Provider<ConstructorMapa>(
  (ref) =>
      (context, marcadores, alTocar) =>
          _mapaGoogle(marcadores, alTocar, ref.watch(iconoGrisProvider).value),
);

// Centro por defecto: Bogotá.
const _centroInicial = LatLng(4.65, -74.08);

/// Pin gris (círculo) para «sin señal» y «fuera de turno»; el matiz del pin
/// por defecto no puede ser gris.
final iconoGrisProvider = FutureProvider<BitmapDescriptor>((_) async {
  const lado = 40.0;
  final grabador = ui.PictureRecorder();
  final lienzo = Canvas(grabador);
  lienzo.drawCircle(
    const Offset(lado / 2, lado / 2),
    lado / 2 - 2,
    Paint()..color = colorSinSenal,
  );
  lienzo.drawCircle(
    const Offset(lado / 2, lado / 2),
    lado / 2 - 2,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );
  final imagen = await grabador.endRecording().toImage(40, 40);
  final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
  final Uint8List bytes = datos!.buffer.asUint8List();
  return BitmapDescriptor.bytes(bytes, width: 24, height: 24);
});

BitmapDescriptor _icono(IconoMarcador i, BitmapDescriptor? gris) => i.gris
    ? (gris ?? BitmapDescriptor.defaultMarker)
    : BitmapDescriptor.defaultMarkerWithHue(i.matiz!);

Widget _mapaGoogle(
  List<MarcadorModelo> marcadores,
  void Function(String) alTocar,
  BitmapDescriptor? gris,
) {
  return GoogleMap(
    initialCameraPosition: const CameraPosition(
      target: _centroInicial,
      zoom: 11,
    ),
    markers: {
      for (final m in marcadores)
        Marker(
          markerId: MarkerId(m.conductorId),
          position: LatLng(m.lat, m.lng),
          icon: _icono(iconoDe(m), gris),
          onTap: () => alTocar(m.conductorId),
        ),
    },
  );
}

/// Mapa en vivo de los conductores en turno, con el mismo color por estado
/// que el panel.
class MapaPage extends ConsumerStatefulWidget {
  const MapaPage({super.key});

  @override
  ConsumerState<MapaPage> createState() => _MapaPageState();
}

class _MapaPageState extends ConsumerState<MapaPage> {
  String? _seleccionado;

  @override
  Widget build(BuildContext context) {
    // El pulso recalcula «sin señal» aunque no llegue ningún snapshot.
    ref.watch(pulsoProvider);
    final ahora = ref.watch(ahoraProvider)();
    final fecha = fechaBogota(ahora);
    final conductores =
        ref.watch(conductoresProvider).value ?? const <Conductor>[];
    final ubicaciones =
        ref.watch(ubicacionesEnVivoProvider).value ?? const <Ubicacion>[];
    final viajes = conEnMarchaDeAyer(
      ref.watch(viajesDelDiaProvider(fecha)).value ?? const <Viaje>[],
      ref.watch(viajesDelDiaProvider(sumarDias(fecha, -1))).value ??
          const <Viaje>[],
    );
    final marcadores = marcadoresDe(
      conductores: conductores,
      ubicaciones: ubicaciones,
      viajesDeHoy: viajes,
      ahora: ahora,
    );
    final elegido = [
      for (final m in marcadores)
        if (m.conductorId == _seleccionado) m,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa')),
      body: Stack(
        children: [
          Positioned.fill(
            child: ref.watch(constructorMapaProvider)(
              context,
              marcadores,
              (id) => setState(() => _seleccionado = id),
            ),
          ),
          if (marcadores.isEmpty)
            const Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No hay conductores en turno con ubicación.'),
                ),
              ),
            ),
          if (elegido.isNotEmpty)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: FichaConductor(
                marcador: elegido.first,
                viajes: [
                  for (final v in viajes)
                    if (v.conductorId == elegido.first.conductorId) v,
                ],
                alCerrar: () => setState(() => _seleccionado = null),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ficha del conductor: estado, hora de la última posición, viaje actual y
/// siguiente.
class FichaConductor extends StatelessWidget {
  const FichaConductor({
    super.key,
    required this.marcador,
    required this.viajes,
    this.alCerrar,
  });

  final MarcadorModelo marcador;
  final List<Viaje> viajes;
  final VoidCallback? alCerrar;

  Widget _fila(String titulo, Viaje? v) {
    final texto = v == null
        ? 'Ninguno'
        : '${horaBogota(v.programadoPara)} · ${v.origen.texto} → '
              '${v.destino.texto} (${nombreEstadoViaje(v.estado)})';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$titulo: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: texto),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      key: ValueKey('ficha-${marcador.conductorId}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, size: 14, color: marcador.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(marcador.nombre, style: t.textTheme.titleMedium),
                ),
                if (alCerrar != null)
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: alCerrar,
                  ),
              ],
            ),
            Text(marcador.etiquetaEstado),
            Text('Última posición: ${marcador.hora}'),
            _fila('Viaje actual', viajeActualDe(viajes)),
            _fila('Siguiente', viajeSiguienteDe(viajes)),
          ],
        ),
      ),
    );
  }
}
