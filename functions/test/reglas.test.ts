import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
  type Firestore,
} from "firebase/firestore";
import { afterAll, beforeAll, describe, it } from "vitest";

// Ids únicos por corrida: no se limpia el emulador porque lo comparten las pruebas de triggers.
const R = Math.random().toString(36).slice(2, 8);
const id = (s: string) => `${s}_${R}`;

const U1 = id("U1");
const U2 = id("U2");
const ADMIN = id("admin");
const DESP1 = id("desp1");
const COND_A = id("condA");
const COND_B = id("condB");
const COND_U2 = id("condU2");
const COND_OFF = id("condOff");
const DESP_OFF = id("despOff");

let env: RulesTestEnvironment;

const claims: Record<string, { rol: string; unis: string[] }> = {
  [ADMIN]: { rol: "admin", unis: [] },
  [DESP1]: { rol: "despachador", unis: [U1] },
  [COND_A]: { rol: "conductor", unis: [U1] },
  [COND_B]: { rol: "conductor", unis: [U1] },
  [COND_U2]: { rol: "conductor", unis: [U2] },
  [COND_OFF]: { rol: "conductor", unis: [U1] },
  [DESP_OFF]: { rol: "despachador", unis: [U1] },
};

function como(uid: string): Firestore {
  return env.authenticatedContext(uid, claims[uid]).firestore() as unknown as Firestore;
}

function viaje(universidadId: string, conductorId: string, estado: string) {
  return {
    orgId: "principal",
    universidadId,
    servicio: "estudiantes",
    tipo: "aPedido",
    fecha: "2026-12-09",
    programadoPara: Timestamp.fromDate(new Date("2026-12-09T12:00:00Z")),
    estudiantes: [],
    conductorId,
    estado,
    tarifaFija: 20000,
    lineas: [],
  };
}

/** Siembra un viaje sin reglas y devuelve su id. */
async function sembrarViaje(nombre: string, universidadId: string, conductorId: string, estado: string) {
  const vid = id(nombre);
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore() as unknown as Firestore, "viajes", vid), viaje(universidadId, conductorId, estado));
  });
  return vid;
}

beforeAll(async () => {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080").split(":");
  env = await initializeTestEnvironment({
    projectId: "demo-carpool",
    firestore: {
      host,
      port: Number(port),
      rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8"),
    },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    const usuario = (rol: string, universidades: string[], activo = true) => ({
      rol,
      nombre: "x",
      universidades,
      activo,
      tokens: [],
    });
    await setDoc(doc(db, "usuarios", ADMIN), usuario("admin", []));
    await setDoc(doc(db, "usuarios", DESP1), usuario("despachador", [U1]));
    await setDoc(doc(db, "usuarios", COND_A), usuario("conductor", [U1]));
    await setDoc(doc(db, "usuarios", COND_B), usuario("conductor", [U1]));
    await setDoc(doc(db, "usuarios", COND_U2), usuario("conductor", [U2]));
    await setDoc(doc(db, "usuarios", COND_OFF), usuario("conductor", [U1], false));
    await setDoc(doc(db, "usuarios", DESP_OFF), usuario("despachador", [U1], false));

    const conductor = (universidades: string[]) => ({
      nombre: "c",
      telefono: "300",
      universidades,
      enTurno: false,
      activo: true,
    });
    await setDoc(doc(db, "conductores", COND_A), conductor([U1]));
    await setDoc(doc(db, "conductores", COND_B), conductor([U1]));
    await setDoc(doc(db, "conductores", COND_U2), conductor([U2]));

    const ubic = (universidades: string[]) => ({ lat: 4.6, lng: -74.1, velocidad: 0, at: Timestamp.now(), universidades });
    await setDoc(doc(db, "ubicaciones", COND_A), ubic([U1]));
    await setDoc(doc(db, "ubicaciones", COND_U2), ubic([U2]));

    const tarifas = { nights: { valorHora: 60000, valorMinutoExtra: 1000 } };
    await setDoc(doc(db, "universidades", U1), { nombre: "U1", tarifas });
    await setDoc(doc(db, "universidades", U2), { nombre: "U2", tarifas });

    await setDoc(doc(db, "estudiantes", id("est1")), { universidadId: U1, nombre: "e1" });
    await setDoc(doc(db, "estudiantes", id("est2")), { universidadId: U2, nombre: "e2" });
    await setDoc(doc(db, "horarios", id("hor1")), { universidadId: U1, dias: [1] });
  });
});

