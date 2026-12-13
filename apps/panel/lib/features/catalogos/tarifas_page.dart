import 'package:carpool_core/carpool_core.dart';
import 'package:carpool_data/carpool_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../comun/datos.dart';
import '../../comun/tabla.dart';

const avisoTarifas =
    'Los nuevos valores aplican a los viajes que se creen desde ahora';

/// Solo admin: tarifas de los tres servicios por universidad.
class TarifasPage extends ConsumerStatefulWidget {
  const TarifasPage({super.key});

  @override
  ConsumerState<TarifasPage> createState() => _TarifasPageState();
}

class _TarifasPageState extends ConsumerState<TarifasPage> {
  String? _uniId;

  @override
  Widget build(BuildContext context) {
    final datos = ref.watch(universidadesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CabeceraPagina(titulo: 'Tarifas'),
        Expanded(
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Center(child: Text('No se pudo cargar')),
            data: (lista) {
              if (lista.isEmpty) {
                return const Center(
                  child: Text('Primero crea una universidad'),
                );
              }
              final orden = [...lista]
                ..sort((a, b) => a.nombre.compareTo(b.nombre));
              final uni = orden.firstWhere(
                (u) => u.id == _uniId,
                orElse: () => orden.first,
              );
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: uni.id,
                          decoration: const InputDecoration(
                            labelText: 'Universidad',
                          ),
                          items: [
                            for (final u in orden)
                              DropdownMenuItem(
                                value: u.id,
                                child: Text(u.nombre),
                              ),
                          ],
                          onChanged: (v) => setState(() => _uniId = v),
                        ),
                        const SizedBox(height: 16),
                        // La llave fuerza a recrear los campos al cambiar de
                        // universidad o cuando cambian los valores guardados.
                        _EditorTarifas(
                          key: ValueKey('${uni.id}-${uni.tarifas.toMap()}'),
                          universidad: uni,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _EditorTarifas extends ConsumerStatefulWidget {
  const _EditorTarifas({super.key, required this.universidad});
  final Universidad universidad;

  @override
  ConsumerState<_EditorTarifas> createState() => _EditorTarifasState();
}

class _EditorTarifasState extends ConsumerState<_EditorTarifas> {
  late final Map<String, TextEditingController> _c;
  late final Map<String, int> _originales;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final t = widget.universidad.tarifas;
    _originales = {
      'nights.valorHora': t.nights.valorHora,
      'nights.valorMinutoExtra': t.nights.valorMinutoExtra,
      'airports.semana': t.airports.semana,
      'airports.finDeSemanaYFestivo': t.airports.finDeSemanaYFestivo,
      'estudiantes.trayectoPorDefecto': t.estudiantes.trayectoPorDefecto,
    };
    _c = {
      for (final e in _originales.entries)
        e.key: TextEditingController(text: e.value.toString()),
    };
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _campo(String clave, String etiqueta) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: Key('tarifa-$clave'),
        controller: _c[clave],
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixText: r'$ ',
          helperText: formatoPesos(int.tryParse(_c[clave]!.text) ?? 0),
        ),
      ),
    );
  }

  Future<void> _guardar() async {
    final cambios = <String, dynamic>{};
    for (final e in _c.entries) {
      final v = int.tryParse(e.value.text);
      if (v == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Hay valores vacíos')));
        return;
      }
      if (v != _originales[e.key]) cambios['tarifas.${e.key}'] = v;
    }
    if (cambios.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No hay cambios')));
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref
          .read(universidadesRepoProvider)
          .actualizar(widget.universidad.id, cambios);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(avisoTarifas)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo guardar')));
    }
    if (mounted) setState(() => _guardando = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nights (por hora)', style: t.titleMedium),
        const SizedBox(height: 8),
        _campo('nights.valorHora', 'Valor de la hora'),
        _campo('nights.valorMinutoExtra', 'Valor del minuto extra'),
        const SizedBox(height: 12),
        Text('Airports (tarifa fija)', style: t.titleMedium),
        const SizedBox(height: 8),
        _campo('airports.semana', 'Entre semana'),
        _campo('airports.finDeSemanaYFestivo', 'Fin de semana y festivo'),
        const SizedBox(height: 12),
        Text('Estudiantes', style: t.titleMedium),
        const SizedBox(height: 8),
        _campo('estudiantes.trayectoPorDefecto', 'Trayecto por defecto'),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: const Text('Guardar tarifas'),
        ),
      ],
    );
  }
}
