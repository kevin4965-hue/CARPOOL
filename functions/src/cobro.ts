import { segundosEntre, techoDiv } from "./tiempo";
import type {
  EstudianteEnViaje,
  EventoViaje,
  LineaCobro,
  ResultadoCobro,
  ViajeParaCobro,
} from "./tipos";

const ESPERA_GRATIS_SEG = 300;
const TOLERANCIA_REVISAR_SEG = 120;

/** Calcula el cobro de un viaje (reglas 6.7 del spec); gemelo de cobro.dart. */
export function calcularCobro(v: ViajeParaCobro): ResultadoCobro {
  const eventos = [...v.eventos].sort(
    (a, b) => a.telefonoAt.getTime() - b.telefonoAt.getTime(),
  );
  const primero = (e: string): EventoViaje | undefined =>
    eventos.find((ev) => ev.estado === e);

  const enCurso = primero("enCurso");
  const finalizado = primero("finalizado");
  if (!enCurso) throw new Error("El viaje no tiene evento enCurso");
  if (!finalizado) throw new Error("El viaje no tiene evento finalizado");
  const enElPunto = primero("enElPunto");
  if (finalizado.telefonoAt.getTime() < enCurso.telefonoAt.getTime()) {
    throw new Error("El evento finalizado es anterior al primer enCurso");
  }
  if (enElPunto && enElPunto.telefonoAt.getTime() > enCurso.telefonoAt.getTime()) {
    throw new Error("El evento enElPunto es posterior al primer enCurso");
  }

  const segEspera = enElPunto ? segundosEntre(enElPunto.telefonoAt, enCurso.telefonoAt) : 0;
  const segServicio = segundosEntre(enCurso.telefonoAt, finalizado.telefonoAt);

  const minutosServicio = techoDiv(segServicio, 60);
  const excedenteSeg = segEspera > ESPERA_GRATIS_SEG ? segEspera - ESPERA_GRATIS_SEG : 0;
  const minutosEsperaExcedente = techoDiv(excedenteSeg, 60);
  const minutosCobrables = minutosServicio + minutosEsperaExcedente;

  let minutosExtra = 0;
  let totalViaje: number;
  if (v.servicio === "nights") {
    if (v.valorHora == null || v.valorMinutoExtra == null || v.minutosPactados == null) {
      throw new Error("Nights requiere valorHora, valorMinutoExtra y minutosPactados");
    }
    const base = Math.round((v.valorHora * v.minutosPactados) / 60);
    minutosExtra = minutosCobrables > v.minutosPactados ? minutosCobrables - v.minutosPactados : 0;
    totalViaje = base + minutosExtra * v.valorMinutoExtra;
  } else {
    if (v.tarifaFija == null) throw new Error(`${v.servicio} requiere tarifaFija`);
    totalViaje = v.tarifaFija;
  }

  const cubierto = (e: EstudianteEnViaje): boolean =>
    (e.plan === "semestral" || e.plan === "mensualidad") &&
    v.servicio === "estudiantes" &&
    e.planHasta != null &&
    v.fecha <= e.planHasta;

  const pagan = v.estudiantes.filter((e) => !cubierto(e)).length;
  const parte = pagan === 0 ? 0 : Math.floor(totalViaje / pagan);
  let sobrante = pagan === 0 ? 0 : totalViaje - parte * pagan;

  const lineas: LineaCobro[] = v.estudiantes.map((e) => {
    if (cubierto(e)) {
      return {
        estudianteId: e.id,
        plan: e.plan,
        valor: 0,
        metodo: e.plan,
        estadoPago: "pagado",
        ajustadoManual: false,
      };
    }
    const extra = sobrante > 0 ? 1 : 0;
    sobrante -= extra;
    const valor = parte + extra;
    return {
      estudianteId: e.id,
      plan: e.plan,
      valor,
      metodo: e.metodoPagoHabitual ?? null,
      estadoPago: valor === 0 ? "pagado" : "pendiente",
      ajustadoManual: false,
    };
  });

  const revisar = eventos.some(
    (e) =>
      e.servidorAt != null &&
      Math.abs(segundosEntre(e.servidorAt, e.telefonoAt)) > TOLERANCIA_REVISAR_SEG,
  );

  return {
    segundosServicio: segServicio,
    minutosServicio,
    minutosEsperaExcedente,
    minutosCobrables,
    minutosExtra,
    totalViaje,
    lineas,
    revisar,
  };
}
