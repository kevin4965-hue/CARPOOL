import { initializeApp } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { calcularCobro } from "./cobro";
import { conPlanesVigentes } from "./planesVigentes";
import type { EventoViaje, ViajeParaCobro } from "./tipos";

initializeApp();
setGlobalOptions({ region: "us-east1" });

function fechaObligatoria(t: unknown, campo: string): Date {
  if (!(t instanceof Timestamp)) throw new Error(`El evento tiene ${campo} inválido`);
  return t.toDate();
}

function fechaOpcional(t: unknown, campo: string): Date | undefined {
  return t == null ? undefined : fechaObligatoria(t, campo);
}

/** Escribe solo si el viaje aún no tiene `cobro` ni `errorCobro` (protege ante entregas duplicadas). */
async function escribirSiPendiente(
  ref: FirebaseFirestore.DocumentReference,
  datos: Record<string, unknown>,
): Promise<void> {
  await getFirestore().runTransaction(async (tx) => {
    const actual = (await tx.get(ref)).data();
    if (!actual || actual.cobro || actual.errorCobro) return;
    tx.update(ref, datos);
  });
}

/** Cuando el viaje pasa a `finalizado` y aún no tiene `cobro`, calcula cobro, líneas y revisar. */
export const alFinalizarViaje = onDocumentUpdated("viajes/{id}", async (event) => {
  const antes = event.data?.before.data();
  const despues = event.data?.after.data();
  if (!antes || !despues) return;
  if (despues.estado !== "finalizado" || antes.estado === "finalizado") return;
  if (despues.cobro || despues.errorCobro) return;

  const ref = event.data!.after.ref;
  try {
    const snap = await ref.collection("eventos").get();
    const eventos: EventoViaje[] = snap.docs.map((d) => {
      const e = d.data();
      return {
        estado: e.estado,
        telefonoAt: fechaObligatoria(e.telefonoAt, "telefonoAt"),
        servidorAt: fechaOpcional(e.servidorAt, "servidorAt"),
      };
    });
    const viaje: ViajeParaCobro = {
      servicio: despues.servicio,
      fecha: despues.fecha,
      valorHora: despues.tarifa?.valorHora,
      valorMinutoExtra: despues.tarifa?.valorMinutoExtra,
      minutosPactados: despues.tarifa?.minutosPactados,
      tarifaFija: despues.tarifaFija,
      eventos,
      // Plan y vencimiento vigentes al finalizar, no los de la instantánea.
      estudiantes: await conPlanesVigentes(despues.estudiantes ?? [], async (id) => {
        const s = await getFirestore().doc(`estudiantes/${id}`).get();
        return s.exists ? s.data()! : null;
      }),
    };
    const { lineas, revisar, ...cobro } = calcularCobro(viaje);
    await escribirSiPendiente(ref, { cobro, lineas, revisar });
  } catch (e) {
    await escribirSiPendiente(ref, {
      revisar: true,
      errorCobro: e instanceof Error ? e.message : String(e),
    });
  }
});

export { crearUsuario, cambiarActivo, cambiarUniversidades } from "./usuarios";
export { generarViajesNocturno, alCambiarHorario } from "./viajesFijos";
export { revisarAvisos, alAsignar, alCrearViajeAPedido } from "./avisos";
