import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall, type CallableRequest } from "firebase-functions/v2/https";

const ORG = "principal";

function exigirAdmin(request: CallableRequest): void {
  if (request.auth?.token.rol !== "admin") {
    throw new HttpsError("permission-denied", "Solo un administrador puede realizar esta acción.");
  }
}

function texto(v: unknown): v is string {
  return typeof v === "string" && v.trim().length > 0;
}

export const crearUsuario = onCall(async (request) => {
  exigirAdmin(request);
  const d = (request.data ?? {}) as Record<string, unknown>;
  if (typeof d.email !== "string" || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(d.email)) {
    throw new HttpsError("invalid-argument", "El correo electrónico no es válido.");
  }
  if (typeof d.password !== "string" || d.password.length < 8) {
    throw new HttpsError("invalid-argument", "La contraseña debe tener al menos 8 caracteres.");
  }
  if (!texto(d.nombre)) throw new HttpsError("invalid-argument", "El nombre es obligatorio.");
  if (d.rol !== "despachador" && d.rol !== "conductor") {
    throw new HttpsError("invalid-argument", "El rol debe ser despachador o conductor.");
  }
  if (
    !Array.isArray(d.universidades) ||
    d.universidades.length === 0 ||
    !d.universidades.every((u) => texto(u))
  ) {
    throw new HttpsError("invalid-argument", "Debe indicar al menos una universidad.");
  }
  const { email, password, nombre, rol } = d as { email: string; password: string; nombre: string; rol: string };
  const universidades = d.universidades as string[];

  const auth = getAuth();
  let uid: string;
  try {
    uid = (await auth.createUser({ email, password, displayName: nombre })).uid;
  } catch (e) {
    const code = (e as { code?: string }).code;
    if (code === "auth/email-already-exists") {
      throw new HttpsError("already-exists", "Ya existe un usuario con ese correo.");
    }
    throw new HttpsError("internal", "No se pudo crear el usuario.");
  }

  try {
    await auth.setCustomUserClaims(uid, { rol, unis: universidades });
    const db = getFirestore();
    const batch = db.batch();
    batch.set(db.doc(`usuarios/${uid}`), {
      rol, nombre, universidades, activo: true, tokens: [], orgId: ORG,
    });
    if (rol === "conductor") {
      batch.set(db.doc(`conductores/${uid}`), {
        nombre,
        telefono: d.telefono ?? "",
        vehiculo: d.vehiculo ?? "",
        universidades,
        enTurno: false,
        activo: true,
        orgId: ORG,
        fotoUrl: null,
      });
    }
    await batch.commit();
  } catch {
    await auth.deleteUser(uid).catch(() => undefined);
    throw new HttpsError("internal", "No se pudo guardar el usuario; no se creó la cuenta.");
  }
  return { uid };
});

export const cambiarActivo = onCall(async (request) => {
  exigirAdmin(request);
  const { uid, activo } = (request.data ?? {}) as { uid?: unknown; activo?: unknown };
  if (!texto(uid)) throw new HttpsError("invalid-argument", "Falta el identificador del usuario.");
  if (typeof activo !== "boolean") {
    throw new HttpsError("invalid-argument", "El campo activo debe ser verdadero o falso.");
  }

  const auth = getAuth();
  const db = getFirestore();
  try {
    await auth.updateUser(uid, { disabled: !activo });
  } catch (e) {
    if ((e as { code?: string }).code === "auth/user-not-found") {
      throw new HttpsError("not-found", "El usuario no existe.");
    }
    throw new HttpsError("internal", "No se pudo actualizar el usuario.");
  }
  const cambios: Record<string, unknown> = { activo };
  if (!activo) cambios.tokens = [];
  await db.doc(`usuarios/${uid}`).set(cambios, { merge: true });
  const cond = db.doc(`conductores/${uid}`);
  if ((await cond.get()).exists) await cond.update({ activo });
  if (!activo) await auth.revokeRefreshTokens(uid);
  return { ok: true };
});
