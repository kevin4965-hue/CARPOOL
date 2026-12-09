import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { describe, expect, it } from "vitest";
import { avisarAsignacion, revisarAvisosAhora } from "../src/avisos";

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
if (getApps().length === 0) initializeApp({ projectId: "demo-carpool" });
const db = getFirestore();

function fake() {
  const llamadas: { uids: string[]; msg: any }[] = [];
  return { llamadas, enviar: async (uids: string[], msg: any) => void llamadas.push({ uids, msg }) };
}
const prog = Timestamp.fromDate(new Date("2026-12-14T13:00:00Z"));
const base = { estado: "asignado", tipo: "fijo", universidadId: "u1", programadoPara: prog, estudiantes: [{ id: "e", nombre: "Ana" }], origen: { texto: "Casa" } };

describe("avisarAsignacion", { timeout: 20000 }, () => {
  it("reasignar avisa al nuevo conductor", async () => {
    const f = fake();
    await avisarAsignacion({ ...base, conductorId: "c1" }, { ...base, conductorId: "c2" }, "v1", f.enviar);
    expect(f.llamadas).toHaveLength(1);
    expect(f.llamadas[0].uids).toEqual(["c2"]);
    expect(f.llamadas[0].msg.cuerpo).toBe("Nuevo viaje: 08:00 · Ana");
    expect(f.llamadas[0].msg.datos).toEqual({ viajeId: "v1", tipo: "asignacion" });
  });
  it("viaje fijo creado con conductor no avisa", async () => {
    const f = fake();
    await avisarAsignacion(undefined, { ...base, conductorId: "c1" }, "v2", f.enviar);
    expect(f.llamadas).toHaveLength(0);
  });
  it("a pedido creado con conductor avisa", async () => {
    const f = fake();
    await avisarAsignacion(undefined, { ...base, tipo: "aPedido", conductorId: "c1" }, "v3", f.enviar);
    expect(f.llamadas).toHaveLength(1);
  });
  it("terminado no avisa", async () => {
    const f = fake();
    await avisarAsignacion({ ...base }, { ...base, estado: "cancelado", conductorId: "c2" }, "v4", f.enviar);
    expect(f.llamadas).toHaveLength(0);
  });
});

describe("revisarAvisosAhora", { timeout: 20000 }, () => {
  it("envía recordatorio y alerta y marca banderas", async () => {
    await db.doc("usuarios/d1").set({ rol: "despachador", universidades: ["uAv"], activo: true, tokens: [] });
    await db.doc("usuarios/d2").set({ rol: "despachador", universidades: ["otra"], activo: true, tokens: [] });
    await db.doc("usuarios/a1").set({ rol: "admin", universidades: [], activo: true, tokens: [] });
    const ahora = new Date("2026-12-14T13:00:00Z");
    const mk = (min: number) => Timestamp.fromDate(new Date(ahora.getTime() + min * 60000));
    await db.doc("viajes/r1").set({ ...base, universidadId: "uAv", programadoPara: mk(30), conductorId: "cx", avisos: {} });
    await db.doc("viajes/r2").set({ ...base, universidadId: "uAv", estado: "pendiente", programadoPara: mk(15), avisos: {} });
    const f = fake();
    await revisarAvisosAhora(ahora, f.enviar);
    const tipos = f.llamadas.map((l) => `${l.msg.datos.viajeId}:${l.msg.datos.tipo}`).sort();
    expect(tipos).toContain("r1:recordatorio");
    expect(tipos).toContain("r2:alerta");
    const alerta = f.llamadas.find((l) => l.msg.datos.viajeId === "r2")!;
    expect(alerta.uids).toContain("a1");
    expect(alerta.uids).toContain("d1");
    expect(alerta.uids).not.toContain("d2");
    expect(alerta.msg.cuerpo).toBe("Sin conductor a 15 min: 08:15 · Ana");
    expect((await db.doc("viajes/r1").get()).data()!.avisos.recordatorio).toBe(true);
    expect((await db.doc("viajes/r2").get()).data()!.avisos.alerta15).toBe(true);
    const n = f.llamadas.length;
    await revisarAvisosAhora(ahora, f.enviar);
    expect(f.llamadas.length).toBe(n);
  });
});

describe("alAsignar", { timeout: 30000 }, () => {
  it("al reasignar reinicia avisos.recordatorio para el nuevo conductor", async () => {
    await new Promise((r) => setTimeout(r, 1000));
    await db.doc("viajes/reasig").set({
      ...base, conductorId: "c1", avisos: { recordatorio: true, alerta15: false },
    });
    await db.doc("viajes/reasig").update({ conductorId: "c2", conductorNombre: "Otro" });
    let avisos: any;
    for (let i = 0; i < 40; i++) {
      avisos = (await db.doc("viajes/reasig").get()).data()!.avisos;
      if (avisos.recordatorio === false) break;
      await new Promise((r) => setTimeout(r, 500));
    }
    expect(avisos).toEqual({ recordatorio: false, alerta15: false });
  });
});
