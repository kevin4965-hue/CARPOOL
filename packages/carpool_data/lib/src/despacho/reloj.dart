import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cada cuánto se recalculan las vistas que dependen de la hora.
const intervaloPulso = Duration(seconds: 20);

/// Pulso periódico. Las vistas que dependen de la hora («sin señal», alertas
/// de 15 min, cambio de día a medianoche) lo observan para recalcularse
/// aunque no llegue ningún snapshot nuevo. Las pruebas pueden sustituirlo.
final pulsoProvider = StreamProvider.autoDispose<int>(
  (ref) => Stream.periodic(intervaloPulso, (i) => i),
);
