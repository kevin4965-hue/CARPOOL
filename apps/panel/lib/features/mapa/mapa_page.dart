import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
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

final constructorMapaProvider = Provider<ConstructorMapa>((_) => _mapaGoogle);

// Centro por defecto: Bogotá.
const _centroInicial = LatLng(4.65, -74.08);

double _matiz(Color c) => HSVColor.fromColor(c).hue;

Widget _mapaGoogle(
  BuildContext context,
  List<MarcadorModelo> marcadores,
  void Function(String) alTocar,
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
          icon: BitmapDescriptor.defaultMarkerWithHue(_matiz(m.color)),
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
    final ahora = ref.watch(ahoraProvider)();
    final fecha = fechaBogota(ahora);
    final conductores =
        ref.watch(conductoresProvider).value ?? const <Conductor>[];
    final ubicaciones =
        ref.watch(ubicacionesEnVivoProvider).value ?? const <Ubicacion>[];
    final viajes =
        ref.watch(viajesDelDiaProvider(fecha)).value ?? const <Viaje>[];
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
