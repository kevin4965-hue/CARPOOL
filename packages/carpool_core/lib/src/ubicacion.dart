/// Segundos sin posición a partir de los cuales un conductor está «sin señal».
const int segundosSinSenal = 180;

/// `true` si la última posición tiene más de 180 s respecto de [ahora].
bool sinSenal(DateTime ultima, DateTime ahora) =>
    ahora.difference(ultima).inSeconds > segundosSinSenal;

/// Decide si la app del conductor debe enviar su posición ahora.
///
/// Envía si no hay envío previo; en movimiento (`velocidadMs >= 1.5`) cada
/// 15 s o más; detenido, cada 60 s o más.
bool debeEnviarUbicacion({
  DateTime? ultimoEnvio,
  required DateTime ahora,
  required double velocidadMs,
}) {
  if (ultimoEnvio == null) return true;
  final pasados = ahora.difference(ultimoEnvio).inSeconds;
  return pasados >= (velocidadMs >= 1.5 ? 15 : 60);
}
