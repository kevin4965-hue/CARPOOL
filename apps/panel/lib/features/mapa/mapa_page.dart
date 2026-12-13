import 'dart:ui' as ui;

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/tabla.dart';
import 'marcador_conductor.dart';

/// Ubicaciones en vivo de las universidades de la sesión (admin = todas).
final ubicacionesEnVivoProvider = StreamProvider<List<Ubicacion>>((ref) {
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
      (context, marcadores, alTocar) => _mapaGoogle(
        context,
        marcadores,
        alTocar,
        ref.watch(iconoGrisProvider).value,
      ),
);

// Centro por defecto: Bogotá.
const _centroInicial = LatLng(4.65, -74.08);

/// Pin gris (círculo) para «sin señal»; el matiz del pin por defecto no
/// puede ser gris.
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

BitmapDescriptor _icono(IconoMarcador i, BitmapDescriptor? gris) =>
    i.gris
    ? (gris ?? BitmapDescriptor.defaultMarker)
    : BitmapDescriptor.defaultMarkerWithHue(i.matiz!);

Widget _mapaGoogle(
  BuildContext context,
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
          infoWindow: InfoWindow(
            title: m.nombre,
            snippet: '${m.etiquetaEstado} · ${m.hora}',
          ),
          onTap: () => alTocar(m.conductorId),
        ),
    },
  );
}

/// Mapa en vivo de los conductores en turno.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CabeceraPagina(titulo: 'Mapa'),
        Expanded(
          child: Stack(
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
                  left: 16,
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('No hay conductores en turno con ubicación.'),
                    ),
                  ),
                ),
              if (elegido.isNotEmpty)
                Positioned(
                  top: 12,
                  right: 16,
                  width: 340,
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
        ),
      ],
    );
  }
}
