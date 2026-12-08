import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { calcularCobro } from "../src/cobro";
import type { ViajeParaCobro } from "../src/tipos";

interface Caso {
  nombre: string;
  entrada: any;
  esperado: any;
}

const casos: Caso[] = JSON.parse(
  readFileSync(resolve(__dirname, "../../compartido/casos_cobro.json"), "utf8"),
);

function aViaje(e: any): ViajeParaCobro {
  return {
    servicio: e.servicio,
    fecha: e.fecha,
    valorHora: e.valorHora,
    valorMinutoExtra: e.valorMinutoExtra,
    minutosPactados: e.minutosPactados,
    tarifaFija: e.tarifaFija,
    eventos: e.eventos.map((ev: any) => ({
      estado: ev.estado,
      telefonoAt: new Date(ev.telefonoAt),
      servidorAt: ev.servidorAt ? new Date(ev.servidorAt) : undefined,
    })),
    estudiantes: e.estudiantes.map((s: any) => ({
      id: s.id,
      plan: s.plan,
      planHasta: s.planHasta,
    })),
  };
}

describe.each(casos)("casos compartidos: $nombre", (c) => {
  it("coincide con lo esperado", () => {
    const r = calcularCobro(aViaje(c.entrada));
    const { lineas, ...resto } = c.esperado;
    expect(r).toMatchObject(resto);
    expect(r.lineas.map((l) => ({ estudianteId: l.estudianteId, valor: l.valor })))
      .toEqual(lineas.map((l: any) => ({ estudianteId: l.estudianteId, valor: l.valor })));
  });
});

describe("errores", () => {
  const base = (eventos: any[]) =>
    aViaje({
      servicio: "estudiantes",
      fecha: "2026-12-14",
      tarifaFija: 10000,
      eventos,
      estudiantes: [{ id: "e1", plan: "porViaje" }],
    });
  it("sin enCurso", () => {
    expect(() => calcularCobro(base([{ estado: "finalizado", telefonoAt: "2026-12-14T10:00:00Z" }]))).toThrow(/enCurso/);
  });
  it("sin finalizado", () => {
    expect(() => calcularCobro(base([{ estado: "enCurso", telefonoAt: "2026-12-14T10:00:00Z" }]))).toThrow(/finalizado/);
  });
  it("nights sin tarifa", () => {
    const v = base([
      { estado: "enCurso", telefonoAt: "2026-12-14T10:00:00Z" },
      { estado: "finalizado", telefonoAt: "2026-12-14T11:00:00Z" },
    ]);
    expect(() => calcularCobro({ ...v, servicio: "nights" })).toThrow(/Nights/);
  });
});
