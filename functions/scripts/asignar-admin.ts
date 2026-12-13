// Uso: GOOGLE_APPLICATION_CREDENTIALS=.secrets/cuenta.json npx tsx scripts/asignar-admin.ts <email>
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";

async function main(): Promise<void> {
  const email = process.argv[2];
  if (!email) {
    console.error("Uso: npx tsx scripts/asignar-admin.ts <email>");
    process.exit(1);
  }
  initializeApp();
  const auth = getAuth();
  let user;
  try {
    user = await auth.getUserByEmail(email);
  } catch {
    console.error(`No existe un usuario con el correo ${email}. Créelo primero en la consola de Firebase.`);
    process.exit(1);
  }
  await auth.setCustomUserClaims(user.uid, { rol: "admin", unis: [] });
  await getFirestore().doc(`usuarios/${user.uid}`).set({
    rol: "admin",
    nombre: user.displayName || email,
    universidades: [],
    activo: true,
    tokens: [],
    orgId: "principal",
  }, { merge: true });
  console.log(
    `Listo: ${email} (uid ${user.uid}) ahora es administrador. Debe volver a iniciar sesión para que el cambio surta efecto.`,
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
