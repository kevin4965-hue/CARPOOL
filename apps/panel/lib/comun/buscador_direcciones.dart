import 'dart:convert';

import 'package:carpool_core/carpool_core.dart';
import 'package:http/http.dart' as http;

class Sugerencia {
  const Sugerencia({required this.placeId, required this.texto});
  final String placeId;
  final String texto;
}

/// Autocompletado de direcciones (Places API (New) en producción).
abstract class BuscadorDirecciones {
  /// [cerca] sesga los resultados hacia la ciudad de la universidad.
  Future<List<Sugerencia>> sugerencias(String texto, {Coordenada? cerca});

  Future<Lugar> detalle(String placeId);
}

class BuscadorPlaces implements BuscadorDirecciones {
  BuscadorPlaces({required this.clave, http.Client? cliente})
    : _http = cliente ?? http.Client();

  final String clave;
  final http.Client _http;

  static const _base = 'https://places.googleapis.com/v1';

  Map<String, String> _cabeceras([String? campos]) => {
    'Content-Type': 'application/json',
    'X-Goog-Api-Key': clave,
    if (campos != null) 'X-Goog-FieldMask': campos,
  };

  @override
  Future<List<Sugerencia>> sugerencias(
    String texto, {
    Coordenada? cerca,
  }) async {
    if (texto.trim().length < 3) return const [];
    final r = await _http.post(
      Uri.parse('$_base/places:autocomplete'),
      headers: _cabeceras(),
      body: jsonEncode({
        'input': texto,
        'languageCode': 'es',
        'includedRegionCodes': ['co'],
        if (cerca != null)
          'locationBias': {
            'circle': {
              'center': {'latitude': cerca.lat, 'longitude': cerca.lng},
              'radius': 30000.0,
            },
          },
      }),
    );
    if (r.statusCode != 200) {
      throw Exception('Places autocomplete: ${r.statusCode}');
    }
    final datos = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final s in (datos['suggestions'] as List? ?? const []))
        if ((s as Map)['placePrediction'] != null)
          Sugerencia(
            placeId: s['placePrediction']['placeId'] as String,
            texto: s['placePrediction']['text']['text'] as String,
          ),
    ];
  }

  @override
  Future<Lugar> detalle(String placeId) async {
    final r = await _http.get(
      Uri.parse(
        '$_base/places/${Uri.encodeComponent(placeId)}?languageCode=es',
      ),
      headers: _cabeceras('displayName,formattedAddress,location'),
    );
    if (r.statusCode != 200) throw Exception('Places detalle: ${r.statusCode}');
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final nombre = (d['displayName'] as Map?)?['text'] as String?;
    final direccion = d['formattedAddress'] as String? ?? '';
    return Lugar(
      texto: nombre != null && !direccion.startsWith(nombre)
          ? '$nombre, $direccion'
          : direccion,
      lat: (d['location']['latitude'] as num).toDouble(),
      lng: (d['location']['longitude'] as num).toDouble(),
    );
  }
}

/// Para pruebas: nunca llama a Google.
class BuscadorFalso implements BuscadorDirecciones {
  BuscadorFalso(this.lugares);

  /// `placeId` -> lugar.
  final Map<String, Lugar> lugares;

  @override
  Future<List<Sugerencia>> sugerencias(
    String texto, {
    Coordenada? cerca,
  }) async => [
    for (final e in lugares.entries)
      if (e.value.texto.toLowerCase().contains(texto.toLowerCase()))
        Sugerencia(placeId: e.key, texto: e.value.texto),
  ];

  @override
  Future<Lugar> detalle(String placeId) async => lugares[placeId]!;
}