afterAll(async () => {
  await env?.cleanup();
});

describe("aislamiento por universidad (despachador)", () => {
  it("el despachador de U1 lee un viaje de U1", async () => {
    const vid = await sembrarViaje("vU1", U1, COND_A, "asignado");
    await assertSucceeds(getDoc(doc(como(DESP1), "viajes", vid)));
  });

  it("el despachador de U1 no lee un viaje de U2", async () => {
    const vid = await sembrarViaje("vU2", U2, COND_U2, "asignado");
    await assertFails(getDoc(doc(como(DESP1), "viajes", vid)));
  });

  it("consulta acotada por universidadId in unis funciona; sin acotar se niega", async () => {
    const db = como(DESP1);
    await assertSucceeds(getDocs(query(collection(db, "viajes"), where("universidadId", "in", [U1]))));
    await assertFails(getDocs(collection(db, "viajes")));
    await assertFails(getDocs(query(collection(db, "viajes"), where("universidadId", "in", [U1, U2]))));
  });

  it("crea y edita viajes de su universidad, pero no en otra", async () => {
    const db = como(DESP1);
    await assertSucceeds(setDoc(doc(db, "viajes", id("nuevoU1")), viaje(U1, COND_A, "pendiente")));
    await assertFails(setDoc(doc(db, "viajes", id("nuevoU2")), viaje(U2, COND_U2, "pendiente")));
  });

  it("el despachador no puede mover un viaje a otra universidad", async () => {
    const vid = await sembrarViaje("mover", U1, COND_A, "pendiente");
    const db = como(DESP1);
    await assertFails(updateDoc(doc(db, "viajes", vid), { universidadId: U2 }));
    await assertSucceeds(updateDoc(doc(db, "viajes", vid), { revisar: true }));
  });

  it("estudiantes y horarios: solo los de su universidad", async () => {
    const db = como(DESP1);
    await assertSucceeds(getDoc(doc(db, "estudiantes", id("est1"))));
    await assertFails(getDoc(doc(db, "estudiantes", id("est2"))));
    await assertSucceeds(getDoc(doc(db, "horarios", id("hor1"))));
    await assertSucceeds(addDoc(collection(db, "estudiantes"), { universidadId: U1, nombre: "n" }));
    await assertFails(addDoc(collection(db, "estudiantes"), { universidadId: U2, nombre: "n" }));
    await assertFails(updateDoc(doc(db, "horarios", id("hor1")), { universidadId: U2 }));
  });

  it("el despachador de U1 lee la ubicación de un conductor de U1, pero no la de uno que solo opera en U2", async () => {
    const db = como(DESP1);
    await assertSucceeds(getDoc(doc(db, "ubicaciones", COND_A)));
    await assertFails(getDoc(doc(db, "ubicaciones", COND_U2)));
    await assertSucceeds(getDoc(doc(db, "conductores", COND_A)));
    await assertFails(getDoc(doc(db, "conductores", COND_U2)));
  });

  it("el despachador lista conductores y ubicaciones con array-contains-any de sus unis", async () => {
    const db = como(DESP1);
    await assertSucceeds(getDocs(query(collection(db, "conductores"), where("universidades", "array-contains-any", [U1]))));
    await assertSucceeds(getDocs(query(collection(db, "ubicaciones"), where("universidades", "array-contains-any", [U1]))));
    await assertFails(getDocs(collection(db, "ubicaciones")));
  });

  it("consultas exactas de carpool_data para el despachador (delDia, finalizados, catálogos)", async () => {
    const db = como(DESP1);
    const desde = Timestamp.fromDate(new Date("2026-12-01T00:00:00Z"));
    const hasta = Timestamp.fromDate(new Date("2026-12-31T00:00:00Z"));
    // ViajesRepo.delDia
    await assertSucceeds(
      getDocs(query(collection(db, "viajes"), where("fecha", "==", "2026-12-09"), where("universidadId", "in", [U1]))),
    );
    // ViajesRepo.finalizados
    await assertSucceeds(
      getDocs(
        query(
          collection(db, "viajes"),
          where("estado", "==", "finalizado"),
          where("programadoPara", ">=", desde),
          where("programadoPara", "<=", hasta),
          where("universidadId", "in", [U1]),
        ),
      ),
    );
    // EstudiantesRepo.lista / HorariosRepo.lista
    await assertSucceeds(getDocs(query(collection(db, "estudiantes"), where("universidadId", "in", [U1]))));
    await assertSucceeds(getDocs(query(collection(db, "horarios"), where("universidadId", "in", [U1]))));
    // ConductoresRepo.lista / UbicacionesRepo.enVivo
    await assertSucceeds(
      getDocs(query(collection(db, "conductores"), where("universidades", "array-contains-any", [U1]))),
    );
    await assertSucceeds(
      getDocs(query(collection(db, "ubicaciones"), where("universidades", "array-contains-any", [U1]))),
    );
  });

  it("ViajesRepo.delConductor: el conductor lista sus viajes por conductorId y programadoPara", async () => {
    const db = como(COND_A);
    await assertSucceeds(
      getDocs(
        query(
          collection(db, "viajes"),
          where("conductorId", "==", COND_A),
          where("programadoPara", ">=", Timestamp.fromDate(new Date("2026-12-01T00:00:00Z"))),
        ),
      ),
    );
  });

  it("el despachador solo asigna conductores que operan en la universidad del viaje", async () => {
    const vid = await sembrarViaje("asignar", U1, COND_A, "pendiente");
    const db = como(DESP1);
    await assertFails(updateDoc(doc(db, "viajes", vid), { conductorId: COND_U2 }));
    await assertSucceeds(updateDoc(doc(db, "viajes", vid), { conductorId: COND_B }));
    await assertFails(setDoc(doc(db, "viajes", id("crearU2cond")), viaje(U1, COND_U2, "asignado")));
  });

  it("horarios: el conductor habitual debe operar en la universidad del horario", async () => {
    const db = como(DESP1);
    const horario = (conductorId: string | null) => ({ universidadId: U1, dias: [1], estudianteIds: [], conductorId });
    await assertSucceeds(setDoc(doc(db, "horarios", id("horSin")), horario(null)));
    await assertSucceeds(setDoc(doc(db, "horarios", id("horA")), horario(COND_A)));
    await assertFails(setDoc(doc(db, "horarios", id("horU2")), horario(COND_U2)));
    await assertFails(setDoc(doc(db, "horarios", id("horFantasma")), horario(id("noExiste"))));
    await assertFails(updateDoc(doc(db, "horarios", id("horA")), { conductorId: COND_U2 }));
    await assertSucceeds(updateDoc(doc(db, "horarios", id("horA")), { conductorId: COND_B }));
    await assertSucceeds(updateDoc(doc(db, "horarios", id("horA")), { dias: [1, 2] }));
    await assertSucceeds(updateDoc(doc(db, "horarios", id("horA")), { conductorId: null }));
  });

  it("el despachador de U1 no lee eventos ni recorrido de un viaje de U2", async () => {
    const vid = await sembrarViaje("subU2", U2, COND_U2, "enCurso");
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(db, "viajes", vid, "eventos", "e1"), {
        estado: "enCurso", telefonoAt: Timestamp.now(), servidorAt: Timestamp.now(), autorUid: COND_U2,
      });
      await setDoc(doc(db, "viajes", vid, "recorrido", "p1"), {
        lat: 4.6, lng: -74.1, at: Timestamp.now(), expiraEn: Timestamp.now(),
      });
    });
    const db = como(DESP1);
    await assertFails(getDoc(doc(db, "viajes", vid, "eventos", "e1")));
    await assertFails(getDocs(collection(db, "viajes", vid, "eventos")));
    await assertFails(getDoc(doc(db, "viajes", vid, "recorrido", "p1")));
    await assertFails(getDocs(collection(db, "viajes", vid, "recorrido")));
  });

  it("un despachador desactivado no lee los viajes de su universidad", async () => {
    const vid = await sembrarViaje("despOff", U1, COND_A, "asignado");
    const db = como(DESP_OFF);
    await assertFails(getDoc(doc(db, "viajes", vid)));
    await assertFails(getDocs(query(collection(db, "viajes"), where("universidadId", "in", [U1]))));
  });

  it("el despachador no puede crear usuarios ni cambiar la tarifa de una universidad", async () => {
    const db = como(DESP1);
    await assertFails(setDoc(doc(db, "usuarios", id("nuevo")), { rol: "conductor", activo: true }));
    await assertFails(updateDoc(doc(db, "universidades", U1), { "tarifas.nights.valorHora": 1 }));
    await assertSucceeds(getDoc(doc(db, "universidades", U1)));
    await assertFails(updateDoc(doc(db, "conductores", COND_A), { enTurno: true }));
  });
});

