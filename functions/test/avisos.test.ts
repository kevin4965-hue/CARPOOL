import { describe, expect, it } from "vitest";
import { debeReiniciarRecordatorio, decidirAvisos } from "../src/avisos";
import { horaBogota } from "../src/tiempo";

const t = new Date("2026-12-14T13:00:00Z");
const addMin = (d: Date, m: number) => new Date(d.getTime() + m * 60000);

describe("decidirAvisos", () => {
  it("recordatorio a 30 min con conductor", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 30), estado: "asignado", conductorId: "c1", avisos: {} }, t)).toEqual({ recordatorio: true, alerta15: false });
  });
  it("no recuerda a 31 min", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 31), estado: "asignado", conductorId: "c1", avisos: {} }, t).recordatorio).toBe(false);
  });
  it("alerta a 15 min sin conductor", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 15), estado: "pendiente", avisos: {} }, t)).toEqual({ recordatorio: false, alerta15: true });
  });
  it("sin alerta si ya va en camino", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 15), estado: "enCamino", conductorId: "c1", avisos: { recordatorio: true } }, t).alerta15).toBe(false);
  });
  it("no repite avisos ya enviados", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 10), estado: "asignado", conductorId: "c1", avisos: { recordatorio: true, alerta15: true } }, t)).toEqual({ recordatorio: false, alerta15: false });
  });
  it("alerta si asignado y a 15 min no ha salido", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 15), estado: "asignado", conductorId: "c1", avisos: { recordatorio: true } }, t).alerta15).toBe(true);
  });
  it("no avisa en estados terminados", () => {
    expect(decidirAvisos({ programadoPara: addMin(t, 10), estado: "cancelado", conductorId: "c1", avisos: {} }, t)).toEqual({ recordatorio: false, alerta15: false });
  });
});

describe("debeReiniciarRecordatorio", () => {
  const ya = { estado: "asignado", avisos: { recordatorio: true, alerta15: false } };
  it("reasignar con el recordatorio ya enviado lo reinicia", () => {
    expect(debeReiniciarRecordatorio({ ...ya, conductorId: "c1" }, { ...ya, conductorId: "c2" })).toBe(true);
    expect(debeReiniciarRecordatorio({ ...ya, conductorId: null }, { ...ya, conductorId: "c2" })).toBe(true);
  });
  it("mismo conductor, sin conductor nuevo, sin recordatorio enviado o terminado: no", () => {
    expect(debeReiniciarRecordatorio({ ...ya, conductorId: "c1" }, { ...ya, conductorId: "c1" })).toBe(false);
    expect(debeReiniciarRecordatorio({ ...ya, conductorId: "c1" }, { ...ya, conductorId: null })).toBe(false);
    expect(debeReiniciarRecordatorio({ conductorId: "c1" }, { estado: "asignado", conductorId: "c2", avisos: {} })).toBe(false);
    expect(debeReiniciarRecordatorio({ ...ya, conductorId: "c1" }, { ...ya, estado: "cancelado", conductorId: "c2" })).toBe(false);
  });
  it("tras reiniciar, el nuevo conductor recibe el recordatorio", () => {
    const v = { programadoPara: addMin(t, 20), estado: "asignado", conductorId: "c2", avisos: { recordatorio: false, alerta15: false } };
    expect(decidirAvisos(v, t).recordatorio).toBe(true);
  });
});

describe("horaBogota", () => {
  it("formatea HH:mm", () => expect(horaBogota(t)).toBe("08:00"));
});
