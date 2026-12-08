/** Segundos enteros entre dos instantes; los milisegundos se truncan hacia cero (como Duration.inSeconds de Dart). */
export function segundosEntre(desde: Date, hasta: Date): number {
  return Math.trunc((hasta.getTime() - desde.getTime()) / 1000);
}

/** Techo de a/b para enteros no negativos. */
export function techoDiv(a: number, b: number): number {
  return Math.floor((a + b - 1) / b);
}

const DESFASE_BOGOTA_MS = 5 * 3600 * 1000;

/** Instante UTC de "yyyy-MM-dd" + "HH:mm" en hora de Bogota (UTC-5 fijo, sin horario de verano). */
export function instanteBogota(fecha: string, hora: string): Date {
  const [y, m, d] = fecha.split("-").map(Number);
  const [hh, mm] = hora.split(":").map(Number);
  return new Date(Date.UTC(y, m - 1, d, hh + 5, mm));
}

/** "yyyy-MM-dd" de Bogota para un instante. */
export function fechaBogota(instante: Date): string {
  return new Date(instante.getTime() - DESFASE_BOGOTA_MS).toISOString().slice(0, 10);
}

/** Suma dias a una fecha "yyyy-MM-dd". */
export function sumarDias(fecha: string, dias: number): string {
  const [y, m, d] = fecha.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d + dias)).toISOString().slice(0, 10);
}

/** Dia de la semana ISO de "yyyy-MM-dd": 1 = lunes ... 7 = domingo. */
export function diaSemanaIso(fecha: string): number {
  const [y, m, d] = fecha.split("-").map(Number);
  const dow = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return dow === 0 ? 7 : dow;
}

/** "HH:mm" de Bogota para un instante. */
export function horaBogota(instante: Date): string {
  return new Date(instante.getTime() - DESFASE_BOGOTA_MS).toISOString().slice(11, 16);
}
