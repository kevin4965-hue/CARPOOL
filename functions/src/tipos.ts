export type Servicio = "estudiantes" | "nights" | "airports";
export type Plan = "semestral" | "mensualidad" | "porViaje";
export type EstadoPago = "pendiente" | "pagado";

export interface EventoViaje {
  estado: string;
  telefonoAt: Date;
  servidorAt?: Date;
}

export interface EstudianteEnViaje {
  id: string;
  plan: Plan;
  /** "yyyy-MM-dd" */
  planHasta?: string | null;
  metodoPagoHabitual?: string | null;
}

export interface ViajeParaCobro {
  servicio: Servicio;
  /** "yyyy-MM-dd" (hora de Bogotá). */
  fecha: string;
  valorHora?: number | null;
  valorMinutoExtra?: number | null;
  minutosPactados?: number | null;
  tarifaFija?: number | null;
  eventos: EventoViaje[];
  estudiantes: EstudianteEnViaje[];
}

export interface LineaCobro {
  estudianteId: string;
  plan: Plan;
  valor: number;
  metodo: string | null;
  estadoPago: EstadoPago;
  ajustadoManual: boolean;
}

export interface ResultadoCobro {
  segundosServicio: number;
  minutosServicio: number;
  minutosEsperaExcedente: number;
  minutosCobrables: number;
  minutosExtra: number;
  totalViaje: number;
  lineas: LineaCobro[];
  revisar: boolean;
}
