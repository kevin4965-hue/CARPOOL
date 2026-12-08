import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'abrir_ruta.dart';
import 'cronometro.dart';
import 'mis_viajes_page.dart';
import 'resumen_cobro.dart';

/// Tiempo máximo que se espera la confirmación del servidor de un cambio de
/// estado. Sin red `WriteBatch.commit()` no completa hasta recuperar la
/// señal, pero la marca ya quedó aplicada en la caché local (y encolada), así
/// que pasado este plazo se sigue sin error.
final esperaAckProvider = Provider<Duration>((ref) => const Duration(seconds: 4));

/// Cuánto debe durar una escritura pendiente para mostrar «Sin conexión».
final retardoSinConexionProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// `true` cuando el viaje [id] lleva escrituras sin confirmar por el servidor
/// (metadatos del snapshot: `hasPendingWrites`). Un retardo evita el parpadeo
/// normal de una escritura con señal.
final sinConexionProvider = StreamProvider.autoDispose.family<bool, String>((
  ref,
  id,
) {
  final espera = ref.watch(retardoSinConexionProvider);
  final c = StreamController<bool>();
  Timer? t;
  c.add(false);
  final sub = ref
      .watch(firestoreProvider)
      .collection('viajes')
      .doc(id)
      .snapshots(includeMetadataChanges: true)
      .listen((s) {
        if (s.metadata.hasPendingWrites) {
          t ??= Timer(espera, () => c.add(true));
        } else {
          t?.cancel();
          t = null;
          c.add(false);
        }
      }, onError: (_) {});
  ref.onDispose(() {
    t?.cancel();
    sub.cancel();
    c.close();
  });
  return c.stream;
});

final eventosViajeProvider = StreamProvider.autoDispose
    .family<List<EventoViaje>, String>(
      (ref, id) => ref.watch(viajesRepoProvider).eventos(id),
    );

/// Texto del botón de cada acción.
String textoAccion(EstadoViaje actual, EstadoViaje destino) =>
    switch (destino) {
      EstadoViaje.enCamino => 'Voy en camino',
      EstadoViaje.enElPunto => 'Llegué',
      EstadoViaje.enCurso =>
        actual == EstadoViaje.enEspera ? 'Reanudar' : 'Inicio del servicio',
      EstadoViaje.enEspera => 'Parada / espera',
      EstadoViaje.finalizado => 'Fin del servicio',
      _ => destino.name,
    };

/// Siguiente punto de la ruta: la recogida hasta que sube el pasajero; luego
/// cada parada (una por cada espera ya hecha) y por último el destino.
Lugar siguienteParada(Viaje v, List<EventoViaje> eventos) {
  switch (v.estado) {
    case EstadoViaje.enCurso:
    case EstadoViaje.enEspera:
      final hechas = eventos
          .where((e) => e.estado == EstadoViaje.enEspera)
          .length;
      // Una espera en curso aún no se ha completado.
      final cuenta = v.estado == EstadoViaje.enEspera ? hechas - 1 : hechas;
      return cuenta < v.paradas.length && cuenta >= 0
          ? v.paradas[cuenta]
          : v.destino;
    default:
      return v.origen;
  }
}

class ViajePage extends ConsumerStatefulWidget {
  const ViajePage({super.key, required this.viajeId});
  final String viajeId;

  @override
  ConsumerState<ViajePage> createState() => _ViajePageState();
}

class _ViajePageState extends ConsumerState<ViajePage> {
  // Guarda síncrona contra el doble toque (setState no repinta entre toques).
  bool _enCurso = false;
  EstadoViaje? _estadoAlTocar;
  int _marca = 0;

  // Transiciones (desde>hasta) cuya llamada aún no termina (éxito o error;
  // el plazo del ack NO cuenta). Una repetición mientras está pendiente se
  // ignora: el `get()` previo del repo puede tardar más que el plazo.
  final _pendientes = <String, int>{};
  int _ficha = 0;
  static String _clave(EstadoViaje d, EstadoViaje h) => '${d.name}>${h.name}';

