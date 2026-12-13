// Única frontera entre `Timestamp` (Firestore) y `DateTime` (carpool_core).
import 'package:carpool_core/carpool_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Único punto de conversión `DateTime` -> `Timestamp`.
Timestamp aTimestamp(DateTime d) => Timestamp.fromDate(d);

/// Convierte recursivamente `DateTime` a `Timestamp` (para escribir).
Object? aFirestore(Object? v) {
  if (v is DateTime) return aTimestamp(v);
  if (v is Map) return {for (final e in v.entries) e.key: aFirestore(e.value)};
  if (v is List) return [for (final e in v) aFirestore(e)];
  return v;
}

Mapa mapaAFirestore(Map<String, dynamic> m) =>
    Map<String, dynamic>.from(aFirestore(m)! as Map);

/// Convierte recursivamente `Timestamp` a `DateTime` UTC (para leer).
Object? desdeFirestore(Object? v) {
  if (v is Timestamp) return v.toDate().toUtc();
  if (v is Map) {
    return {for (final e in v.entries) e.key: desdeFirestore(e.value)};
  }
  if (v is List) return [for (final e in v) desdeFirestore(e)];
  return v;
}

Mapa mapaDesdeFirestore(Map<String, dynamic> m) =>
    Map<String, dynamic>.from(desdeFirestore(m)! as Map);

/// Convierte los documentos de [snap] con [fabrica]. Un documento malformado
/// (enum desconocido, campo faltante...) se omite y se registra: nunca rompe
/// el stream.
List<T> docsSeguros<T>(
  QuerySnapshot<Map<String, dynamic>> snap,
  T Function(Mapa datos, String id) fabrica,
) {
  final salida = <T>[];
  for (final d in snap.docs) {
    try {
      salida.add(fabrica(mapaDesdeFirestore(d.data()), d.id));
    } catch (e) {
      debugPrint('carpool_data: se omite ${d.reference.path}: $e');
    }
  }
  return salida;
}

/// Aplica el filtro por universidades. [unis] == `null` significa todas
/// (sesión de admin, que tiene `unis: []` en sus claims y ve todo). Una lista
/// vacía no devuelve nada. Máximo 30 valores (límite de `whereIn`).
/// Devuelve `null` si la consulta no puede devolver resultados.
Query<Map<String, dynamic>>? filtrarUnis(
  Query<Map<String, dynamic>> q,
  List<String>? unis, {
  String campo = 'universidadId',
  bool campoEsLista = false,
}) {
  if (unis == null) return q;
  if (unis.isEmpty) return null;
  assert(unis.length <= 30, 'Firestore admite como máximo 30 valores');
  return campoEsLista
      ? q.where(campo, arrayContainsAny: unis)
      : q.where(campo, whereIn: unis);
}

/// Stream de lista segura para una consulta ya filtrada (o vacía si [q] es null).
Stream<List<T>> listaSegura<T>(
  Query<Map<String, dynamic>>? q,
  T Function(Mapa datos, String id) fabrica,
) {
  if (q == null) return Stream.value(<T>[]);
  return q.snapshots().map((s) => docsSeguros(s, fabrica));
}
