import 'dart:convert';

import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:panel/comun/buscador_direcciones.dart';

void main() {
  test(
    'Places (New): autocompletado sesgado y detalle con cabeceras',
    () async {
      final pedidos = <http.Request>[];
      final cliente = MockClient((r) async {
        pedidos.add(r);
        if (r.url.path.endsWith('places:autocomplete')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'suggestions': [
                  {
                    'placePrediction': {
                      'placeId': 'p1',
                      'text': {'text': 'Calle 1 # 2-3, Bogotá'},
                    },
                  },
                  {'queryPrediction': {}},
                ],
              }),
            ),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'formattedAddress': 'Calle 1 # 2-3, Bogotá',
              'location': {'latitude': 4.61, 'longitude': -74.08},
            }),
          ),
          200,
        );
      });
      final b = BuscadorPlaces(clave: 'k', cliente: cliente);

      final s = await b.sugerencias(
        'calle 1',
        cerca: const Coordenada(lat: 4.6, lng: -74.07),
      );
      expect(s.single.placeId, 'p1');
      expect(pedidos.first.headers['X-Goog-Api-Key'], 'k');
      final cuerpo = jsonDecode(pedidos.first.body) as Map;
      expect(cuerpo['locationBias']['circle']['center']['latitude'], 4.6);

      final l = await b.detalle('p1');
      expect(l.lat, 4.61);
      expect(l.texto, 'Calle 1 # 2-3, Bogotá');
      expect(pedidos.last.headers['X-Goog-FieldMask'], contains('location'));

      // Con menos de 3 letras no se consulta.
      final antes = pedidos.length;
      expect(await b.sugerencias('ca'), isEmpty);
      expect(pedidos.length, antes);
    },
  );
}
