import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, setDoc, type Firestore } from "firebase/firestore";
import { getMetadata, ref, uploadBytes, type FirebaseStorage } from "firebase/storage";
import { afterAll, beforeAll, describe, it } from "vitest";

// Ids únicos por corrida: el emulador de Firestore se comparte con otras pruebas.
const R = Math.random().toString(36).slice(2, 8);
const ADMIN = `admin${R}`;
const ADMIN_OFF = `adminOff${R}`;
const DESP = `desp${R}`;
const DESP_OFF = `despOff${R}`;
const COND = `cond${R}`;

const claims: Record<string, { rol: string; unis: string[] }> = {
  [ADMIN]: { rol: "admin", unis: [] },
  [ADMIN_OFF]: { rol: "admin", unis: [] },
  [DESP]: { rol: "despachador", unis: ["u1"] },
  [DESP_OFF]: { rol: "despachador", unis: ["u1"] },
  [COND]: { rol: "conductor", unis: ["u1"] },
};

let env: RulesTestEnvironment;

function como(uid: string): FirebaseStorage {
  return env.authenticatedContext(uid, claims[uid]).storage() as unknown as FirebaseStorage;
}

const jpg = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0]);
const foto = (uid: string, nombre = `${COND}.jpg`) => ref(como(uid), `conductores/${nombre}`);

beforeAll(async () => {
  const [fsHost, fsPort] = (process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080").split(":");
  const [stHost, stPort] = (process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? "127.0.0.1:9199").split(":");
  env = await initializeTestEnvironment({
    projectId: "demo-carpool",
    firestore: {
      host: fsHost,
      port: Number(fsPort),
      rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8"),
    },
    storage: {
      host: stHost,
      port: Number(stPort),
      rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8"),
    },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    const usuario = (rol: string, activo: boolean) => ({ rol, nombre: "x", universidades: [], activo, tokens: [] });
    await setDoc(doc(db, "usuarios", ADMIN), usuario("admin", true));
    await setDoc(doc(db, "usuarios", ADMIN_OFF), usuario("admin", false));
    await setDoc(doc(db, "usuarios", DESP), usuario("despachador", true));
    await setDoc(doc(db, "usuarios", DESP_OFF), usuario("despachador", false));
    await setDoc(doc(db, "usuarios", COND), usuario("conductor", true));
  });
});

afterAll(async () => {
  await env?.cleanup();
});

describe("storage: fotos de conductores", () => {
  it("el admin activo sube un JPG y el despachador activo lo lee", async () => {
    await assertSucceeds(uploadBytes(foto(ADMIN), jpg, { contentType: "image/jpeg" }));
    await assertSucceeds(getMetadata(foto(ADMIN)));
    await assertSucceeds(getMetadata(foto(DESP)));
  });

  it("el despachador y el conductor no suben; el conductor no lee", async () => {
    await assertFails(uploadBytes(foto(DESP, `otro${R}.jpg`), jpg, { contentType: "image/jpeg" }));
    await assertFails(uploadBytes(foto(COND, `otro${R}.jpg`), jpg, { contentType: "image/jpeg" }));
    await assertFails(getMetadata(foto(COND)));
  });

  it("un admin o despachador desactivado no escribe ni lee", async () => {
    await assertFails(uploadBytes(foto(ADMIN_OFF, `off${R}.jpg`), jpg, { contentType: "image/jpeg" }));
    await assertFails(getMetadata(foto(DESP_OFF)));
  });

  it("rechaza nombre, tipo o tamaño no permitidos", async () => {
    await assertFails(uploadBytes(foto(ADMIN, `mal nombre${R}.png`), jpg, { contentType: "image/png" }));
    await assertFails(uploadBytes(foto(ADMIN, `texto${R}.jpg`), jpg, { contentType: "text/plain" }));
    const grande = new Uint8Array(2 * 1024 * 1024 + 1);
    await assertFails(uploadBytes(foto(ADMIN, `grande${R}.jpg`), grande, { contentType: "image/jpeg" }));
  });

  it("sin sesión no se lee", async () => {
    const anon = env.unauthenticatedContext().storage() as unknown as FirebaseStorage;
    await assertFails(getMetadata(ref(anon, `conductores/${COND}.jpg`)));
  });
});
