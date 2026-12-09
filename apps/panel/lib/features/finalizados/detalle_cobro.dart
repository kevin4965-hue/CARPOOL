import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/etiquetas.dart';
import '../hoy/tarjeta_viaje.dart';

/// Ajusta la línea de un estudiante (la página captura los errores).
typedef AjustarLinea = Future<void> Function(
  String viajeId,
  String estudianteId, {
  int? valor,
  MetodoPago? metodo,
  EstadoPago? estadoPago,
});

String _hms(DateTime? t) {
  if (t == null) return '—';
  final l = t.toUtc().subtract(const Duration(hours: 5));
  String d(int n) => n.toString().padLeft(2, '0');
  return '${d(l.hour)}:${d(l.minute)}:${d(l.second)}';
}

/// Diálogo con eventos, desglose del cobro y líneas por estudiante.
/// [buscar] devuelve la versión más reciente del viaje (el stream cambia al
/// ajustar una línea).
class DetalleCobro extends ConsumerWidget {
  const DetalleCobro({
    super.key,
    required this.inicial,
    required this.buscar,
    required this.alAjustar,
  });

  final Viaje inicial;
  final Viaje? Function(WidgetRef ref) buscar;
  final AjustarLinea alAjustar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = buscar(ref) ?? inicial;
    final eventos = ref.watch(eventosViajeProvider(v.id)).value ?? const [];
    final c = v.cobro;
    final nombres = {for (final e in v.estudiantes) e.id: e.nombre};
    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              '${nombreServicio(v.servicio)} · ${v.fecha} '
              '${horaBogota(v.programadoPara)}',
            ),
          ),
          if (v.revisar) const InsigniaRevisar(),
        ],
      ),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Eventos', style: Theme.of(context).textTheme.titleSmall),
              if (eventos.isEmpty) const Text('Sin eventos'),
              for (final e in eventos)
                Text(
                  '${nombreEstadoViaje(e.estado)} · teléfono '
                  '${_hms(e.telefonoAt)} · servidor ${_hms(e.servidorAt)}',
                ),
              const SizedBox(height: 16),
              Text('Cobro', style: Theme.of(context).textTheme.titleSmall),
              if (c == null)
                const Text('Sin cobro calculado')
              else ...[
                Text('Minutos de servicio: ${c.minutosServicio}'),
                Text('Espera excedente: ${c.minutosEsperaExcedente} min'),
                Text('Minutos cobrables: ${c.minutosCobrables}'),
                Text('Minutos extra: ${c.minutosExtra}'),
                Text('Total del viaje: ${formatoPesos(c.totalViaje)}'),
              ],
              const SizedBox(height: 16),
              Text(
                'Estudiantes',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (v.lineas == null || v.lineas!.isEmpty)
                const Text('Sin líneas de cobro'),
              for (final l in v.lineas ?? const <LineaCobro>[])
                LineaEditable(
                  key: ValueKey('${v.id}/${l.estudianteId}'),
                  nombre: nombres[l.estudianteId] ?? l.estudianteId,
                  linea: l,
                  alAjustar:
                      ({
                        int? valor,
                        MetodoPago? metodo,
                        EstadoPago? estadoPago,
                      }) => alAjustar(
                        v.id,
                        l.estudianteId,
                        valor: valor,
                        metodo: metodo,
                        estadoPago: estadoPago,
                      ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class InsigniaRevisar extends StatelessWidget {
  const InsigniaRevisar({super.key});

  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'La hora del teléfono y la del servidor difieren más de 2 min',
    child: Chip(
      label: Text('Revisar'),
      avatar: Icon(Icons.warning_amber, size: 16),
      visualDensity: VisualDensity.compact,
    ),
  );
}

class LineaEditable extends StatefulWidget {
  const LineaEditable({
    super.key,
    required this.nombre,
    required this.linea,
    required this.alAjustar,
  });

  final String nombre;
  final LineaCobro linea;
  final Future<void> Function({
    int? valor,
    MetodoPago? metodo,
    EstadoPago? estadoPago,
  })
  alAjustar;

  @override
  State<LineaEditable> createState() => _LineaEditableState();
}

class _LineaEditableState extends State<LineaEditable> {
  late final _valor = TextEditingController(text: '${widget.linea.valor}');
  final _foco = FocusNode();
  String? _error;

  @override
  void didUpdateWidget(LineaEditable anterior) {
    super.didUpdateWidget(anterior);
    // Llegó otro valor (otro ajuste, desde el stream): se muestra salvo que
    // el usuario esté escribiendo uno distinto. Así «Guardar» no puede
    // sobrescribir un ajuste más reciente con el valor viejo.
    final previo = '${anterior.linea.valor}';
    if (widget.linea.valor != anterior.linea.valor &&
        (!_foco.hasFocus || _valor.text.trim() == previo)) {
      _valor.text = '${widget.linea.valor}';
      _error = null;
    }
  }

  @override
  void dispose() {
    _valor.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _guardarValor() {
    final n = int.tryParse(_valor.text.trim());
    if (n == null || n < 0) {
      setState(() => _error = 'Valor no válido');
      return;
    }
    setState(() => _error = null);
    widget.alAjustar(valor: n);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.linea;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              '${widget.nombre} (${nombrePlan(l.plan)})'
              '${l.ajustadoManual ? ' · ajustado' : ''}',
            ),
          ),
          SizedBox(
            width: 120,
            child: TextField(
              controller: _valor,
              focusNode: _foco,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Valor',
                isDense: true,
                errorText: _error,
              ),
              onSubmitted: (_) => _guardarValor(),
            ),
          ),
          IconButton(
            tooltip: 'Guardar valor',
            icon: const Icon(Icons.check),
            onPressed: _guardarValor,
          ),
          const SizedBox(width: 8),
          DropdownButton<MetodoPago>(
            value: l.metodo,
            hint: const Text('Método'),
            items: [
              for (final m in MetodoPago.values)
                DropdownMenuItem(value: m, child: Text(nombreMetodo(m))),
            ],
            onChanged: (m) {
              if (m != null && m != l.metodo) widget.alAjustar(metodo: m);
            },
          ),
          const SizedBox(width: 8),
          const Text('Pagado'),
          Checkbox(
            value: l.estadoPago == EstadoPago.pagado,
            onChanged: (p) => widget.alAjustar(
              estadoPago: p == true ? EstadoPago.pagado : EstadoPago.pendiente,
            ),
          ),
        ],
      ),
    );
  }
}
