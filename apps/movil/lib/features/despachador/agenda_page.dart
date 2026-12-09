import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../acceso/cerrar_sesion.dart';
import '../conductor/cronometro.dart' show ahoraProvider;

/// Tiempo máximo que se espera la confirmación del servidor al asignar. Sin
/// red la escritura queda encolada (y se envía al volver la señal) pero no
/// debe dejar la pantalla esperando.
final esperaAsignarProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 4),
);

/// Viajes de la fecha "yyyy-MM-dd" (universidades de la sesión; admin = todas).
final viajesDelDiaProvider = StreamProvider.autoDispose
    .family<List<Viaje>, String>((ref, fecha) {
      final s = ref.watch(sesionProvider).value;
      if (s == null) return Stream.value(const <Viaje>[]);
      return ref
          .watch(viajesRepoProvider)
          .delDia(fecha, s.filtroUniversidades);
    });

final conductoresProvider = StreamProvider.autoDispose<List<Conductor>>((ref) {
  final s = ref.watch(sesionProvider).value;
  if (s == null) return Stream.value(const <Conductor>[]);
  return ref.watch(conductoresRepoProvider).lista(s.filtroUniversidades);
});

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

/// «Sin asignar» primero; dentro de cada grupo, por hora. Excluye cancelados.
List<Viaje> ordenarAgenda(List<Viaje> viajes) {
  final lista = [
    for (final v in viajes)
      if (v.estado != EstadoViaje.cancelado) v,
  ];
  lista.sort((a, b) {
    final sa = a.conductorId == null ? 0 : 1;
    final sb = b.conductorId == null ? 0 : 1;
    if (sa != sb) return sa - sb;
    return a.programadoPara.compareTo(b.programadoPara);
  });
  return lista;
}

/// Agenda de hoy del despachador. [viajeAbierto] abre la ficha de ese viaje
/// (al tocar una notificación).
class AgendaPage extends ConsumerStatefulWidget {
  const AgendaPage({super.key, this.viajeAbierto, this.solicitud});
  final String? viajeAbierto;

  /// Identificador único de cada apertura: repetir la misma notificación
  /// cambia la ruta y vuelve a abrir la ficha.
  final String? solicitud;

  @override
  ConsumerState<AgendaPage> createState() => _AgendaPageState();
}

/// Plazo para dar por inexistente un viaje pedido por notificación. El primer
/// snapshot de Firestore puede venir de la caché local sin el viaje; se
/// vuelve a comprobar con cada snapshot y solo pasado este plazo (tiempo
/// acotado, en lugar de leer `isFromCache`) se avisa «no está en la agenda».
final esperaViajeProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 6),
);

class _AgendaPageState extends ConsumerState<AgendaPage> {
  /// Solicitud (`id|nonce`) ya atendida (ficha abierta o aviso mostrado).
  String? _atendida;
  Timer? _plazo;
  String? _plazoDe;

  /// Viaje cuya ficha está abierta ahora (evita apilar otra hoja).
  String? _fichaAbiertaDe;

  @override
  void dispose() {
    _plazo?.cancel();
    super.dispose();
  }

