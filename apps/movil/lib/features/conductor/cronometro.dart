import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Reloj de la app; las pruebas lo sustituyen.
final ahoraProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Tiempo de servicio: del primer `enCurso` hasta `finalizado` o [ahora].
/// Incluye las esperas. Se calcula siempre desde los eventos (`telefonoAt`),
/// nunca desde un contador en memoria.
Duration tiempoTranscurrido(List<EventoViaje> eventos, DateTime ahora) {
  final ordenados = [...eventos]
    ..sort((a, b) => a.telefonoAt.compareTo(b.telefonoAt));
  EventoViaje? inicio;
  for (final e in ordenados) {
    if (e.estado == EstadoViaje.enCurso) {
      inicio = e;
      break;
    }
  }
  if (inicio == null) return Duration.zero;
  DateTime fin = ahora;
  for (final e in ordenados) {
    if (e.estado == EstadoViaje.finalizado &&
        !e.telefonoAt.isBefore(inicio.telefonoAt)) {
      fin = e.telefonoAt;
      break;
    }
  }
  final d = fin.difference(inicio.telefonoAt);
  return d.isNegative ? Duration.zero : d;
}

/// `h:mm:ss`.
String formatoDuracion(Duration d) {
  final s = d.inSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final seg = s % 60;
  return '$h:${m.toString().padLeft(2, '0')}:${seg.toString().padLeft(2, '0')}';
}

/// Cronómetro del servicio. Reconstruye el valor de [eventos] en cada tic.
class Cronometro extends ConsumerStatefulWidget {
  const Cronometro({super.key, required this.eventos});
  final List<EventoViaje> eventos;

  @override
  ConsumerState<Cronometro> createState() => _CronometroState();
}

class _CronometroState extends ConsumerState<Cronometro> {
  Timer? _tic;

  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = tiempoTranscurrido(widget.eventos, ref.read(ahoraProvider)());
    return Semantics(
      label: 'Tiempo de servicio',
      child: Text(
        formatoDuracion(d),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 56,
          fontWeight: FontWeight.w900,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
