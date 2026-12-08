import { initializeApp, getApps } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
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

const nuevo = (extra: Record<string, unknown> = {}) => ({
  email: "cond1@test.co", password: "secreto-123", nombre: "Pedro", rol: "conductor",
  universidades: ["uni1"], telefono: "300", vehiculo: "Kia ABC123", ...extra,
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
    for (const mala of [{ email: "no" }, { password: "corta" }, { rol: "admin" }, { universidades: [] }]) {
      const r = await llamar("crearUsuario", admin, nuevo(mala));
      expect(r.body.error.status).toBe("INVALID_ARGUMENT");
    }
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
      nombre: "Pedro", telefono: "300", vehiculo: "Kia ABC123", universidades: ["uni1"],
      enTurno: false, activo: true, orgId: "principal", fotoUrl: null,
    });

    await db.doc(`usuarios/${uid}`).update({ tokens: ["t1"] });
    const d = await llamar("cambiarActivo", admin, { uid, activo: false });
    expect(d.body.result).toEqual({ ok: true });
    expect((await auth.getUser(uid)).disabled).toBe(true);
    const doc = (await db.doc(`usuarios/${uid}`).get()).data()!;
    expect(doc.activo).toBe(false);
    expect(doc.tokens).toEqual([]);
    expect((await db.doc(`conductores/${uid}`).get()).data()!.activo).toBe(false);

    await llamar("cambiarActivo", admin, { uid, activo: true });
    expect((await auth.getUser(uid)).disabled).toBe(false);
    expect((await db.doc(`conductores/${uid}`).get()).data()!.activo).toBe(true);
  });

  it("cambiarActivo lo rechaza un despachador", async () => {
    const r = await llamar("cambiarActivo", despachador, { uid: "x", activo: false });
    expect(r.body.error.status).toBe("PERMISSION_DENIED");
  });
});
