import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { planearViajes, type Horario, type Plan, type ViajeExistente } from "./planear";
import { fechaBogota, sumarDias } from "./tiempo";

const DIAS = 7;
const MAX_ESCRITURAS = 400;

type Datos = FirebaseFirestore.DocumentData;

function aHorario(id: string, d: Datos): Horario {
  return {
    id,
    universidadId: d.universidadId,
    estudianteIds: d.estudianteIds ?? [],
    dias: d.dias ?? [],
    horaRecogida: d.horaRecogida,
    origen: d.origen,
    destino: d.destino,
    conductorId: d.conductorId ?? null,
    desde: d.desde,
    hasta: d.hasta,
    tarifaTrayecto: d.tarifaTrayecto,
    pausado: d.pausado === true,
  };
}

function aExistente(id: string, d: Datos): ViajeExistente {
  const prog = d.programadoPara;
  return {
    id,
    horarioId: d.horarioId,
    estado: d.estado,
    editadoManual: d.editadoManual === true,
    fecha: d.fecha,
    programadoPara: prog instanceof Timestamp ? prog.toDate() : new Date(prog),
    conductorId: d.conductorId ?? null,
    origen: d.origen,
    destino: d.destino,
    tarifaFija: d.tarifaFija,
    estudianteIds: d.estudianteIds ?? (d.estudiantes ?? []).map((e: Datos) => e.id),
  };
}

type CacheEst = Map<string, Promise<Datos | null>>;
type CacheCond = Map<string, Promise<string | undefined>>;

async function instantaneaEstudiantes(ids: string[], cache: CacheEst): Promise<Datos[]> {
  const db = getFirestore();
  const lista = await Promise.all(
    ids.map((id) => {
      if (!cache.has(id)) {
        cache.set(
          id,
          db.doc(`estudiantes/${id}`).get().then((s) => {
            if (!s.exists) return null;
            const e = s.data()!;
            return {
              id: s.id,
              nombre: e.nombre ?? "",
              telefono: e.telefono ?? "",
              notas: e.notas ?? "",
              plan: e.plan ?? "porViaje",
              planHasta: e.planHasta ?? null,
              metodoPagoHabitual: e.metodoPagoHabitual ?? null,
            };
          }),
        );
      }
      return cache.get(id)!;
    }),
  );
  return lista.filter((e): e is Datos => e !== null);
}

function nombreConductor(id: string | null | undefined, cache: CacheCond): Promise<string | undefined> {
  if (!id) return Promise.resolve(undefined);
  if (!cache.has(id)) {
    cache.set(
      id,
      getFirestore().doc(`conductores/${id}`).get().then((s) => (s.exists ? (s.data()!.nombre as string | undefined) : undefined)),
    );
  }
  return cache.get(id)!;
}

/** Aplica el plan en lotes de a lo sumo 400 escrituras. */
export async function aplicarPlan(plan: Plan): Promise<void> {
  const db = getFirestore();
  const ops: ((b: FirebaseFirestore.WriteBatch) => void)[] = [];
  const cacheEst: CacheEst = new Map();
  const cacheCond: CacheCond = new Map();

  for (const v of plan.crear) {
    const datos: Datos = {
      ...v,
      estudiantes: await instantaneaEstudiantes(v.estudianteIds, cacheEst),
      paradas: [],
    };
    const nombre = await nombreConductor(v.conductorId, cacheCond);
    if (nombre !== undefined) datos.conductorNombre = nombre;
    ops.push((b) => b.set(db.doc(`viajes/${v.id}`), datos));
  }
  for (const a of plan.actualizar) {
    const datos: Datos = { ...a.cambios };
    if (a.cambios.estudianteIds) datos.estudiantes = await instantaneaEstudiantes(a.cambios.estudianteIds, cacheEst);
    if ("conductorId" in a.cambios) {
      const nombre = await nombreConductor(a.cambios.conductorId, cacheCond);
      datos.conductorNombre = nombre ?? null;
    }
    ops.push((b) => b.update(db.doc(`viajes/${a.id}`), datos));
  }
  for (const id of plan.cancelar) {
    ops.push((b) => b.update(db.doc(`viajes/${id}`), { estado: "cancelado" }));
  }

  for (let i = 0; i < ops.length; i += MAX_ESCRITURAS) {
    const batch = db.batch();
    for (const op of ops.slice(i, i + MAX_ESCRITURAS)) op(batch);
    await batch.commit();
  }
}

/** Replanea todos los horarios (job nocturno). */
export async function replanearTodo(ahora: Date): Promise<Plan> {
  const db = getFirestore();
  const hoy = fechaBogota(ahora);
  const hasta = sumarDias(hoy, DIAS - 1);
  const [hs, vs] = await Promise.all([
    db.collection("horarios").get(),
    db.collection("viajes").where("fecha", ">=", hoy).where("fecha", "<=", hasta).get(),
  ]);
  const horarios = hs.docs.map((d) => aHorario(d.id, d.data()));
  const existentes = vs.docs.filter((d) => d.data().tipo === "fijo").map((d) => aExistente(d.id, d.data()));
  const plan = planearViajes(horarios, ahora, DIAS, existentes);
  await aplicarPlan(plan);
  return plan;
}

/** Replanea un solo horario; si ya no existe, cancela sus viajes futuros intactos. */
export async function replanearHorario(horarioId: string, datos: Datos | undefined, ahora: Date): Promise<Plan> {
  const db = getFirestore();
  const hoy = fechaBogota(ahora);
  const vs = await db
    .collection("viajes")
    .where("horarioId", "==", horarioId)
    .where("fecha", ">=", hoy)
    .get();
  const existentes = vs.docs.map((d) => aExistente(d.id, d.data()));
  const horarios = datos ? [aHorario(horarioId, datos)] : [];
  const plan = planearViajes(horarios, ahora, DIAS, existentes);
  await aplicarPlan(plan);
  return plan;
}

export const generarViajesNocturno = onSchedule(
  { schedule: "0 2 * * *", timeZone: "America/Bogota" },
  async () => {
    await replanearTodo(new Date());
  },
);

export const alCambiarHorario = onDocumentWritten("horarios/{id}", async (event) => {
  const despues = event.data?.after;
  await replanearHorario(event.params.id, despues?.exists ? despues.data() : undefined, new Date());
});
