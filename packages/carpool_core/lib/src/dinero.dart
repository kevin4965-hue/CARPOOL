/// Pesos colombianos enteros: `62400` -> `$ 62.400`.
String formatoPesos(int pesos) {
  final digitos = pesos.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) b.write('.');
    b.write(digitos[i]);
  }
  return '${pesos < 0 ? '-' : ''}\$ $b';
}