  void _abrirFichaPedida(List<Viaje> viajes, List<Conductor> conductores) {
    final id = widget.viajeAbierto;
    if (id == null) return;
    final clave = '$id|${widget.solicitud}';
    if (clave == _atendida) return;
    Viaje? viaje;
    for (final v in viajes) {
      if (v.id == id) viaje = v;
    }
    if (viaje != null) {
      _plazo?.cancel();
      _plazoDe = null;
      _atendida = clave;
      if (_fichaAbiertaDe == id) return;
      final encontrado = viaje;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _fichaAbiertaDe != id) {
          _abrirFicha(encontrado, conductores);
        }
      });
      return;
    }
    // Aún no está: se reintenta con cada snapshot hasta que venza el plazo.
    if (_plazoDe == clave) return;
    _plazo?.cancel();
    _plazoDe = clave;
    _plazo = Timer(ref.read(esperaViajeProvider), () {
      if (!mounted || _atendida == clave) return;
      _atendida = clave;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El viaje no está en la agenda de hoy')),
      );
    });
  }

  Future<void> _abrirFicha(Viaje v, List<Conductor> conductores) async {
    final mensajes = ScaffoldMessenger.of(context);
    _fichaAbiertaDe = v.id;
    final ({Conductor? conductor})? r;
    try {
      r = await showModalBottomSheet<({Conductor? conductor})>(
        context: context,
        isScrollControlled: true,
        builder: (_) => FichaViaje(viaje: v, conductores: conductores),
      );
    } finally {
      _fichaAbiertaDe = null;
    }
    if (r == null) return;
    await _asignar(mensajes, v, r.conductor);
  }

  Future<void> _asignar(
    ScaffoldMessengerState mensajes,
    Viaje v,
    Conductor? c,
  ) async {
    final espera = ref.read(esperaAsignarProvider);
    try {
      await ref
          .read(viajesRepoProvider)
          .asignar(v.id, c?.id, c?.nombre)
          .timeout(espera);
    } on TimeoutException {
      mensajes.showSnackBar(
        const SnackBar(
          content: Text(
            'Sin conexión: la asignación se enviará al volver la señal',
          ),
        ),
      );
    } catch (e) {
      mensajes.showSnackBar(
        SnackBar(content: Text('No se pudo asignar el viaje: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // El pulso refresca las alertas y pasa al día nuevo a medianoche.
    ref.watch(pulsoProvider);
    final ahora = ref.watch(ahoraProvider)();
    final fecha = fechaBogota(ahora);
    final async = ref.watch(viajesDelDiaProvider(fecha));
    // También los de ayer que siguen en marcha (Nights que cruzan la
    // medianoche).
    final deHoy = conEnMarchaDeAyer(
      async.value ?? const <Viaje>[],
      ref.watch(viajesDelDiaProvider(sumarDias(fecha, -1))).value ??
          const <Viaje>[],
    );
    final conductores = [
      for (final c
          in ref.watch(conductoresProvider).value ?? const <Conductor>[])
        if (c.activo) c,
    ];
    final viajes = ordenarAgenda(deHoy);
    if (async.hasValue) {
      _abrirFichaPedida(deHoy, conductores);
    }
    final sinAsignar = viajes.where((v) => v.conductorId == null).toList();
    final asignados = viajes.where((v) => v.conductorId != null).toList();
    Widget tarjeta(Viaje v) => TarjetaViaje(
      key: ValueKey('tarjeta-${v.id}'),
      viaje: v,
      alerta: enAlerta(v, ahora),
      alTocar: () => _abrirFicha(v, conductores),
    );
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Hoy · $fecha'),
        actions: [
          IconButton(
            tooltip: 'Mapa',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => context.push('/despachador/mapa'),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => cerrarSesion(ref),
          ),
        ],
      ),
      body: async.hasError && !async.hasValue
          ? const Center(child: Text('No se pudo cargar la agenda'))
          : !async.hasValue
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  'Sin asignar (${sinAsignar.length})',
                  key: const ValueKey('titulo-sin-asignar'),
                  style: t.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (sinAsignar.isEmpty)
                  const Text('Todos los viajes tienen conductor'),
                for (final v in sinAsignar) tarjeta(v),
                const SizedBox(height: 16),
                Text(
                  'Asignados (${asignados.length})',
                  style: t.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (asignados.isEmpty) const Text('Aún no hay viajes asignados'),
                for (final v in asignados) tarjeta(v),
              ],
            ),
    );
  }
}

/// Tarjeta de un viaje; roja si [alerta].
class TarjetaViaje extends StatelessWidget {
  const TarjetaViaje({
    super.key,
    required this.viaje,
    required this.alerta,
    this.alTocar,
  });

  final Viaje viaje;
  final bool alerta;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final texto = alerta ? c.onErrorContainer : c.onSecondaryContainer;
    final nombres = viaje.estudiantes.map((e) => e.nombre).join(', ');
    return Card(
      color: alerta ? c.errorContainer : c.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: texto),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (alerta)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          key: ValueKey('alerta-${viaje.id}'),
                          color: c.error,
                        ),
                      ),
                    Text(
                      horaBogota(viaje.programadoPara),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${nombreServicio(viaje.servicio)} · '
                        '${nombreEstadoViaje(viaje.estado)}',
                      ),
                    ),
                  ],
                ),
                Text(nombres.isEmpty ? 'Sin estudiantes' : nombres),
                Text('${viaje.origen.texto} → ${viaje.destino.texto}'),
                Text(
                  viaje.conductorNombre == null
                      ? 'Sin conductor'
                      : 'Conductor: ${viaje.conductorNombre}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ficha del viaje en una hoja inferior: datos y, si aún se puede, elegir
/// conductor. Cierra devolviendo el conductor elegido (`null` = quitarlo).
class FichaViaje extends StatelessWidget {
  const FichaViaje({super.key, required this.viaje, required this.conductores});

  final Viaje viaje;
  final List<Conductor> conductores;

  @override
  Widget build(BuildContext context) {
    final v = viaje;
    final t = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          key: ValueKey('ficha-${v.id}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${horaBogota(v.programadoPara)} · ${nombreServicio(v.servicio)}',
              style: t.textTheme.titleLarge,
            ),
            Text(nombreEstadoViaje(v.estado)),
            const SizedBox(height: 8),
            for (final e in v.estudiantes) Text('${e.nombre} · ${e.telefono}'),
            Text('Origen: ${v.origen.texto}'),
            Text('Destino: ${v.destino.texto}'),
            Text(
              v.conductorNombre == null
                  ? 'Sin conductor'
                  : 'Conductor: ${v.conductorNombre}',
            ),
            const Divider(height: 24),
            if (!seAsigna(v))
              const Text('Este viaje ya no se puede reasignar')
            else ...[
              Text(
                v.conductorId == null ? 'Asignar a' : 'Reasignar a',
                style: t.textTheme.titleMedium,
              ),
              if (conductores.isEmpty) const Text('No hay conductores activos.'),
              for (final c in conductores)
                ListTile(
                  key: ValueKey('conductor-${c.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.nombre),
                  subtitle: Text(c.enTurno ? 'En turno' : 'Fuera de turno'),
                  trailing: c.id == v.conductorId
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, (conductor: c)),
                ),
              if (v.conductorId != null)
                ListTile(
                  key: const ValueKey('quitar-conductor'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_off_outlined),
                  title: const Text('Quitar conductor'),
                  onTap: () => Navigator.pop(context, (conductor: null)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
