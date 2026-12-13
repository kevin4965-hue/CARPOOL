import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { describe, expect, it } from "vitest";
import { enviarA } from "../src/fcm";

process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
if (getApps().length === 0) initializeApp({ projectId: "demo-carpool" });
const db = getFirestore();

function falso(errores: Record<string, string> = {}) {
  const llamadas: any[] = [];
  return {
    llamadas,
    async sendEachForMulticast(m: any) {
      llamadas.push(m);
      return {
        successCount: 0,
        failureCount: 0,
        responses: m.tokens.map((t: string) =>
          errores[t] ? { success: false, error: { code: errores[t] } } : { success: true, messageId: "x" },
        ),
      } as any;
    },
  };
}

const msg = { titulo: "Viaje asignado", cuerpo: "Tienes un viaje", datos: { viajeId: "v1" } };

describe("enviarA", { timeout: 20000 }, () => {
  it("quita de tokens los que FCM marca como inválidos y conserva los válidos", async () => {
    await db.doc("usuarios/f1").set({ activo: true, tokens: ["bueno", "malo", "malo2"] });
    const m = falso({
      malo: "messaging/registration-token-not-registered",
      malo2: "messaging/invalid-registration-token",
    });
    await enviarA(["f1"], msg, m);
    expect(m.llamadas).toHaveLength(1);
    expect(m.llamadas[0].notification).toEqual({ title: "Viaje asignado", body: "Tienes un viaje" });
    expect(m.llamadas[0].data).toEqual({ viajeId: "v1" });
    expect((await db.doc("usuarios/f1").get()).data()!.tokens).toEqual(["bueno"]);
  });

  it("no quita tokens ante otros errores", async () => {
    await db.doc("usuarios/f2").set({ activo: true, tokens: ["a"] });
    await enviarA(["f2"], msg, falso({ a: "messaging/internal-error" }));
    expect((await db.doc("usuarios/f2").get()).data()!.tokens).toEqual(["a"]);
  });

  it("omite usuarios inactivos y no envía si no hay tokens", async () => {
    await db.doc("usuarios/f3").set({ activo: false, tokens: ["x"] });
    await db.doc("usuarios/f4").set({ activo: true, tokens: [] });
    const m = falso();
    await enviarA(["f3", "f4", "no-existe"], msg, m);
    expect(m.llamadas).toHaveLength(0);
  });
});
