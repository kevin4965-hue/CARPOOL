import 'package:material_ui/material_ui.dart';

/// Fila de una tabla simple: cada celda con su proporción de ancho.
class FilaTabla extends StatelessWidget {
  const FilaTabla({
    super.key,
    required this.celdas,
    required this.pesos,
    this.encabezado = false,
  });

  final List<Widget> celdas;
  final List<int> pesos;
  final bool encabezado;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DefaultTextStyle.merge(
      style: encabezado
          ? t.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w700)
          : t.textTheme.bodyMedium,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            for (var i = 0; i < celdas.length; i++)
              Expanded(
                flex: pesos[i],
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: celdas[i],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Encabezado de página con título y acciones.
class CabeceraPagina extends StatelessWidget {
  const CabeceraPagina({
    super.key,
    required this.titulo,
    this.acciones = const [],
  });
  final String titulo;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titulo,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          ...acciones,
        ],
      ),
    );
  }
}

class PaginaPendiente extends StatelessWidget {
  const PaginaPendiente(this.titulo, {super.key});
  final String titulo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CabeceraPagina(titulo: titulo),
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Esta pantalla se habilita en una próxima entrega.'),
      ),
    ],
  );
}
