import { diaSemanaIso, fechaBogota, instanteBogota, sumarDias } from "./tiempo";

export interface Lugar {
  texto: string;
  lat: number;
  lng: number;
  etiqueta?: string;
}

export interface Horario {
  id: string;
  universidadId: string;
  estudianteIds: string[];
  dias: number[];
  horaRecogida: string;
  origen: Lugar;
  destino: Lugar;
  conductorId?: string | null;
  desde: string;
  hasta: string;
  tarifaTrayecto: number;
  pausado: boolean;
}

export interface ViajeExistente {
  id: string;
  horarioId: string;
  estado: string;
  editadoManual?: boolean;
  fecha: string;
  programadoPara: Date;
  conductorId?: string | null;
  origen: Lugar;
  destino: Lugar;
  tarifaFija: number;
  estudianteIds?: string[];
}

export interface ViajeNuevo {
  id: string;
  orgId: "principal";
  universidadId: string;
  servicio: "estudiantes";
  tipo: "fijo";
  horarioId: string;
  fecha: string;
  programadoPara: Date;
  estudianteIds: string[];
  origen: Lugar;
  destino: Lugar;
  conductorId: string | null;
  estado: "asignado" | "pendiente";
  tarifaFija: number;
  editadoManual: false;
  avisos: { recordatorio: boolean; alerta15: boolean };
  revisar: false;
}

export interface Plan {
  crear: ViajeNuevo[];
  actualizar: { id: string; cambios: Partial<ViajeNuevo> }[];
  cancelar: string[];
}

const MODIFICABLES = new Set(["pendiente", "asignado"]);

const igual = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);

/** Calcula que viajes crear, actualizar o cancelar para los proximos `dias` dias (hoy en Bogota incluido). Pura. */
export function planearViajes(
  horarios: Horario[],
  ahora: Date,
  dias: number,
  existentes: ViajeExistente[],
): Plan {
  const plan: Plan = { crear: [], actualizar: [], cancelar: [] };
  const hoy = fechaBogota(ahora);
  const porId = new Map(existentes.map((v) => [v.id, v]));
  const deseados = new Set<string>();

  for (const h of horarios) {
    // Sin estudiantes vigentes no hay a quién llevar: sus viajes intactos se cancelan.
    if (h.pausado || h.estudianteIds.length === 0) continue;
    for (let i = 0; i < dias; i++) {
      const fecha = sumarDias(hoy, i);
      if (fecha < h.desde || fecha > h.hasta) continue;
      if (!h.dias.includes(diaSemanaIso(fecha))) continue;
      const id = `${h.id}_${fecha}`;
      deseados.add(id);
      const programadoPara = instanteBogota(fecha, h.horaRecogida);
      const conductorId = h.conductorId ?? null;
      const estado = conductorId ? "asignado" : "pendiente";
      const ex = porId.get(id);
      if (!ex) {
        if (programadoPara.getTime() <= ahora.getTime()) continue;
        plan.crear.push({
          id,
          orgId: "principal",
          universidadId: h.universidadId,
          servicio: "estudiantes",
          tipo: "fijo",
          horarioId: h.id,
          fecha,
          programadoPara,
          estudianteIds: [...h.estudianteIds],
          origen: h.origen,
          destino: h.destino,
          conductorId,
          estado,
          tarifaFija: h.tarifaTrayecto,
          editadoManual: false,
          avisos: { recordatorio: false, alerta15: false },
          revisar: false,
        });
        continue;
      }
      if (!MODIFICABLES.has(ex.estado) || ex.editadoManual) continue;
      const cambios: Partial<ViajeNuevo> = {};
      if (ex.programadoPara.getTime() !== programadoPara.getTime()) {
        cambios.programadoPara = programadoPara;
        cambios.avisos = { recordatorio: false, alerta15: false };
      }
      if ((ex.conductorId ?? null) !== conductorId || ex.estado !== estado) {
        cambios.conductorId = conductorId;
        cambios.estado = estado;
      }
      if (!igual(ex.origen, h.origen)) cambios.origen = h.origen;
      if (!igual(ex.destino, h.destino)) cambios.destino = h.destino;
      if (ex.tarifaFija !== h.tarifaTrayecto) cambios.tarifaFija = h.tarifaTrayecto;
      if (!igual(ex.estudianteIds ?? [], h.estudianteIds)) cambios.estudianteIds = [...h.estudianteIds];
      if (Object.keys(cambios).length > 0) plan.actualizar.push({ id, cambios });
    }
  }

  for (const ex of existentes) {
    if (deseados.has(ex.id)) continue;
    if (!MODIFICABLES.has(ex.estado) || ex.editadoManual) continue;
    plan.cancelar.push(ex.id);
  }
  return plan;
}
