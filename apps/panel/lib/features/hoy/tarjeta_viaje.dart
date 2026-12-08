import 'package:carpool_core/carpool_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/horas.dart';

/// Estados en los que aún se puede asignar o reasignar.
bool seAsigna(Viaje v) =>
    v.estado == EstadoViaje.pendiente || v.estado == EstadoViaje.asignado;

String nombreEstadoViaje(EstadoViaje e) => switch (e) {
  EstadoViaje.pendiente => 'Pendiente',
  EstadoViaje.asignado => 'Asignado',
  EstadoViaje.enCamino => 'En camino',
  EstadoViaje.enElPunto => 'En el punto',
  EstadoViaje.enCurso => 'En curso',
  EstadoViaje.enEspera => 'En espera',
  EstadoViaje.finalizado => 'Finalizado',
  EstadoViaje.cancelado => 'Cancelado',
};

String nombreServicio(Servicio s) => switch (s) {
  Servicio.estudiantes => 'Estudiantes',
  Servicio.nights => 'Nights',
  Servicio.airports => 'Airports',
};

/// Tarjeta de un viaje; roja si [alerta]. Tocarla abre el menú de asignación.
class TarjetaViaje extends StatelessWidget {
  const TarjetaViaje({
    super.key,
    required this.viaje,
    required this.alerta,
    this.alTocar,
    this.ancho,
  });

  final Viaje viaje;
  final bool alerta;
  final VoidCallback? alTocar;
  final double? ancho;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final fondo = alerta ? c.errorContainer : c.secondaryContainer;
    final texto = alerta ? c.onErrorContainer : c.onSecondaryContainer;
    final nombres = viaje.estudiantes.map((e) => e.nombre).join(', ');
    return SizedBox(
      width: ancho,
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: DefaultTextStyle.merge(
              style: t.textTheme.bodySmall!.copyWith(color: texto),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (alerta)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            key: ValueKey('alerta-${viaje.id}'),
                            size: 16,
                            color: c.error,
                          ),
                        ),
                      Text(
                        horaBogota(viaje.programadoPara),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${nombreServicio(viaje.servicio)} · '
                          '${nombreEstadoViaje(viaje.estado)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    nombres.isEmpty ? 'Sin estudiantes' : nombres,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(
                    '${viaje.origen.texto} → ${viaje.destino.texto}',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
