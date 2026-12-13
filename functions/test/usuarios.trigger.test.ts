import { initializeApp, getApps } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { crearUsuarioLogica } from "../src/usuarios";
import { beforeAll, describe, expect, it } from "vitest";

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
if (getApps().length === 0) initializeApp({ projectId: "demo-carpool" });
const db = getFirestore();
const auth = getAuth();

const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1`;
const FN = "http://127.0.0.1:5001/demo-carpool/us-east1";

async function tokenDe(email: string, password: string): Promise<string> {
  const r = await fetch(`${AUTH}/accounts:signInWithPassword?key=fake`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  return ((await r.json()) as any).idToken;
}

async function usuarioConRol(email: string, rol: string): Promise<string> {
  const u = await auth.createUser({ email, password: "clave-12345" });
  await auth.setCustomUserClaims(u.uid, { rol, unis: [] });
  return tokenDe(email, "clave-12345");
}

async function llamar(fn: string, token: string, data: unknown) {
  const r = await fetch(`${FN}/${fn}`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${token}` },
    body: JSON.stringify({ data }),
  });
  return { status: r.status, body: (await r.json()) as any };
}

const VEH = { placa: "ABC123", marca: "Kia", modelo: "Picanto", color: "Rojo", cupos: 4 };
const nuevo = (extra: Record<string, unknown> = {}) => ({
  email: "cond1@test.co", password: "secreto-123", nombre: "Pedro", rol: "conductor",
  universidades: ["uni1"], telefono: "300", vehiculo: VEH, ...extra,
});

