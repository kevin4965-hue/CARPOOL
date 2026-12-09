import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre una URL en otra app (marcador, WhatsApp, mapas). Detrás de una
/// interfaz para que las pruebas comprueben las URL sin plugins.
abstract class Lanzador {
  /// `true` si alguna app aceptó abrir [url].
  Future<bool> abrir(Uri url);
}

class LanzadorReal implements Lanzador {
  const LanzadorReal();

  @override
  Future<bool> abrir(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

final lanzadorProvider = Provider<Lanzador>((ref) => const LanzadorReal());

/// Solo dígitos (quita espacios, guiones, paréntesis y el «+»).
String soloDigitos(String telefono) => telefono.replaceAll(RegExp(r'\D'), '');

/// `tel:` con el número tal como lo tiene el estudiante, sin separadores.
Uri urlLlamar(String telefono) =>
    Uri.parse('tel:${telefono.replaceAll(RegExp(r'[^\d+]'), '')}');

/// `https://wa.me/57{telefono}`. Si el número ya trae el 57 (12 dígitos) no
/// se duplica.
Uri urlWhatsApp(String telefono) {
  final d = soloDigitos(telefono);
  final n = d.startsWith('57') && d.length == 12 ? d : '57$d';
  return Uri.parse('https://wa.me/$n');
}

Uri urlGoogleMaps(double lat, double lng) =>
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

Uri urlWaze(double lat, double lng) =>
    Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');
