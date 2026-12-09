import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Descarga [contenido] como archivo CSV (UTF-8) con un Blob y un enlace.
void descargarArchivo(String nombre, String contenido) {
  final blob = web.Blob(
    [contenido.toJS].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = nombre;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}
