import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:panel/opciones.dart';

void main() {
  const initJson = {
    'apiKey': 'clave',
    'appId': '1:123:web:abc',
    'messagingSenderId': '123',
    'projectId': 'transporte-u',
    'authDomain': 'transporte-u.firebaseapp.com',
    'storageBucket': 'transporte-u.firebasestorage.app',
  };

  test('sin emulador toma la configuración de Firebase Hosting', () async {
    final pedidas = <Uri>[];
    final o = await opcionesFirebase(
      cliente: MockClient((r) async {
        pedidas.add(r.url);
        return http.Response(jsonEncode(initJson), 200);
      }),
    );
    expect(pedidas.single.path, rutaConfigHosting);
    expect(o.projectId, 'transporte-u');
    expect(o.apiKey, 'clave');
    expect(o.appId, '1:123:web:abc');
    expect(o.authDomain, 'transporte-u.firebaseapp.com');
    expect(o.storageBucket, 'transporte-u.firebasestorage.app');
  });

  test('fuera de Hosting falla con un mensaje claro', () async {
    expect(
      () => opcionesFirebase(
        cliente: MockClient((_) async => http.Response('no', 404)),
      ),
      throwsA(
        isA<StateError>().having((e) => e.message, 'mensaje', contains('Hosting')),
      ),
    );
  });

  test('sin app web registrada (falta appId) falla con un mensaje claro', () {
    expect(
      () => opcionesDesdeInitJson({...initJson}..remove('appId')),
      throwsA(isA<StateError>()),
    );
  });
}
