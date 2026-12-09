import { describe, expect, it } from "vitest";
import { calcularCobro } from "../src/cobro";
import { conPlanesVigentes } from "../src/planesVigentes";
import type { EstudianteEnViaje } from "../src/tipos";

const snap: EstudianteEnViaje[] = [
  { id: "renovo", plan: "porViaje", planHasta: null, metodoPagoHabitual: "efectivo" },
  { id: "borrado", plan: "mensualidad", planHasta: "2026-12-31", metodoPagoHabitual: "nequi" },
  { id: "falla", plan: "porViaje", planHasta: null, metodoPagoHabitual: "nequi" },
];

const docs: Record<string, Record<string, unknown> | null> = {
  renovo: { plan: "semestral", planHasta: "2027-06-30", metodoPagoHabitual: "efectivo" },
  borrado: null,
};

const leer = async (id: string) => {
  if (id === "falla") throw new Error("sin red");
  return docs[id] ?? null;
};

describe("conPlanesVigentes", () => {
  it("toma plan y planHasta del estudiante; sin documento o con error usa la instantánea", async () => {
    const r = await conPlanesVigentes(snap, leer);
    expect(r).toEqual([
      { id: "renovo", plan: "semestral", planHasta: "2027-06-30", metodoPagoHabitual: "efectivo" },
      snap[1],
      snap[2],
    ]);
  });

  it("un plan vencido en el documento deja de cubrir aunque la instantánea lo cubriera", async () => {
    const r = await conPlanesVigentes(
      [{ id: "x", plan: "semestral", planHasta: "2027-06-30", metodoPagoHabitual: "efectivo" }],
      async () => ({ plan: "porViaje" }),
    );
    expect(r[0]).toMatchObject({ plan: "porViaje", planHasta: null });
  });

  it("un plan inválido en el documento conserva la instantánea", async () => {
    const r = await conPlanesVigentes([snap[0]], async () => ({ plan: "gratis" }));
    expect(r[0]).toEqual(snap[0]);
  });

  it("quien renovó el semestral no paga el viaje generado antes de renovar", async () => {
    const estudiantes = await conPlanesVigentes([snap[0]], leer);
    const r = calcularCobro({
      servicio: "estudiantes",
      fecha: "2026-12-14",
      tarifaFija: 8000,
      estudiantes,
      eventos: [
        { estado: "enCurso", telefonoAt: new Date("2026-12-14T12:00:00Z") },
        { estado: "finalizado", telefonoAt: new Date("2026-12-14T12:30:00Z") },
      ],
    });
    expect(r.lineas[0]).toMatchObject({ plan: "semestral", valor: 0, metodo: "semestral", estadoPago: "pagado" });
  });
});
