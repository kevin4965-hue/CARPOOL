import type { EstudianteEnViaje } from "./tipos";

/** Lee `estudiantes/{id}`; `null` si no existe. */
export type LeerEstudiante = (id: string) => Promise<Record<string, unknown> | null>;

const PLANES = new Set(["semestral", "mensualidad", "porViaje"]);

/**
 * Sustituye `plan` y `planHasta` de la instantánea del viaje por los vigentes
 * en `estudiantes/{id}` (spec 6.7: el plan debe estar vigente en la fecha del
 * viaje, y la instantánea se copió al generar el viaje, hasta 7 días antes).
 * Si el documento no existe, no tiene un plan válido o no se puede leer, se
 * conserva la instantánea.
 */
export async function conPlanesVigentes(
  estudiantes: EstudianteEnViaje[],
  leer: LeerEstudiante,
): Promise<EstudianteEnViaje[]> {
  return Promise.all(
    estudiantes.map(async (e) => {
      let d: Record<string, unknown> | null;
      try {
        d = await leer(e.id);
      } catch (err) {
        console.warn("No se pudo leer el plan vigente; se usa la instantánea", e.id, err);
        return e;
      }
      if (!d || typeof d.plan !== "string" || !PLANES.has(d.plan)) return e;
      const planHasta = typeof d.planHasta === "string" ? d.planHasta : null;
      return { ...e, plan: d.plan as EstudianteEnViaje["plan"], planHasta };
    }),
  );
}
