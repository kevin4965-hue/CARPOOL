import 'package:cloud_functions/cloud_functions.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

class _Llamable implements HttpsCallable {
  _Llamable(this.nombre, this.llamadas);
  final String nombre;
  final List<(String, Object?)> llamadas;

  @override
  Future<HttpsCallableResult<T>> call<T>([Object? parametros]) async {
    llamadas.add((nombre, parametros));
    return _Resultado<T>(null as T);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Resultado<T> implements HttpsCallableResult<T> {
  _Resultado(this.data);
  @override
  final T data;
}

class _Funciones implements FirebaseFunctions {
  final llamadas = <(String, Object?)>[];

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _Llamable(name, llamadas);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('cambiarUniversidades llama a la callable con uid y lista', () async {
    final f = _Funciones();
    final repo = UsuariosRepo(FakeFirebaseFirestore(), MockFirebaseAuth(),
        functions: f);
    await repo.cambiarUniversidades('u9', ['a', 'b']);
    expect(f.llamadas, hasLength(1));
    expect(f.llamadas.single.$1, 'cambiarUniversidades');
    expect(f.llamadas.single.$2, {
      'uid': 'u9',
      'universidades': ['a', 'b'],
    });
  });
}
