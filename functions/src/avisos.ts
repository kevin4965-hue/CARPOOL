import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { onDocumentCreated, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { enviarA, type MensajePush } from "./fcm";
import { horaBogota } from "./tiempo";

export type Enviar = (uids: string[], msg: MensajePush) => Promise<void>;

export interface ViajeAvisos {
  programadoPara: Date;
  estado: string;
  conductorId?: string | null;
  avisos?: { recordatorio?: boolean; alerta15?: boolean };
}

const MIN = 60000;
const ESTADOS_ALERTA = new Set(["pendiente", "asignado"]);
const ESTADOS_ACTIVOS = new Set(["pendiente", "asignado", "enCamino"]);
const TERMINADOS = new Set(["finalizado", "cancelado"]);

/** Decide qué avisos corresponden ahora (pura). */
export function decidirAvisos(v: ViajeAvisos, ahora: Date): { recordatorio: boolean; alerta15: boolean } {
  if (!ESTADOS_ACTIVOS.has(v.estado)) return { recordatorio: false, alerta15: false };
  const min = (v.programadoPara.getTime() - ahora.getTime()) / MIN;
  const recordatorio = !!v.conductorId && !v.avisos?.recordatorio && min <= 30;
  const alerta15 = (!v.conductorId || ESTADOS_ALERTA.has(v.estado)) && min <= 15 && !v.avisos?.alerta15;
  return { recordatorio, alerta15 };
}

function aFecha(t: unknown): Date {
  return t instanceof Timestamp ? t.toDate() : new Date(t as string);
}

function estudiantes(d: FirebaseFirestore.DocumentData): string {
  const nombres = ((d.estudiantes ?? []) as { nombre?: string }[]).map((e) => e.nombre).filter(Boolean);
  return nombres.length ? nombres.join(", ") : "estudiante";
}

/** Avisa al conductor nuevo cuando se le asigna un viaje (antes undefined = viaje recién creado). */
export async function avisarAsignacion(
  antes: FirebaseFirestore.DocumentData | undefined,
  despues: FirebaseFirestore.DocumentData,
  viajeId: string,
  enviar: Enviar = enviarA,
): Promise<void> {
  const nuevo = despues.conductorId as string | null | undefined;
  if (!nuevo || TERMINADOS.has(despues.estado)) return;
  if (antes) {
    if (antes.conductorId === nuevo) return;
  } else if (despues.tipo !== "aPedido") {
    return; // fijos generados de noche: sin aviso al crear
  }
  await enviar([nuevo], {
    titulo: "Viaje asignado",
    cuerpo: `Nuevo viaje: ${horaBogota(aFecha(despues.programadoPara))} · ${estudiantes(despues)}`,
    datos: { viajeId, tipo: "asignacion" },
  });
}

/**
 * Al cambiar de conductor, el recordatorio de 30 min ya enviado era para el
 * anterior: se reinicia para que el nuevo también lo reciba.
 */
export function debeReiniciarRecordatorio(
  antes: FirebaseFirestore.DocumentData,
  despues: FirebaseFirestore.DocumentData,
): boolean {
  return (
    !!despues.conductorId &&
    (antes.conductorId ?? null) !== despues.conductorId &&
    despues.avisos?.recordatorio === true &&
    !TERMINADOS.has(despues.estado)
  );
}

async function destinatariosAlerta(universidadId: string): Promise<string[]> {
  const db = getFirestore();
  const [desp, adm] = await Promise.all([
    db.collection("usuarios").where("rol", "==", "despachador").where("universidades", "array-contains", universidadId).get(),
    db.collection("usuarios").where("rol", "==", "admin").get(),
  ]);
  return [...new Set([...desp.docs, ...adm.docs].map((d) => d.id))];
}

/** Revisa viajes próximos y envía recordatorios/alertas pendientes. */
export async function revisarAvisosAhora(ahora: Date, enviar: Enviar = enviarA): Promise<void> {
  const db = getFirestore();
  const snap = await db
    .collection("viajes")
    .where("programadoPara", ">=", Timestamp.fromDate(ahora))
    .where("programadoPara", "<=", Timestamp.fromDate(new Date(ahora.getTime() + 31 * MIN)))
    .get();

  for (const doc of snap.docs) {
    const d = doc.data();
    if (!ESTADOS_ACTIVOS.has(d.estado)) continue;
    const dec = decidirAvisos(
      { programadoPara: aFecha(d.programadoPara), estado: d.estado, conductorId: d.conductorId, avisos: d.avisos },
      ahora,
    );
    const hora = horaBogota(aFecha(d.programadoPara));
    const est = estudiantes(d);
    const marcas: Record<string, boolean> = {};

    if (dec.recordatorio) {
      marcas["avisos.recordatorio"] = true;
      try {
        await enviar([d.conductorId], {
          titulo: "Recordatorio de viaje",
          cuerpo: `En 30 min recoges a ${est} en ${d.origen?.texto ?? ""}`,
          datos: { viajeId: doc.id, tipo: "recordatorio" },
        });
      } catch (e) {
        console.error("Error enviando recordatorio", doc.id, e);
      }
    }
    if (dec.alerta15) {
      marcas["avisos.alerta15"] = true;
      try {
        const cuerpo = d.conductorId
          ? `${d.conductorNombre ?? "El conductor"} no ha salido: ${hora} · ${est}`
          : `Sin conductor a 15 min: ${hora} · ${est}`;
        await enviar(await destinatariosAlerta(d.universidadId), {
          titulo: "Alerta de viaje",
          cuerpo,
          datos: { viajeId: doc.id, tipo: "alerta" },
        });
      } catch (e) {
        console.error("Error enviando alerta", doc.id, e);
      }
    }
    if (Object.keys(marcas).length) await doc.ref.update(marcas);
  }
}

export const revisarAvisos = onSchedule({ schedule: "every 1 minutes", timeZone: "America/Bogota" }, async () => {
  await revisarAvisosAhora(new Date());
});

export const alAsignar = onDocumentUpdated("viajes/{id}", async (event) => {
  const antes = event.data?.before.data();
  const despues = event.data?.after.data();
  if (!antes || !despues) return;
  if (debeReiniciarRecordatorio(antes, despues)) {
    await event.data!.after.ref.update({ "avisos.recordatorio": false });
  }
  await avisarAsignacion(antes, despues, event.params.id);
});

export const alCrearViajeAPedido = onDocumentCreated("viajes/{id}", async (event) => {
  const d = event.data?.data();
  if (!d || d.tipo !== "aPedido") return;
  await avisarAsignacion(undefined, d, event.params.id);
});
