import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { beforeAll, describe, expect, it } from "vitest";

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
if (getApps().length === 0) initializeApp({ projectId: "demo-carpool" });
const db = getFirestore();

const ts = (iso: string) => Timestamp.fromDate(new Date(iso));
const esperar = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function esperarCampo(id: string, campo: string, intentos = 40): Promise<any> {
  for (let i = 0; i < intentos; i++) {
    const d = (await db.doc(`viajes/${id}`).get()).data();
    if (d && d[campo] !== undefined) return d;
    await esperar(500);
  }
  throw new Error(`Timeout esperando ${campo}`);
}

async function crearViaje(id: string, extra: Record<string, unknown> = {}) {
  await db.doc(`viajes/${id}`).set({
    servicio: "nights",
    fecha: "2026-12-14",
    estado: "enCurso",
    tarifa: { valorHora: 60000, valorMinutoExtra: 1000, minutosPactados: 120 },
    estudiantes: [
      { id: "e-cobro-sin-doc", nombre: "A", telefono: "1", notas: "", plan: "porViaje", planHasta: null, metodoPagoHabitual: "efectivo" },
    ],
    ...extra,
  });
}

async function eventos(id: string, lista: [string, string, string][]) {
  for (const [estado, tel, srv] of lista) {
    await db.collection(`viajes/${id}/eventos`).add({
      estado, telefonoAt: ts(tel), servidorAt: ts(srv), autorUid: "u1",
    });
  }
}

describe("alFinalizarViaje", { timeout: 30000 }, () => {
  beforeAll(async () => {
    await esperar(1000);
  });

  it("escribe cobro, lineas y revisar al finalizar, y no recalcula", async () => {
    const id = "v-minuto";
    await crearViaje(id);
    await eventos(id, [
      ["enElPunto", "2026-12-14T22:00:00Z", "2026-12-14T22:00:00Z"],
      ["enCurso", "2026-12-14T22:04:00Z", "2026-12-14T22:04:00Z"],
      ["finalizado", "2026-12-15T00:07:20Z", "2026-12-15T00:07:20Z"],
    ]);
    await db.doc(`viajes/${id}`).update({ estado: "finalizado" });
    const viaje = await esperarCampo(id, "cobro");
    expect(viaje.cobro.totalViaje).toBe(124000);
    expect(viaje.lineas).toEqual([
      { estudianteId: "e-cobro-sin-doc", plan: "porViaje", valor: 124000, metodo: "efectivo", estadoPago: "pendiente", ajustadoManual: false },
    ]);
    expect(viaje.revisar).toBe(false);

    // segunda actualización: no recalcula (se conserva un ajuste manual)
    await db.doc(`viajes/${id}`).update({ "lineas": [{ ...viaje.lineas[0], valor: 1, ajustadoManual: true }], notaExtra: "x" });
    await esperar(3000);
    const despues = (await db.doc(`viajes/${id}`).get()).data()!;
    expect(despues.lineas[0].valor).toBe(1);
    expect(despues.lineas[0].ajustadoManual).toBe(true);
  });

  it("cobra con el plan vigente del estudiante, no con la instantánea del viaje", async () => {
    // La instantánea (copiada al generar el viaje) dice porViaje; el estudiante renovó luego el semestral.
    await db.doc("estudiantes/e-cobro-renovo").set({
      universidadId: "u1", nombre: "R", plan: "semestral", planHasta: "2027-06-30", metodoPagoHabitual: "efectivo",
    });
    const id = "v-plan-vigente";
    await crearViaje(id, {
      servicio: "estudiantes",
      tarifa: null,
      tarifaFija: 8000,
      estudiantes: [
        { id: "e-cobro-renovo", nombre: "R", telefono: "1", notas: "", plan: "porViaje", planHasta: null, metodoPagoHabitual: "efectivo" },
        { id: "e-cobro-sin-doc", nombre: "S", telefono: "2", notas: "", plan: "porViaje", planHasta: null, metodoPagoHabitual: "nequi" },
      ],
    });
    await eventos(id, [
      ["enCurso", "2026-12-14T12:00:00Z", "2026-12-14T12:00:00Z"],
      ["finalizado", "2026-12-14T12:30:00Z", "2026-12-14T12:30:00Z"],
    ]);
    await db.doc(`viajes/${id}`).update({ estado: "finalizado" });
    const viaje = await esperarCampo(id, "cobro");
    expect(viaje.lineas).toEqual([
      { estudianteId: "e-cobro-renovo", plan: "semestral", valor: 0, metodo: "semestral", estadoPago: "pagado", ajustadoManual: false },
      // Sin documento: se usa la instantánea.
      { estudianteId: "e-cobro-sin-doc", plan: "porViaje", valor: 8000, metodo: "nequi", estadoPago: "pendiente", ajustadoManual: false },
    ]);
  });

  it("marca revisar si el reloj del teléfono difiere más de 120 s", async () => {
    const id = "v-revisar";
    await crearViaje(id);
    await eventos(id, [
      ["enCurso", "2026-12-14T22:00:00Z", "2026-12-14T22:00:00Z"],
      ["finalizado", "2026-12-14T23:00:00Z", "2026-12-14T23:05:00Z"],
    ]);
    await db.doc(`viajes/${id}`).update({ estado: "finalizado" });
    const viaje = await esperarCampo(id, "cobro");
    expect(viaje.revisar).toBe(true);
  });

  it("si el cálculo falla escribe revisar y errorCobro", async () => {
    const id = "v-error";
    await crearViaje(id);
    await db.doc(`viajes/${id}`).update({ estado: "finalizado" });
    const viaje = await esperarCampo(id, "errorCobro");
    expect(viaje.revisar).toBe(true);
    expect(viaje.errorCobro).toMatch(/enCurso/);
    expect(viaje.cobro).toBeUndefined();
  });

  it("un evento sin telefonoAt va por errorCobro y no escribe cobro", async () => {
    const id = "v-sin-fecha";
    await crearViaje(id);
    await db.collection(`viajes/${id}/eventos`).add({ estado: "enCurso", autorUid: "u1" });
    await db.doc(`viajes/${id}`).update({ estado: "finalizado" });
    const viaje = await esperarCampo(id, "errorCobro");
    expect(viaje.revisar).toBe(true);
    expect(viaje.errorCobro).toMatch(/telefonoAt/);
    expect(viaje.cobro).toBeUndefined();
  });
});
