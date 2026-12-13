import 'dart:async';

import 'package:carpool_core/carpool_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'buscador_direcciones.dart';
import 'datos.dart';

/// Campo con autocompletado de direcciones; al elegir una sugerencia llama a
/// [alElegir] con el [Lugar] (texto, lat, lng).
class FormularioLugar extends ConsumerStatefulWidget {
  const FormularioLugar({
    super.key,
    required this.alElegir,
    this.etiqueta = 'Dirección',
    this.cerca,
    this.inicial,
    this.limpiarAlElegir = false,
  });

  final ValueChanged<Lugar> alElegir;
  final String etiqueta;
  final Coordenada? cerca;
  final Lugar? inicial;

  /// Útil cuando el campo solo agrega elementos a una lista.
  final bool limpiarAlElegir;

  @override
  ConsumerState<FormularioLugar> createState() => _FormularioLugarState();
}

class _FormularioLugarState extends ConsumerState<FormularioLugar> {
  late final TextEditingController _texto = TextEditingController(
    text: widget.inicial?.texto ?? '',
  );
  Timer? _espera;
  List<Sugerencia> _sugerencias = const [];
  String? _error;
  int _consulta = 0;

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    super.dispose();
  }

  void _cambio(String valor) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () async {
      final mia = ++_consulta;
      try {
        final r = await ref
            .read(buscadorProvider)
            .sugerencias(valor, cerca: widget.cerca);
        if (!mounted || mia != _consulta) return;
        setState(() {
          _sugerencias = r.take(5).toList();
          _error = null;
        });
      } catch (_) {
        if (!mounted || mia != _consulta) return;
        setState(() {
          _sugerencias = const [];
          _error = 'No se pudo buscar la dirección';
        });
      }
    });
  }

  Future<void> _elegir(Sugerencia s) async {
    try {
      final lugar = await ref.read(buscadorProvider).detalle(s.placeId);
      if (!mounted) return;
      setState(() {
        _sugerencias = const [];
        _error = null;
        _texto.text = widget.limpiarAlElegir ? '' : lugar.texto;
      });
      widget.alElegir(lugar);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo obtener la dirección');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _texto,
          onChanged: _cambio,
          decoration: InputDecoration(
            labelText: widget.etiqueta,
            errorText: _error,
            prefixIcon: const Icon(Icons.place_outlined),
          ),
        ),
        for (final s in _sugerencias)
          ListTile(
            dense: true,
            leading: const Icon(Icons.location_on_outlined, size: 18),
            title: Text(s.texto),
            onTap: () => _elegir(s),
          ),
      ],
    );
  }
}
