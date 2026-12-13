import { describe, expect, it } from "vitest";
import { planearViajes, type Horario, type ViajeExistente } from "../src/planear";

const lugar = (t: string) => ({ texto: t, lat: 4.6, lng: -74.1 });
const horario = (extra: Partial<Horario> = {}): Horario => ({
  id: "h1", universidadId: "u1", estudianteIds: ["e1"], dias: [1, 2, 3, 4, 5], horaRecogida: "06:30",
  origen: lugar("casa"), destino: lugar("uni"), conductorId: "c1", desde: "2026-01-01", hasta: "2026-12-31",
  tarifaTrayecto: 8000, pausado: false, ...extra,
});
const AHORA = new Date("2026-12-14T12:00:00Z"); // lunes 07:00 Bogota
const existente = (extra: Partial<ViajeExistente> = {}): ViajeExistente => ({
  id: "h1_2026-12-15", horarioId: "h1", estado: "asignado", fecha: "2026-12-15",
  programadoPara: new Date("2026-12-15T11:30:00Z"), conductorId: "c1",
  origen: lugar("casa"), destino: lugar("uni"), tarifaFija: 8000, estudianteIds: ["e1"], ...extra,
});

describe("planearViajes", () => {
  it("fecha Bogotá cerca de medianoche", () => {
    const p = planearViajes([horario({ dias: [1], horaRecogida: "19:30" })], AHORA, 7, []);
    expect(p.crear[0].id).toBe("h1_2026-12-14");
    expect(p.crear[0].programadoPara.toISOString()).toBe("2026-12-15T00:30:00.000Z");
  });
  it("genera solo los días de la semana y dentro de la vigencia", () => {
    // lunes 14 hora 06:30 ya paso -> usar hora tarde
    const p = planearViajes([horario({ dias: [1, 3], hasta: "2026-12-16", horaRecogida: "19:00" })], AHORA, 7, []);
    expect(p.crear.map((v) => v.id)).toEqual(["h1_2026-12-14", "h1_2026-12-16"]);
  });
  it("sin conductor queda pendiente", () => {
    const p = planearViajes([horario({ conductorId: null, dias: [2] })], AHORA, 7, []);
    expect(p.crear[0].estado).toBe("pendiente");
    expect(p.crear[0].conductorId).toBeNull();
  });
  it("con conductor queda asignado y toma la tarifa", () => {
    const p = planearViajes([horario({ dias: [2] })], AHORA, 7, []);
    expect(p.crear[0]).toMatchObject({ estado: "asignado", tarifaFija: 8000, servicio: "estudiantes", tipo: "fijo" });
  });
  it("no crea viajes cuya hora ya pasó", () => {
    const p = planearViajes([horario({ dias: [1], horaRecogida: "06:30" })], AHORA, 1, []);
    expect(p.crear).toEqual([]);
  });
  it("respeta editadoManual al cambiar la hora", () => {
    const p = planearViajes([horario({ horaRecogida: "07:00" })], AHORA, 7, [existente({ editadoManual: true })]);
    expect(p.actualizar.find((a) => a.id === "h1_2026-12-15")).toBeUndefined();
    expect(p.cancelar).toEqual([]);
  });
  it("actualiza solo lo que cambió", () => {
    const p = planearViajes([horario({ horaRecogida: "07:00" })], AHORA, 7, [existente()]);
    const a = p.actualizar.find((x) => x.id === "h1_2026-12-15")!;
    expect(Object.keys(a.cambios).sort()).toEqual(["avisos", "programadoPara"]);
    expect(a.cambios.avisos).toEqual({ recordatorio: false, alerta15: false });
  });
  it("sin cambio de hora no reinicia avisos", () => {
    const p = planearViajes([horario({ tarifaTrayecto: 9000 })], AHORA, 7, [existente()]);
    const a = p.actualizar.find((x) => x.id === "h1_2026-12-15")!;
    expect(a.cambios).toEqual({ tarifaFija: 9000 });
  });
  it("cambiar conductor ajusta el estado", () => {
    const p = planearViajes([horario({ conductorId: null })], AHORA, 7, [existente()]);
    const a = p.actualizar.find((x) => x.id === "h1_2026-12-15")!;
    expect(a.cambios).toMatchObject({ conductorId: null, estado: "pendiente" });
  });
  it("no toca un viaje enCurso aunque el horario se pause", () => {
    const p = planearViajes([horario({ pausado: true })], AHORA, 7, [existente({ estado: "enCurso" })]);
    expect(p.cancelar).toEqual([]);
    expect(p.actualizar).toEqual([]);
  });
  it("pausar cancela los pendientes y asignados futuros", () => {
    const p = planearViajes([horario({ pausado: true })], AHORA, 7, [
      existente(), existente({ id: "h1_2026-12-16", estado: "pendiente", fecha: "2026-12-16" }),
    ]);
    expect(p.cancelar.sort()).toEqual(["h1_2026-12-15", "h1_2026-12-16"]);
    expect(p.crear).toEqual([]);
  });
  it("sin estudiantes vigentes no genera viajes y cancela los intactos", () => {
    const p = planearViajes([horario({ estudianteIds: [] })], AHORA, 7, [existente()]);
    expect(p.crear).toEqual([]);
    expect(p.cancelar).toEqual(["h1_2026-12-15"]);
  });
  it("quitar un estudiante actualiza estudianteIds de los viajes intactos", () => {
    const p = planearViajes([horario({ estudianteIds: ["e2"] })], AHORA, 7, [existente({ estudianteIds: ["e1", "e2"] })]);
    expect(p.actualizar.find((x) => x.id === "h1_2026-12-15")!.cambios).toEqual({ estudianteIds: ["e2"] });
  });
  it("horario ausente (borrado) cancela sus viajes", () => {
    expect(planearViajes([], AHORA, 7, [existente()]).cancelar).toEqual(["h1_2026-12-15"]);
  });
  it("es idempotente: correrlo dos veces no crea duplicados", () => {
    const hs = [horario()];
    const p1 = planearViajes(hs, AHORA, 7, []);
    const ex: ViajeExistente[] = p1.crear.map((v) => ({ ...v }));
    const p2 = planearViajes(hs, AHORA, 7, ex);
    expect(p2).toEqual({ crear: [], actualizar: [], cancelar: [] });
  });
});