describe("conductor", () => {
  it("el conductor A lee su viaje pero no el del conductor B", async () => {
    const vA = await sembrarViaje("deA", U1, COND_A, "asignado");
    const vB = await sembrarViaje("deB", U1, COND_B, "asignado");
    await assertSucceeds(getDoc(doc(como(COND_A), "viajes", vA)));
    await assertFails(getDoc(doc(como(COND_A), "viajes", vB)));
    await assertSucceeds(getDocs(query(collection(como(COND_A), "viajes"), where("conductorId", "==", COND_A))));
    await assertFails(getDocs(collection(como(COND_A), "viajes")));
  });

  it("avanza asignado → enCamino, pero no salta de asignado a enCurso", async () => {
    const vid = await sembrarViaje("salto", U1, COND_A, "asignado");
    const ref = doc(como(COND_A), "viajes", vid);
    await assertFails(updateDoc(ref, { estado: "enCurso", actualizadoEn: serverTimestamp() }));
    await assertSucceeds(updateDoc(ref, { estado: "enCamino", actualizadoEn: serverTimestamp() }));
  });

  it("el conductor no cambia lineas ni conductorId", async () => {
    const vid = await sembrarViaje("campos", U1, COND_A, "asignado");
    const ref = doc(como(COND_A), "viajes", vid);
    await assertFails(updateDoc(ref, { estado: "enCamino", lineas: [{ valor: 0 }] }));
    await assertFails(updateDoc(ref, { estado: "enCamino", conductorId: COND_B }));
    await assertFails(updateDoc(ref, { conductorId: COND_B }));
  });

  it("el conductor B no cambia el estado del viaje de A", async () => {
    const vid = await sembrarViaje("ajeno", U1, COND_A, "asignado");
    await assertFails(updateDoc(doc(como(COND_B), "viajes", vid), { estado: "enCamino" }));
  });

  it("el conductor en enCurso puede pasar a enEspera y volver", async () => {
    const vid = await sembrarViaje("espera", U1, COND_A, "enCurso");
    const ref = doc(como(COND_A), "viajes", vid);
    await assertSucceeds(updateDoc(ref, { estado: "enEspera", actualizadoEn: serverTimestamp() }));
    await assertSucceeds(updateDoc(ref, { estado: "enCurso", actualizadoEn: serverTimestamp() }));
  });

  it("crea el evento junto con el cambio de estado", async () => {
    const vid = await sembrarViaje("evOk", U1, COND_A, "asignado");
    const db = como(COND_A);
    const b = writeBatch(db);
    b.update(doc(db, "viajes", vid), { estado: "enCamino", actualizadoEn: serverTimestamp() });
    b.set(doc(collection(db, "viajes", vid, "eventos")), {
      estado: "enCamino",
      telefonoAt: Timestamp.now(),
      servidorAt: serverTimestamp(),
      autorUid: COND_A,
    });
    await assertSucceeds(b.commit());
    await assertSucceeds(getDocs(collection(db, "viajes", vid, "eventos")));
    await assertSucceeds(getDocs(collection(como(DESP1), "viajes", vid, "eventos")));
  });

  it("un evento con servidorAt distinto de request.time se rechaza", async () => {
    const vid = await sembrarViaje("evMal", U1, COND_A, "asignado");
    const db = como(COND_A);
    const b = writeBatch(db);
    b.update(doc(db, "viajes", vid), { estado: "enCamino", actualizadoEn: serverTimestamp() });
    b.set(doc(collection(db, "viajes", vid, "eventos")), {
      estado: "enCamino",
      telefonoAt: Timestamp.now(),
      servidorAt: Timestamp.fromMillis(Date.now() - 60_000),
      autorUid: COND_A,
    });
    await assertFails(b.commit());
  });

  it("un evento con estado distinto al del viaje se rechaza", async () => {
    const vid = await sembrarViaje("evEstado", U1, COND_A, "asignado");
    const db = como(COND_A);
    await assertFails(
      addDoc(collection(db, "viajes", vid, "eventos"), {
        estado: "finalizado",
        telefonoAt: Timestamp.now(),
        servidorAt: serverTimestamp(),
        autorUid: COND_A,
      }),
    );
  });

  it("el conductor no crea eventos en el viaje de otro conductor", async () => {
    const vid = await sembrarViaje("evAjeno", U1, COND_B, "asignado");
    const db = como(COND_A);
    await assertFails(
      addDoc(collection(db, "viajes", vid, "eventos"), {
        estado: "asignado",
        telefonoAt: Timestamp.now(),
        servidorAt: serverTimestamp(),
        autorUid: COND_A,
      }),
    );
  });

  it("los eventos son inmutables y el admin no los crea", async () => {
    const vid = await sembrarViaje("evInm", U1, COND_A, "asignado");
    const eid = id("ev");
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore() as unknown as Firestore, "viajes", vid, "eventos", eid), {
        estado: "asignado",
        telefonoAt: Timestamp.now(),
        servidorAt: Timestamp.now(),
        autorUid: COND_A,
      });
    });
    await assertFails(updateDoc(doc(como(COND_A), "viajes", vid, "eventos", eid), { estado: "enCamino" }));
    await assertFails(deleteDoc(doc(como(ADMIN), "viajes", vid, "eventos", eid)));
    await assertSucceeds(getDoc(doc(como(ADMIN), "viajes", vid, "eventos", eid)));
    await assertFails(
      addDoc(collection(como(ADMIN), "viajes", vid, "eventos"), {
        estado: "asignado",
        telefonoAt: Timestamp.now(),
        servidorAt: serverTimestamp(),
        autorUid: ADMIN,
      }),
    );
  });

  it("crea recorrido solo en su viaje", async () => {
    const vA = await sembrarViaje("recA", U1, COND_A, "enCurso");
    const vB = await sembrarViaje("recB", U1, COND_B, "enCurso");
    const punto = {
      lat: 4.6,
      lng: -74.1,
      at: serverTimestamp(),
      expiraEn: Timestamp.fromMillis(Date.now() + 90 * 86_400_000),
    };
    await assertSucceeds(addDoc(collection(como(COND_A), "viajes", vA, "recorrido"), punto));
    await assertFails(addDoc(collection(como(COND_A), "viajes", vB, "recorrido"), punto));
    await assertFails(addDoc(collection(como(COND_A), "viajes", vA, "recorrido"), { ...punto, extra: 1 }));
    const dosAnios = Timestamp.fromMillis(Date.now() + 2 * 365 * 86_400_000);
    await assertFails(addDoc(collection(como(COND_A), "viajes", vA, "recorrido"), { ...punto, expiraEn: dosAnios }));
    const pasado = Timestamp.fromMillis(Date.now() - 60_000);
    await assertFails(addDoc(collection(como(COND_A), "viajes", vA, "recorrido"), { ...punto, expiraEn: pasado }));
  });

  it("escribe y borra su ubicación, sin cambiar sus universidades", async () => {
    const db = como(COND_B);
    const ref = doc(db, "ubicaciones", COND_B);
    const u = { lat: 4.6, lng: -74.1, velocidad: 3, at: serverTimestamp(), universidades: [U1] };
    await assertSucceeds(setDoc(ref, u));
    await assertFails(setDoc(ref, { ...u, universidades: [U1, U2] }));
    await assertFails(updateDoc(ref, { universidades: [U2] }));
    await assertFails(setDoc(doc(db, "ubicaciones", COND_A), u));
    await assertSucceeds(deleteDoc(ref));
  });

  it("actualiza solo enTurno en su documento de conductor", async () => {
    const db = como(COND_A);
    await assertSucceeds(getDoc(doc(db, "conductores", COND_A)));
    await assertSucceeds(updateDoc(doc(db, "conductores", COND_A), { enTurno: true }));
    await assertFails(updateDoc(doc(db, "conductores", COND_A), { universidades: [U1, U2] }));
    await assertFails(updateDoc(doc(db, "conductores", COND_B), { enTurno: true }));
    await assertFails(getDoc(doc(db, "conductores", COND_B)));
  });
});

