import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { beforeAll, describe, expect, it } from "vitest";
import { diaSemanaIso, fechaBogota, sumarDias } from "../src/tiempo";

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
    await db.doc("conductores/c1").set({ nombre: "Pedro" });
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
});
