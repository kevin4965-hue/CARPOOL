import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { beforeAll, describe, expect, it } from "vitest";
import { diaSemanaIso, fechaBogota, sumarDias } from "../src/tiempo";
import { aplicarPlan, replanearHorario } from "../src/viajesFijos";
import type { Plan, ViajeNuevo } from "../src/planear";

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
if (getApps().length === 0) initializeApp({ projectId: "demo-carpool" });
const db = getFirestore();
const esperar = (ms: number) => new Promise((r) => setTimeout(r, ms));
const lugar = (t: string) => ({ texto: t, lat: 4.6, lng: -74.1 });

describe("alCambiarHorario", { timeout: 90000 }, () => {
  beforeAll(async () => {
    await esperar(1500);
  });

  it("un horario de lunes a viernes genera los viajes de la semana con snapshot de estudiantes", async () => {
    await db.doc("estudiantes/e1").set({
      universidadId: "u1", nombre: "Ana", telefono: "300", notas: "n", plan: "semestral",
      planHasta: "2027-06-30", metodoPagoHabitual: "efectivo",
    });
    await db.doc("conductores/c1").set({ nombre: "Pedro", activo: true, universidades: ["u1"] });
    await db.doc("horarios/hx").set({
      universidadId: "u1", estudianteIds: ["e1"], dias: [1, 2, 3, 4, 5], horaRecogida: "23:59",
      origen: lugar("casa"), destino: lugar("uni"), conductorId: "c1",
      desde: "2020-01-01", hasta: "2099-12-31", tarifaTrayecto: 8000, pausado: false,
    });

    const hoy = fechaBogota(new Date());
    const esperados: string[] = [];
    for (let i = 0; i < 7; i++) {
      const f = sumarDias(hoy, i);
      if (diaSemanaIso(f) <= 5) esperados.push(`hx_${f}`);
    }
    let ids: string[] = [];
    for (let i = 0; i < 100; i++) {
      const s = await db.collection("viajes").where("horarioId", "==", "hx").get();
      ids = s.docs.map((d) => d.id).sort();
      if (ids.length === esperados.length) break;
      await esperar(500);
    }
    expect(ids).toEqual(esperados);
    const v = (await db.doc(`viajes/${esperados[0]}`).get()).data()!;
    expect(v).toMatchObject({
      servicio: "estudiantes", tipo: "fijo", estado: "asignado", conductorId: "c1",
      conductorNombre: "Pedro", tarifaFija: 8000, orgId: "principal",
    });
    expect(v.estudiantes).toEqual([
      { id: "e1", nombre: "Ana", telefono: "300", notas: "n", plan: "semestral", planHasta: "2027-06-30", metodoPagoHabitual: "efectivo" },
    ]);
  });

  it("el planificador quita a los estudiantes desactivados de los viajes intactos", async () => {
    await db.doc("conductores/c1").set({ nombre: "Pedro", activo: true, universidades: ["u1"] });
    await db.doc("estudiantes/ea1").set({ universidadId: "u1", nombre: "Uno", plan: "porViaje", activo: true });
    await db.doc("estudiantes/ea2").set({ universidadId: "u1", nombre: "Dos", plan: "porViaje", activo: true });
    const datos = {
      universidadId: "u1", estudianteIds: ["ea1", "ea2"], dias: [1, 2, 3, 4, 5, 6, 7], horaRecogida: "23:59",
      origen: lugar("casa"), destino: lugar("uni"), conductorId: "c1",
      desde: "2020-01-01", hasta: "2099-12-31", tarifaTrayecto: 8000, pausado: false,
    };
    const ahora = new Date();
    const plan1 = await replanearHorario("hInact", datos, ahora);
    expect(plan1.crear.length).toBeGreaterThan(0);
    const id = plan1.crear[0].id;
    expect((await db.doc(`viajes/${id}`).get()).data()!.estudianteIds).toEqual(["ea1", "ea2"]);

    await db.doc("estudiantes/ea2").update({ activo: false });
    await replanearHorario("hInact", datos, ahora);
    const v = (await db.doc(`viajes/${id}`).get()).data()!;
    expect(v.estudianteIds).toEqual(["ea1"]);
    expect(v.estudiantes.map((e: { id: string }) => e.id)).toEqual(["ea1"]);
  });

  it("con el conductor habitual desactivado o de otra universidad, los viajes quedan pendientes", async () => {
    await db.doc("estudiantes/eb1").set({ universidadId: "u1", nombre: "Uno", plan: "porViaje", activo: true });
    await db.doc("conductores/cOtra").set({ nombre: "Otra", activo: true, universidades: ["u2"] });
    await db.doc("conductores/cOff").set({ nombre: "Off", activo: true, universidades: ["u1"] });
    const datos = (conductorId: string) => ({
      universidadId: "u1", estudianteIds: ["eb1"], dias: [1, 2, 3, 4, 5, 6, 7], horaRecogida: "23:59",
      origen: lugar("casa"), destino: lugar("uni"), conductorId,
      desde: "2020-01-01", hasta: "2099-12-31", tarifaTrayecto: 8000, pausado: false,
    });
    const ahora = new Date();

    const otra = await replanearHorario("hOtraUni", datos("cOtra"), ahora);
    expect(otra.crear[0]).toMatchObject({ conductorId: null, estado: "pendiente" });
    expect((await db.doc(`viajes/${otra.crear[0].id}`).get()).data()).toMatchObject({ conductorId: null, estado: "pendiente" });

    const p1 = await replanearHorario("hOff", datos("cOff"), ahora);
    const id = p1.crear[0].id;
    expect((await db.doc(`viajes/${id}`).get()).data()).toMatchObject({ conductorId: "cOff", estado: "asignado" });
    await db.doc("conductores/cOff").update({ activo: false });
    await replanearHorario("hOff", datos("cOff"), ahora);
    expect((await db.doc(`viajes/${id}`).get()).data()).toMatchObject({
      conductorId: null, conductorNombre: null, estado: "pendiente",
    });
  });

  it("aplicarPlan tolera carreras: no pisa un viaje ya creado ni aborta por uno borrado", async () => {
    const base = (id: string): ViajeNuevo => ({
      id, orgId: "principal", universidadId: "u1", servicio: "estudiantes", tipo: "fijo", horarioId: "hCarrera",
      fecha: "2099-01-01", programadoPara: new Date("2099-01-01T12:00:00Z"), estudianteIds: [],
      origen: lugar("casa"), destino: lugar("uni"), conductorId: null, estado: "pendiente", tarifaFija: 8000,
      editadoManual: false, avisos: { recordatorio: false, alerta15: false }, revisar: false,
    });
    await db.doc("viajes/hCarrera_ya").set({ ...base("hCarrera_ya"), estado: "asignado", conductorId: "cX", marca: "concurrente" });
    const plan: Plan = {
      crear: [base("hCarrera_ya"), base("hCarrera_nuevo")],
      actualizar: [{ id: "hCarrera_borrado1", cambios: { tarifaFija: 9000 } }],
      cancelar: ["hCarrera_borrado2"],
    };
    await aplicarPlan(plan);
    expect((await db.doc("viajes/hCarrera_ya").get()).data()).toMatchObject({
      marca: "concurrente", estado: "asignado", conductorId: "cX",
    });
    expect((await db.doc("viajes/hCarrera_nuevo").get()).data()).toMatchObject({ estado: "pendiente", tarifaFija: 8000 });
    expect((await db.doc("viajes/hCarrera_borrado1").get()).exists).toBe(false);
    expect((await db.doc("viajes/hCarrera_borrado2").get()).exists).toBe(false);
  });
});
