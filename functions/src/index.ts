import { initializeApp } from "firebase-admin/app";
import { Timestamp } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { calcularCobro } from "./cobro";
import type { EventoViaje, ViajeParaCobro } from "./tipos";

initializeApp();
setGlobalOptions({ region: "us-east1" });

const aFecha = (t: unknown): Date | undefined =>
  t instanceof Timestamp ? t.toDate() : undefined;

/** Cuando el viaje pasa a `finalizado` y aún no tiene `cobro`, calcula cobro, líneas y revisar. */
export const alFinalizarViaje = onDocumentUpdated("viajes/{id}", async (event) => {
  const antes = event.data?.before.data();
  const despues = event.data?.after.data();
  if (!antes || !despues) return;
  if (despues.estado !== "finalizado" || antes.estado === "finalizado") return;
  if (despues.cobro || despues.errorCobro) return;

  const ref = event.data!.after.ref;
  try {
    const snap = await ref.collection("eventos").orderBy("telefonoAt").get();
    const eventos: EventoViaje[] = snap.docs.map((d) => {
      const e = d.data();
      return {
        estado: e.estado,
        telefonoAt: aFecha(e.telefonoAt) ?? new Date(NaN),
        servidorAt: aFecha(e.servidorAt),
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
      estudiantes: despues.estudiantes ?? [],
    };
    const { lineas, revisar, ...cobro } = calcularCobro(viaje);
    await ref.update({ cobro, lineas, revisar });
  } catch (e) {
    await ref.update({
      revisar: true,
      errorCobro: e instanceof Error ? e.message : String(e),
    });
  }
});