  Future<void> _marcar(Viaje v, EstadoViaje destino) async {
    final clave = _clave(v.estado, destino);
    if (_pendientes.containsKey(clave)) return;
    if (_enCurso && v.estado == _estadoAlTocar) return;
    if (destino == EstadoViaje.finalizado) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            '¿Terminar el servicio?',
            style: TextStyle(fontSize: 24),
          ),
          content: const Text(
            'Se registra la hora de finalización.',
            style: TextStyle(fontSize: 20),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(96, 64)),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar', style: TextStyle(fontSize: 20)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(96, 64)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Terminar', style: TextStyle(fontSize: 20)),
            ),
          ],
        ),
      );
      if (ok != true ||
          !mounted ||
          _pendientes.containsKey(clave) ||
          (_enCurso && v.estado == _estadoAlTocar)) {
        return;
      }
    }
    final repo = ref.read(viajesRepoProvider);
    final espera = ref.read(esperaAckProvider);
    final ahora = ref.read(ahoraProvider)();
    final mio = ++_marca;
    final ficha = ++_ficha;
    _pendientes[clave] = ficha;
    setState(() {
      _enCurso = true;
      _estadoAlTocar = v.estado;
    });
    var fallo = false;
    try {
      // Sin red la confirmación no llega: se acota la espera, la marca ya está
      // en la caché local y se enviará al volver la señal.
      final real = repo.cambiarEstado(v.id, destino, ahora);
      real
          .whenComplete(() {
            if (_pendientes[clave] == ficha) _pendientes.remove(clave);
          })
          .ignore();
      await real.timeout(espera, onTimeout: () {});
    } catch (_) {
      fallo = true;
    }
    if (!mounted) return;
    if (mio == _marca) setState(() => _enCurso = false);
    if (fallo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo registrar la marca')),
      );
    }
  }

  Future<void> _ruta(Uri url) async {
    final ok = await ref.read(lanzadorProvider).abrir(url);
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No se pudo abrir la app')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final viajes = ref.watch(viajesConductorProvider);
    final eventos =
        ref.watch(eventosViajeProvider(widget.viajeId)).value ?? const [];
    final sinConexion =
        ref.watch(sinConexionProvider(widget.viajeId)).value ?? false;
    final viaje = viajes.value
        ?.where((v) => v.id == widget.viajeId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Viaje')),
      body: SafeArea(
        child: viaje == null
            ? Center(
                child: viajes.isLoading
                    ? const CircularProgressIndicator()
                    : const Text(
                        'No se encontró el viaje',
                        style: TextStyle(fontSize: 20),
                      ),
              )
            : _cuerpo(viaje, eventos, sinConexion),
      ),
    );
  }

  Widget _cuerpo(Viaje v, List<EventoViaje> eventos, bool sinConexion) {
    // Se habilita en cuanto el estado local cambió (la marca ya se aplicó en
    // la caché), sin esperar el ack del servidor.
    // Ya no importa la transición pendiente cuyo estado de origen quedó atrás.
    _pendientes.removeWhere((k, _) => !k.startsWith('${v.estado.name}>'));
    final bloqueado = _enCurso && v.estado == _estadoAlTocar;
    final acciones = accionesConductor(v.estado);
    final hayCurso = eventos.any((e) => e.estado == EstadoViaje.enCurso);
    final siguiente = siguienteParada(v, eventos);
    const g = TextStyle(fontSize: 20);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (sinConexion)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            color: const Color(0xFFFFE082),
            child: const Text(
              'Sin conexión: tus marcas se guardan y se envían al volver la '
              'señal',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
          ),
        Text(
          estadoTexto(v.estado),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
        Text('Hora: ${horaBogota(v.programadoPara)}', style: g),
        Text('Recoger: ${v.origen.texto}', style: g),
        Text('Destino: ${v.destino.texto}', style: g),
        const SizedBox(height: 8),
        if (hayCurso) Cronometro(eventos: eventos),
        const SizedBox(height: 8),
        if (v.estado == EstadoViaje.finalizado)
          ResumenCobro(viaje: v, eventos: eventos)
        else ...[
          for (final a in acciones) ...[
            _BotonAccion(
              texto: textoAccion(v.estado, a),
              peligro: a == EstadoViaje.finalizado,
              onPressed: bloqueado ? null : () => _marcar(v, a),
            ),
            const SizedBox(height: 12),
          ],
          if (v.estado != EstadoViaje.cancelado &&
              v.estado != EstadoViaje.pendiente) ...[
            Text('Siguiente parada: ${siguiente.texto}', style: g),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      textStyle: estiloBoton,
                    ),
                    onPressed: () =>
                        _ruta(urlGoogleMaps(siguiente.lat, siguiente.lng)),
                    child: const Text('Google Maps'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                      textStyle: estiloBoton,
                    ),
                    onPressed: () =>
                        _ruta(urlWaze(siguiente.lat, siguiente.lng)),
                    child: const Text('Waze'),
                  ),
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 16),
        for (final e in v.estudiantes) ...[
          ContactoEstudiante(estudiante: e),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _BotonAccion extends StatelessWidget {
  const _BotonAccion({
    required this.texto,
    required this.onPressed,
    this.peligro = false,
  });
  final String texto;
  final VoidCallback? onPressed;
  final bool peligro;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(72),
      backgroundColor: peligro ? const Color(0xFFB71C1C) : Colors.black,
      foregroundColor: Colors.white,
      textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
    ),
    onPressed: onPressed,
    child: Text(texto),
  );
}
