import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

import 'cronometro.dart';

/// Datos para el cálculo local del cobro (misma función que usa el servidor).
ViajeParaCobro paraCobro(Viaje v, List<EventoViaje> eventos) => ViajeParaCobro(
  servicio: v.servicio,
  fecha: v.fecha,
  valorHora: v.tarifa?.valorHora,
  valorMinutoExtra: v.tarifa?.valorMinutoExtra,
  minutosPactados: v.tarifa?.minutosPactados,
  tarifaFija: v.tarifaFija,
  eventos: eventos,
  estudiantes: v.estudiantes,
);

String _pactado(int minutos) {
  final h = minutos ~/ 60;
  final m = minutos % 60;
  if (m == 0) return '$h h';
  if (h == 0) return '$m min';
  return '$h h $m min';
}

/// Resumen al finalizar, calculado con los eventos locales (incluye los
/// pendientes de enviar).
class ResumenCobro extends StatelessWidget {
  const ResumenCobro({super.key, required this.viaje, required this.eventos});
  final Viaje viaje;
  final List<EventoViaje> eventos;

  @override
  Widget build(BuildContext context) {
    ResultadoCobro? r;
    try {
      r = calcularCobro(paraCobro(viaje, eventos));
    } catch (_) {
      r = null;
    }
    if (r == null) {
      return const Text(
        'Calculando el resumen…',
        style: TextStyle(fontSize: 20),
      );
    }
    final nights = viaje.servicio == Servicio.nights;
    Widget fila(String k, String v, {bool grande = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              k,
              style: TextStyle(fontSize: grande ? 24 : 20),
            ),
          ),
          Text(
            v,
            style: TextStyle(
              fontSize: grande ? 32 : 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Resumen del viaje',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            fila(
              'Tiempo total',
              formatoDuracion(Duration(seconds: r.segundosServicio)),
            ),
            if (nights) ...[
              fila(
                'Tiempo pactado',
                _pactado(viaje.tarifa?.minutosPactados ?? 0),
              ),
              fila('Minutos extra', '${r.minutosExtra}'),
            ] else
              fila('Tarifa fija', formatoPesos(r.totalViaje)),
            const Divider(),
            fila('Total a cobrar', formatoPesos(r.totalViaje), grande: true),
            const SizedBox(height: 8),
            const Text(
              'Valor estimado; el definitivo lo confirma la oficina',
              style: TextStyle(fontSize: 20, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }
}
