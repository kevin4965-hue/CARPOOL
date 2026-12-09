import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getMessaging, type Messaging } from "firebase-admin/messaging";

export interface MensajePush {
  titulo: string;
  cuerpo: string;
  datos?: Record<string, string>;
}

const TOKEN_INVALIDO = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

/** Envía a todos los tokens de los usuarios activos y quita los que FCM marque como inválidos. */
export async function enviarA(
  uids: string[],
  msg: MensajePush,
  messaging: Pick<Messaging, "sendEachForMulticast"> = getMessaging(),
): Promise<void> {
  const db = getFirestore();
  const docs = await Promise.all([...new Set(uids)].map((u) => db.doc(`usuarios/${u}`).get()));
  const tokens: string[] = [];
  const propietarios = new Map<string, string[]>(); // token -> uids que lo tienen
  for (const d of docs) {
    const u = d.data();
    if (!u || u.activo === false) continue;
    for (const t of (u.tokens ?? []) as string[]) {
      if (!propietarios.has(t)) {
        propietarios.set(t, []);
        tokens.push(t);
      }
      propietarios.get(t)!.push(d.id);
    }
  }
  if (tokens.length === 0) return;

  const datos: Record<string, string> = {};
  for (const [k, v] of Object.entries(msg.datos ?? {})) datos[k] = String(v);

  const res = await messaging.sendEachForMulticast({
    tokens,
    notification: { title: msg.titulo, body: msg.cuerpo },
    data: datos,
  });

  const quitar: Promise<unknown>[] = [];
  res.responses.forEach((r, i) => {
    if (r.success || !r.error || !TOKEN_INVALIDO.has(r.error.code)) return;
    for (const uid of propietarios.get(tokens[i])!) {
      quitar.push(db.doc(`usuarios/${uid}`).update({ tokens: FieldValue.arrayRemove(tokens[i]) }));
    }
  });
  await Promise.all(quitar);
}