describe("callables de usuarios", { timeout: 60000 }, () => {
  let admin: string;
  let despachador: string;

  beforeAll(async () => {
    await new Promise((r) => setTimeout(r, 1500));
    admin = await usuarioConRol("admin@test.co", "admin");
    despachador = await usuarioConRol("desp@test.co", "despachador");
  });

  it("un despachador recibe permission-denied", async () => {
    const r = await llamar("crearUsuario", despachador, nuevo());
    expect(r.body.error.status).toBe("PERMISSION_DENIED");
  });

  it("valida las entradas", async () => {
    for (const mala of [{ email: "no" }, { password: "corta" }, { rol: "admin" }, { universidades: [] },
      { vehiculo: "Kia" }, { vehiculo: { ...VEH, placa: "" } }, { vehiculo: { ...VEH, cupos: 0 } },
      { vehiculo: { ...VEH, cupos: "4" } }, { telefono: 300 }]) {
      const r = await llamar("crearUsuario", admin, nuevo(mala));
      expect(r.body.error.status).toBe("INVALID_ARGUMENT");
    }
    const email = (nuevo() as any).email;
    await expect(auth.getUserByEmail(email)).rejects.toThrow();
  });

  it("el admin crea un conductor con claims, usuarios y conductores; luego lo desactiva", async () => {
    const r = await llamar("crearUsuario", admin, nuevo());
    const uid = r.body.result.uid as string;
    const u = await auth.getUser(uid);
    expect(u.customClaims).toEqual({ rol: "conductor", unis: ["uni1"] });
    expect((await db.doc(`usuarios/${uid}`).get()).data()).toEqual({
      rol: "conductor", nombre: "Pedro", universidades: ["uni1"], activo: true, tokens: [], orgId: "principal",
    });
    expect((await db.doc(`conductores/${uid}`).get()).data()).toEqual({
      nombre: "Pedro", telefono: "300", vehiculo: VEH, universidades: ["uni1"],
      enTurno: false, activo: true, orgId: "principal", fotoUrl: null,
    });

    await db.doc(`usuarios/${uid}`).update({ tokens: ["t1"] });
    await db.doc(`conductores/${uid}`).update({ enTurno: true });
    await db.doc(`ubicaciones/${uid}`).set({ lat: 4.6, lng: -74.1, velocidad: 0, universidades: ["uni1"] });
    const antes = (await auth.getUser(uid)).tokensValidAfterTime;
    await new Promise((r) => setTimeout(r, 1200)); // resolución de 1 s
    const d = await llamar("cambiarActivo", admin, { uid, activo: false });
    expect(d.body.result).toEqual({ ok: true });
    expect((await auth.getUser(uid)).disabled).toBe(true);
    const doc = (await db.doc(`usuarios/${uid}`).get()).data()!;
    expect(doc.activo).toBe(false);
    expect(doc.tokens).toEqual([]);
    expect((await db.doc(`conductores/${uid}`).get()).data()).toMatchObject({ activo: false, enTurno: false });
    expect((await db.doc(`ubicaciones/${uid}`).get()).exists).toBe(false);

    const despues = (await auth.getUser(uid)).tokensValidAfterTime;
    expect(new Date(despues!).getTime()).toBeGreaterThan(new Date(antes!).getTime());

    await llamar("cambiarActivo", admin, { uid, activo: true });
    expect((await auth.getUser(uid)).disabled).toBe(false);
    expect((await db.doc(`conductores/${uid}`).get()).data()!.activo).toBe(true);
  });

  it("desactivar a un conductor lo quita de sus horarios", async () => {
    const r = await llamar("crearUsuario", admin, nuevo({ email: "cond-hor@test.co" }));
    const uid = r.body.result.uid as string;
    await db.doc("horarios/hDesact").set({ universidadId: "uni1", estudianteIds: [], dias: [1], conductorId: uid, pausado: true });
    await db.doc("horarios/hOtro").set({ universidadId: "uni1", estudianteIds: [], dias: [1], conductorId: "otro", pausado: true });
    const d = await llamar("cambiarActivo", admin, { uid, activo: false });
    expect(d.body.result).toEqual({ ok: true });
    expect((await db.doc("horarios/hDesact").get()).data()!.conductorId).toBeNull();
    expect((await db.doc("horarios/hOtro").get()).data()!.conductorId).toBe("otro");
  });

  it("cambiarActivo lo rechaza un despachador", async () => {
    const r = await llamar("cambiarActivo", despachador, { uid: "x", activo: false });
    expect(r.body.error.status).toBe("PERMISSION_DENIED");
  });

  it("cambiarActivo rechaza uid sin documento y no crea documentos sueltos", async () => {
    const r = await llamar("cambiarActivo", admin, { uid: "fantasma", activo: false });
    expect(r.body.error.status).toBe("NOT_FOUND");
    expect((await db.doc("usuarios/fantasma").get()).exists).toBe(false);
  });

  it("cambiarActivo rechaza desactivar a un administrador", async () => {
    const uid = (await auth.getUserByEmail("admin@test.co")).uid;
    await db.doc(`usuarios/${uid}`).set({ rol: "admin", activo: true, tokens: [] });
    const r = await llamar("cambiarActivo", admin, { uid, activo: false });
    expect(r.body.error.status).toBe("FAILED_PRECONDITION");
    expect((await auth.getUser(uid)).disabled).toBe(false);
  });

  it("cambiarUniversidades actualiza claims y documentos de un conductor", async () => {
    const r = await llamar("crearUsuario", admin, nuevo({ email: "cond2@test.co" }));
    const uid = r.body.result.uid as string;
    const c = await llamar("cambiarUniversidades", admin, { uid, universidades: ["uni2", "uni3"] });
    expect(c.body.result).toEqual({ ok: true });
    expect((await auth.getUser(uid)).customClaims).toEqual({ rol: "conductor", unis: ["uni2", "uni3"] });
    expect((await db.doc(`usuarios/${uid}`).get()).data()!.universidades).toEqual(["uni2", "uni3"]);
    expect((await db.doc(`conductores/${uid}`).get()).data()!.universidades).toEqual(["uni2", "uni3"]);
  });

  it("cambiarUniversidades en un despachador no crea conductores/{uid}", async () => {
    const r = await llamar("crearUsuario", admin, nuevo({ email: "desp2@test.co", rol: "despachador" }));
    const uid = r.body.result.uid as string;
    await llamar("cambiarUniversidades", admin, { uid, universidades: ["uni9"] });
    expect((await auth.getUser(uid)).customClaims).toEqual({ rol: "despachador", unis: ["uni9"] });
    expect((await db.doc(`conductores/${uid}`).get()).exists).toBe(false);
  });

  it("cambiarUniversidades: despachador denegado, validaciones, not-found y admin", async () => {
    expect((await llamar("cambiarUniversidades", despachador, { uid: "x", universidades: ["a"] }))
      .body.error.status).toBe("PERMISSION_DENIED");
    expect((await llamar("cambiarUniversidades", admin, { uid: "x", universidades: [] }))
      .body.error.status).toBe("INVALID_ARGUMENT");
    expect((await llamar("cambiarUniversidades", admin, { uid: "fantasma2", universidades: ["a"] }))
      .body.error.status).toBe("NOT_FOUND");
    const uid = (await auth.getUserByEmail("admin@test.co")).uid;
    await db.doc(`usuarios/${uid}`).set({ rol: "admin", activo: true, tokens: [] });
    expect((await llamar("cambiarUniversidades", admin, { uid, universidades: ["a"] }))
      .body.error.status).toBe("FAILED_PRECONDITION");
  });

  it("si Firestore falla tras crear en Auth, se borra el usuario de Auth", async () => {
    const dbRoto = { batch: () => { throw new Error("falla"); }, doc: () => ({}) } as any;
    await expect(crearUsuarioLogica(nuevo({ email: "huerfano@test.co" }), dbRoto)).rejects.toMatchObject({
      code: "internal",
    });
    await expect(auth.getUserByEmail("huerfano@test.co")).rejects.toThrow();
  });
});
