/** Segundos enteros entre dos instantes; los milisegundos se truncan hacia cero (como Duration.inSeconds de Dart). */
export function segundosEntre(desde: Date, hasta: Date): number {
  return Math.trunc((hasta.getTime() - desde.getTime()) / 1000);
}

/** Techo de a/b para enteros no negativos. */
export function techoDiv(a: number, b: number): number {
  return Math.floor((a + b - 1) / b);
}
