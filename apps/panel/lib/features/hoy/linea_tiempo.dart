import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/horas.dart';

/// La línea de tiempo cubre de las 5:00 a las 24:00.
const horaInicio = 5;
const horaFin = 24;

/// Tamaño en píxeles de cada tarjeta dentro de la línea de tiempo.
const anchoTarjeta = 170.0;
const altoTarjeta = 72.0;

/// Posición horizontal del viaje (acotada al rango 5:00–24:00).
double izquierdaDe(Viaje v, double anchoHora) {
  final min = minutosDelDiaBogota(v.programadoPara) - horaInicio * 60;
  final max = (horaFin - horaInicio) * 60;
  return (min.clamp(0, max) / 60) * anchoHora;
}

/// Reparte los viajes en carriles para que no se encimen: devuelve, por
/// viaje, su carril (0, 1, …).
Map<String, int> asignarCarriles(List<Viaje> viajes, double anchoHora) {
  final ordenados = [...viajes]
    ..sort((a, b) => a.programadoPara.compareTo(b.programadoPara));
  final finCarril = <double>[];
  final salida = <String, int>{};
  for (final v in ordenados) {
    final x = izquierdaDe(v, anchoHora);
    var i = finCarril.indexWhere((fin) => fin <= x);
    if (i < 0) {
      finCarril.add(0);
      i = finCarril.length - 1;
    }
    finCarril[i] = x + anchoTarjeta + 4;
    salida[v.id] = i;
  }
  return salida;
}

/// Encabezado con las horas 05:00 … 23:00.
class EncabezadoHoras extends StatelessWidget {
  const EncabezadoHoras({super.key, required this.anchoHora});
  final double anchoHora;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(context).textTheme.labelSmall;
    return SizedBox(
      width: anchoHora * (horaFin - horaInicio) + anchoTarjeta,
      height: 20,
      child: Row(
        children: [
          for (var h = horaInicio; h < horaFin; h++)
            SizedBox(
              width: anchoHora,
              child: Text('${h.toString().padLeft(2, '0')}:00', style: estilo),
            ),
        ],
      ),
    );
  }
}

/// Los viajes de un conductor sobre la línea de tiempo.
class LineaTiempo extends StatelessWidget {
  const LineaTiempo({
    super.key,
    required this.viajes,
    required this.anchoHora,
    required this.construir,
  });

  final List<Viaje> viajes;
  final double anchoHora;
  final Widget Function(Viaje) construir;

  static double alto(int carriles) =>
      (carriles < 1 ? 1 : carriles) * (altoTarjeta + 4) + 4;

  @override
  Widget build(BuildContext context) {
    final carriles = asignarCarriles(viajes, anchoHora);
    final n = carriles.values.fold<int>(0, (m, c) => c + 1 > m ? c + 1 : m);
    final lineas = Theme.of(context).dividerColor;
    return SizedBox(
      width: anchoHora * (horaFin - horaInicio) + anchoTarjeta,
      height: alto(n),
      child: Stack(
        children: [
          for (var h = 0; h <= horaFin - horaInicio; h++)
            Positioned(
              left: h * anchoHora,
              top: 0,
              bottom: 0,
              child: VerticalDivider(width: 1, color: lineas),
            ),
          for (final v in viajes)
            Positioned(
              left: izquierdaDe(v, anchoHora),
              top: 4 + carriles[v.id]! * (altoTarjeta + 4),
              width: anchoTarjeta,
              height: altoTarjeta,
              child: construir(v),
            ),
        ],
      ),
    );
  }
}
