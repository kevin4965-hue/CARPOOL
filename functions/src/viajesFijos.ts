import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { planearViajes, type Horario, type Plan, type ViajeExistente } from "./planear";
import { fechaBogota, sumarDias } from "./tiempo";

const DIAS = 7;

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

/** Documentos leídos durante una corrida, por ruta (`null` = no existe). */
export type CacheDocs = Map<string, Promise<Datos | null>>;

function leerDoc(ruta: string, cache: CacheDocs): Promise<Datos | null> {
  if (!cache.has(ruta)) {
    cache.set(
      ruta,
      getFirestore().doc(ruta).get().then((s) => (s.exists ? s.data()! : null)),
    );
  }
  return cache.get(ruta)!;
}

/** Un estudiante entra en los viajes fijos si existe y no está desactivado. */
function estudianteVigente(e: Datos | null): e is Datos {
  return e !== null && e.activo !== false;
}

async function instantaneaEstudiantes(ids: string[], cache: CacheDocs): Promise<Datos[]> {
  const lista = await Promise.all(ids.map((id) => leerDoc(`estudiantes/${id}`, cache)));
  const res: Datos[] = [];
  lista.forEach((e, i) => {
    if (!estudianteVigente(e)) return;
    res.push({
      id: ids[i],
      nombre: e.nombre ?? "",
      telefono: e.telefono ?? "",
      notas: e.notas ?? "",
      plan: e.plan ?? "porViaje",
      planHasta: e.planHasta ?? null,
      metodoPagoHabitual: e.metodoPagoHabitual ?? null,
    });
  });
  return res;
}

/** El conductor existe, está activo y opera en la universidad. */
function conductorOperaEn(c: Datos | null, universidadId: string): boolean {
  return (
    c !== null &&
    c.activo !== false &&
    Array.isArray(c.universidades) &&
    c.universidades.includes(universidadId)
  );
}

/**
 * Ajusta el horario a los datos actuales antes de planear: quita los
 * estudiantes desactivados o borrados (así también salen de los viajes ya
 * generados) y, si el conductor habitual está desactivado o ya no opera en la
 * universidad, planea sin conductor (los viajes quedan `pendiente`).
 */
export async function vigenteParaPlanear(h: Horario, cache: CacheDocs): Promise<Horario> {
  if (h.pausado) return h;
  const [docs, conductor] = await Promise.all([
    Promise.all(h.estudianteIds.map((id) => leerDoc(`estudiantes/${id}`, cache))),
    h.conductorId ? leerDoc(`conductores/${h.conductorId}`, cache) : Promise.resolve(null),
  ]);
  const estudianteIds = h.estudianteIds.filter((_, i) => estudianteVigente(docs[i]));
  const conductorId = h.conductorId && conductorOperaEn(conductor, h.universidadId) ? h.conductorId : null;
  return { ...h, estudianteIds, conductorId };
}

async function nombreConductor(id: string | null | undefined, cache: CacheDocs): Promise<string | undefined> {
  if (!id) return undefined;
  const c = await leerDoc(`conductores/${id}`, cache);
  return c ? (c.nombre as string | undefined) : undefined;
}

// Códigos gRPC que se toleran por operación (carreras con otras escrituras).
const YA_EXISTE = 6; // ALREADY_EXISTS
const NO_EXISTE = 5; // NOT_FOUND

/**
 * Aplica el plan con un BulkWriter: cada escritura falla o se aplica sola, así
 * una carrera no aborta el resto de la corrida.
 * - Los viajes nuevos se escriben con `create`: si `alCambiarHorario` (o el job
 *   nocturno) ya lo creó, no se sobrescribe.
 * - Actualizar o cancelar un viaje borrado mientras tanto se ignora.
 * Cualquier otro error se relanza al final, después de aplicar lo demás.
 */
export async function aplicarPlan(plan: Plan, cache: CacheDocs = new Map()): Promise<void> {
  const db = getFirestore();
  const ops: ((w: FirebaseFirestore.BulkWriter) => Promise<unknown>)[] = [];

  for (const v of plan.crear) {
    const datos: Datos = {
      ...v,
      estudiantes: await instantaneaEstudiantes(v.estudianteIds, cache),
      paradas: [],
    };
    const nombre = await nombreConductor(v.conductorId, cache);
    if (nombre !== undefined) datos.conductorNombre = nombre;
    ops.push((w) => w.create(db.doc(`viajes/${v.id}`), datos).catch(tolerar(YA_EXISTE)));
  }
  for (const a of plan.actualizar) {
    const datos: Datos = { ...a.cambios };
    if (a.cambios.estudianteIds) datos.estudiantes = await instantaneaEstudiantes(a.cambios.estudianteIds, cache);
    if ("conductorId" in a.cambios) {
      const nombre = await nombreConductor(a.cambios.conductorId, cache);
      datos.conductorNombre = nombre ?? null;
    }
    ops.push((w) => w.update(db.doc(`viajes/${a.id}`), datos).catch(tolerar(NO_EXISTE)));
  }
  for (const id of plan.cancelar) {
    ops.push((w) => w.update(db.doc(`viajes/${id}`), { estado: "cancelado" }).catch(tolerar(NO_EXISTE)));
  }
  if (ops.length === 0) return;

  const errores: unknown[] = [];
  function tolerar(codigo: number) {
    return (e: unknown) => {
      if ((e as { code?: unknown }).code !== codigo) errores.push(e);
    };
  }
  const writer = db.bulkWriter();
  const pendientes = ops.map((op) => op(writer));
  await writer.close();
  await Promise.all(pendientes);
  if (errores.length > 0) {
    console.error(`aplicarPlan: ${errores.length} escrituras fallaron`, errores);
    throw errores[0];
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
  const cache: CacheDocs = new Map();
  const horarios = await Promise.all(hs.docs.map((d) => vigenteParaPlanear(aHorario(d.id, d.data()), cache)));
  const existentes = vs.docs.filter((d) => d.data().tipo === "fijo").map((d) => aExistente(d.id, d.data()));
  const plan = planearViajes(horarios, ahora, DIAS, existentes);
  await aplicarPlan(plan, cache);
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
  const cache: CacheDocs = new Map();
  const horarios = datos ? [await vigenteParaPlanear(aHorario(horarioId, datos), cache)] : [];
  const plan = planearViajes(horarios, ahora, DIAS, existentes);
  await aplicarPlan(plan, cache);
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