describe("usuarios y activo", () => {
  it("un usuario desactivado no lee sus viajes", async () => {
    const vid = await sembrarViaje("off", U1, COND_OFF, "asignado");
    await assertFails(getDoc(doc(como(COND_OFF), "viajes", vid)));
    await assertFails(getDocs(query(collection(como(COND_OFF), "viajes"), where("conductorId", "==", COND_OFF))));
  });

  it("cada usuario lee su documento y solo actualiza tokens, aceptoPrivacidadEn y versionPrivacidad", async () => {
    const db = como(COND_A);
    const ref = doc(db, "usuarios", COND_A);
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(updateDoc(ref, { tokens: ["t1"], aceptoPrivacidadEn: serverTimestamp() }));
    await assertSucceeds(updateDoc(ref, { aceptoPrivacidadEn: serverTimestamp(), versionPrivacidad: "borrador-2" }));
    await assertFails(updateDoc(ref, { versionPrivacidad: 7 }));
    await assertFails(updateDoc(ref, { versionPrivacidad: "x".repeat(41) }));
    await assertFails(updateDoc(ref, { rol: "admin" }));
    await assertFails(updateDoc(ref, { universidades: [U1, U2], tokens: [] }));
    await assertFails(getDoc(doc(db, "usuarios", COND_B)));
  });

  it("el admin lee todo y escribe universidades y viajes", async () => {
    const db = como(ADMIN);
    const vid = await sembrarViaje("admin", U2, COND_U2, "asignado");
    await assertSucceeds(getDoc(doc(db, "usuarios", COND_A)));
    await assertSucceeds(getDoc(doc(db, "viajes", vid)));
    await assertSucceeds(updateDoc(doc(db, "viajes", vid), { estado: "cancelado" }));
    await assertSucceeds(updateDoc(doc(db, "universidades", U1), { "tarifas.nights.valorHora": 65000 }));
    await assertSucceeds(getDoc(doc(db, "ubicaciones", COND_U2)));
  });

  it("sin sesión no se lee nada", async () => {
    const db = env.unauthenticatedContext().firestore() as unknown as Firestore;
    await assertFails(getDoc(doc(db, "universidades", U1)));
  });

  it("deniega por defecto una colección desconocida", async () => {
    await assertFails(getDoc(doc(como(ADMIN), "secretos", "x")));
    await assertFails(setDoc(doc(como(ADMIN), "secretos", "x"), { a: 1 }));
  });
});
