import 'package:flutter_test/flutter_test.dart';
import 'package:movil/opciones.dart';

void main() {
  test('sin emulador usa la configuración nativa (opciones null)', () {
    expect(usarEmulador, isFalse);
    expect(opcionesFirebase(), isNull);
  });
}
