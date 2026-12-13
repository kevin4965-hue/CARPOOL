import 'package:carpool_core/carpool_core.dart';

String nombrePlan(Plan p) => switch (p) {
  Plan.semestral => 'Semestral',
  Plan.mensualidad => 'Mensualidad',
  Plan.porViaje => 'Por viaje',
};

String nombreMetodo(MetodoPago m) => switch (m) {
  MetodoPago.efectivo => 'Efectivo',
  MetodoPago.nequi => 'Nequi',
  MetodoPago.daviplata => 'Daviplata',
  MetodoPago.transferencia => 'Transferencia',
  MetodoPago.tarjeta => 'Tarjeta',
  MetodoPago.mensualidad => 'Mensualidad',
  MetodoPago.semestral => 'Semestral',
};

/// El plan semestral y la mensualidad vencen en [Estudiante.planHasta].
bool planRequiereFecha(Plan p) => p != Plan.porViaje;

/// `true` si el plan tiene fecha y ya pasó (hoy en Bogotá no cuenta como vencido).
bool planVencido(Plan plan, String? planHasta, DateTime ahora) =>
    planRequiereFecha(plan) &&
    planHasta != null &&
    planHasta.compareTo(fechaBogota(ahora)) < 0;
