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

/** Lógica de alta; `db` es inyectable para probar la limpieza de huérfanos. */
export async function crearUsuarioLogica(
  d: Record<string, unknown>,
  db: FirebaseFirestore.Firestore = getFirestore(),
): Promise<{ uid: string }> {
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
  if (d.telefono !== undefined && typeof d.telefono !== "string") {
    throw new HttpsError("invalid-argument", "El teléfono debe ser texto.");
  }
  let vehiculo: Record<string, unknown> | null = null;
  if (d.rol === "conductor") {
    const v = d.vehiculo as Record<string, unknown> | undefined;
    if (!v || typeof v !== "object" || !texto(v.placa)) {
      throw new HttpsError("invalid-argument", "El vehículo debe incluir la placa.");
    }
    if (typeof v.cupos !== "number" || !Number.isInteger(v.cupos) || v.cupos <= 0) {
      throw new HttpsError("invalid-argument", "Los cupos del vehículo deben ser un entero positivo.");
    }
    for (const c of ["marca", "modelo", "color"]) {
      if (v[c] !== undefined && typeof v[c] !== "string") {
        throw new HttpsError("invalid-argument", `El campo ${c} del vehículo debe ser texto.`);
      }
    }
    vehiculo = {
      placa: v.placa, marca: v.marca ?? "", modelo: v.modelo ?? "", color: v.color ?? "", cupos: v.cupos,
    };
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
    const batch = db.batch();
    batch.set(db.doc(`usuarios/${uid}`), {
      rol, nombre, universidades, activo: true, tokens: [], orgId: ORG,
    });
    if (rol === "conductor") {
      batch.set(db.doc(`conductores/${uid}`), {
        nombre,
        telefono: d.telefono ?? "",
        vehiculo,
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
}

export const crearUsuario = onCall(async (request) => {
  exigirAdmin(request);
  return crearUsuarioLogica((request.data ?? {}) as Record<string, unknown>);
});

/**
 * Quita al conductor desactivado de los horarios donde es el conductor
 * habitual; `alCambiarHorario` deja entonces sus viajes futuros intactos en
 * `pendiente` para reasignarlos.
 */
async function quitarDeHorarios(db: FirebaseFirestore.Firestore, uid: string): Promise<void> {
  const hs = await db.collection("horarios").where("conductorId", "==", uid).get();
  for (let i = 0; i < hs.docs.length; i += 400) {
    const batch = db.batch();
    for (const d of hs.docs.slice(i, i + 400)) batch.update(d.ref, { conductorId: null });
    await batch.commit();
  }
}

export const cambiarActivo = onCall(async (request) => {
  exigirAdmin(request);
  const { uid, activo } = (request.data ?? {}) as { uid?: unknown; activo?: unknown };
  if (!texto(uid)) throw new HttpsError("invalid-argument", "Falta el identificador del usuario.");
  if (typeof activo !== "boolean") {
    throw new HttpsError("invalid-argument", "El campo activo debe ser verdadero o falso.");
  }

  const auth = getAuth();
  const db = getFirestore();
  const usuarioRef = db.doc(`usuarios/${uid}`);
  const doc = await usuarioRef.get();
  if (!doc.exists) throw new HttpsError("not-found", "El usuario no existe.");
  if (doc.data()!.rol === "admin") {
    throw new HttpsError("failed-precondition", "No se puede cambiar el estado de un administrador.");
  }

  // Orden: primero Firestore (tokens y activo), luego revocar sesiones y por último
  // deshabilitar/habilitar en Auth. Todos los pasos son idempotentes: si uno falla,
  // reintentar la misma llamada converge al estado deseado.
  const cambios: Record<string, unknown> = { activo };
  if (!activo) cambios.tokens = [];
  await usuarioRef.update(cambios);
  const cond = db.doc(`conductores/${uid}`);
  if ((await cond.get()).exists) {
    if (activo) {
      await cond.update({ activo });
    } else {
      // Fuera de turno y sin ubicación: desaparece del mapa en vivo.
      await cond.update({ activo, enTurno: false });
      await db.doc(`ubicaciones/${uid}`).delete();
      await quitarDeHorarios(db, uid);
    }
  }
  if (!activo) await auth.revokeRefreshTokens(uid);
  try {
    await auth.updateUser(uid, { disabled: !activo });
  } catch (e) {
    if ((e as { code?: string }).code === "auth/user-not-found") {
      throw new HttpsError("not-found", "El usuario no existe en Auth.");
    }
    throw new HttpsError("internal", "No se pudo actualizar el usuario.");
  }
  return { ok: true };
});

export const cambiarUniversidades = onCall(async (request) => {
  exigirAdmin(request);
  const { uid, universidades } = (request.data ?? {}) as { uid?: unknown; universidades?: unknown };
  if (!texto(uid)) throw new HttpsError("invalid-argument", "Falta el identificador del usuario.");
  if (!Array.isArray(universidades) || universidades.length === 0 || !universidades.every((u) => texto(u))) {
    throw new HttpsError("invalid-argument", "Debe indicar al menos una universidad.");
  }
  const unis = [...new Set(universidades as string[])];

  const auth = getAuth();
  const db = getFirestore();
  const usuarioRef = db.doc(`usuarios/${uid}`);
  const doc = await usuarioRef.get();
  if (!doc.exists) throw new HttpsError("not-found", "El usuario no existe.");
  const rol = doc.data()!.rol;
  if (rol === "admin") {
    throw new HttpsError("failed-precondition", "No se pueden cambiar las universidades de un administrador.");
  }

  // Claims primero (conservando el rol), luego documentos; revocar al final para
  // que los nuevos claims apliquen en el siguiente refresco del token.
  try {
    const actual = (await auth.getUser(uid)).customClaims ?? {};
    await auth.setCustomUserClaims(uid, { ...actual, rol, unis });
  } catch (e) {
    if ((e as { code?: string }).code === "auth/user-not-found") {
      throw new HttpsError("not-found", "El usuario no existe en Auth.");
    }
    throw new HttpsError("internal", "No se pudo actualizar el usuario.");
  }
  await usuarioRef.update({ universidades: unis });
  const cond = db.doc(`conductores/${uid}`);
  if ((await cond.get()).exists) await cond.update({ universidades: unis });
  await auth.revokeRefreshTokens(uid);
  return { ok: true };
});
