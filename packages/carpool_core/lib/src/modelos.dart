// Modelos inmutables del dominio. Las fechas con hora son `DateTime` UTC;
// `carpool_data` las convierte a/desde `Timestamp`. Los campos de solo fecha
// son `String` "yyyy-MM-dd" y `horaRecogida` es "HH:mm".

enum EstadoViaje {
  pendiente,
  asignado,
  enCamino,
  enElPunto,
  enCurso,
  enEspera,
  finalizado,
  cancelado,
}

enum Servicio { estudiantes, nights, airports }

enum TipoViaje { fijo, aPedido }

enum Plan { semestral, mensualidad, porViaje }

enum MetodoPago {
  efectivo,
  nequi,
  daviplata,
  transferencia,
  tarjeta,
  mensualidad,
  semestral,
}

enum EstadoPago { pendiente, pagado }

enum Rol { admin, despachador, conductor }

enum EstadoConductor { fueraDeTurno, disponible, asignado, enViaje }

const String orgPorDefecto = 'principal';

// --- ayudantes internos ----------------------------------------------------

typedef Mapa = Map<String, dynamic>;

T _enumDe<T extends Enum>(List<T> valores, Object? nombre) =>
    valores.byName(nombre! as String);

T? _enumOpc<T extends Enum>(List<T> valores, Object? nombre) =>
    nombre == null ? null : valores.byName(nombre as String);

DateTime _fecha(Object? v) {
  if (v is DateTime) return v.toUtc();
  if (v is String) return DateTime.parse(v).toUtc();
  throw FormatException('Fecha inválida: $v');
}

DateTime? _fechaOpc(Object? v) => v == null ? null : _fecha(v);

double _num(Object? v) => (v! as num).toDouble();

Mapa _mapa(Object? v) => Map<String, dynamic>.from(v! as Map);

List<String> _textos(Object? v) =>
    v == null ? const [] : List<String>.from(v as List);

bool _igual(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_igual(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_igual(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _hash(Object? o) {
  if (o is Map) {
    var h = 0;
    for (final e in o.entries) {
      h ^= Object.hash(e.key, _hash(e.value));
    }
    return h;
  }
  if (o is List) return Object.hashAll(o.map(_hash));
  return o.hashCode;
}

/// Igualdad por valor basada en [datosIgualdad] (por defecto `toMap()`).
abstract class _Valor {
  const _Valor();

  Mapa toMap();

  Mapa get datosIgualdad => toMap();

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      _igual(datosIgualdad, (other as _Valor).datosIgualdad);

  @override
  int get hashCode => Object.hash(runtimeType, _hash(datosIgualdad));

  @override
  String toString() => '$runtimeType($datosIgualdad)';
}

// --- lugares y ubicación ---------------------------------------------------

class Coordenada extends _Valor {
  const Coordenada({required this.lat, required this.lng});

  factory Coordenada.fromMap(Mapa m) =>
      Coordenada(lat: _num(m['lat']), lng: _num(m['lng']));

  final double lat;
  final double lng;

  @override
  Mapa toMap() => {'lat': lat, 'lng': lng};
}

class Lugar extends _Valor {
  const Lugar({
    required this.texto,
    required this.lat,
    required this.lng,
    this.etiqueta,
  });

  factory Lugar.fromMap(Mapa m) => Lugar(
        texto: m['texto'] as String,
        lat: _num(m['lat']),
        lng: _num(m['lng']),
        etiqueta: m['etiqueta'] as String?,
      );

  final String texto;
  final double lat;
  final double lng;
  final String? etiqueta;

  @override
  Mapa toMap() => {
        'texto': texto,
        'lat': lat,
        'lng': lng,
        if (etiqueta != null) 'etiqueta': etiqueta,
      };
}

/// Última posición del conductor (`ubicaciones/{uid}`).
class Ubicacion extends _Valor {
  const Ubicacion({
    required this.conductorId,
    required this.lat,
    required this.lng,
    required this.velocidad,
    required this.at,
    this.universidades = const [],
  });

  factory Ubicacion.fromMap(Mapa m, {String? id}) => Ubicacion(
        conductorId: id ?? m['conductorId'] as String,
        lat: _num(m['lat']),
        lng: _num(m['lng']),
        velocidad: _num(m['velocidad'] ?? 0),
        at: _fecha(m['at']),
        universidades: _textos(m['universidades']),
      );

  final String conductorId;
  final double lat;
  final double lng;
  final double velocidad;
  final DateTime at;
  final List<String> universidades;

  @override
  Mapa toMap() => {
        'lat': lat,
        'lng': lng,
        'velocidad': velocidad,
        'at': at,
        'universidades': universidades,
      };

  @override
  Mapa get datosIgualdad => {'conductorId': conductorId, ...toMap()};
}

// --- tarifas y universidad -------------------------------------------------

class TarifaNights extends _Valor {
  const TarifaNights({required this.valorHora, required this.valorMinutoExtra});

  factory TarifaNights.fromMap(Mapa m) => TarifaNights(
        valorHora: (m['valorHora'] as num).toInt(),
        valorMinutoExtra: (m['valorMinutoExtra'] as num).toInt(),
      );

  final int valorHora;
  final int valorMinutoExtra;

  @override
  Mapa toMap() =>
      {'valorHora': valorHora, 'valorMinutoExtra': valorMinutoExtra};
}

class TarifaAirports extends _Valor {
  const TarifaAirports(
      {required this.semana, required this.finDeSemanaYFestivo});

  factory TarifaAirports.fromMap(Mapa m) => TarifaAirports(
        semana: (m['semana'] as num).toInt(),
        finDeSemanaYFestivo: (m['finDeSemanaYFestivo'] as num).toInt(),
      );

  final int semana;
  final int finDeSemanaYFestivo;

  @override
  Mapa toMap() =>
      {'semana': semana, 'finDeSemanaYFestivo': finDeSemanaYFestivo};
}

class TarifaEstudiantes extends _Valor {
  const TarifaEstudiantes({required this.trayectoPorDefecto});

  factory TarifaEstudiantes.fromMap(Mapa m) => TarifaEstudiantes(
        trayectoPorDefecto: (m['trayectoPorDefecto'] as num).toInt(),
      );

  final int trayectoPorDefecto;

  @override
  Mapa toMap() => {'trayectoPorDefecto': trayectoPorDefecto};
}

class Tarifas extends _Valor {
  const Tarifas({
    required this.nights,
    required this.airports,
    required this.estudiantes,
  });

  factory Tarifas.fromMap(Mapa m) => Tarifas(
        nights: TarifaNights.fromMap(_mapa(m['nights'])),
        airports: TarifaAirports.fromMap(_mapa(m['airports'])),
        estudiantes: TarifaEstudiantes.fromMap(_mapa(m['estudiantes'])),
      );

  static const Tarifas iniciales = Tarifas(
    nights: TarifaNights(valorHora: 60000, valorMinutoExtra: 1000),
    airports: TarifaAirports(semana: 70000, finDeSemanaYFestivo: 80000),
    estudiantes: TarifaEstudiantes(trayectoPorDefecto: 0),
  );

  final TarifaNights nights;
  final TarifaAirports airports;
  final TarifaEstudiantes estudiantes;

  @override
  Mapa toMap() => {
        'nights': nights.toMap(),
        'airports': airports.toMap(),
        'estudiantes': estudiantes.toMap(),
      };
}

class Universidad extends _Valor {
  const Universidad({
    required this.id,
    this.orgId = orgPorDefecto,
    required this.nombre,
    required this.ciudad,
    required this.dominioCorreo,
    required this.campus,
    this.tarifas = Tarifas.iniciales,
  });

  factory Universidad.fromMap(Mapa m, {String? id}) => Universidad(
        id: id ?? m['id'] as String,
        orgId: m['orgId'] as String? ?? orgPorDefecto,
        nombre: m['nombre'] as String,
        ciudad: m['ciudad'] as String? ?? '',
        dominioCorreo: m['dominioCorreo'] as String? ?? '',
        campus: Coordenada.fromMap(_mapa(m['campus'])),
        tarifas: m['tarifas'] == null
            ? Tarifas.iniciales
            : Tarifas.fromMap(_mapa(m['tarifas'])),
      );

  final String id;
  final String orgId;
  final String nombre;
  final String ciudad;
  final String dominioCorreo;
  final Coordenada campus;
  final Tarifas tarifas;

  @override
  Mapa toMap() => {
        'orgId': orgId,
        'nombre': nombre,
        'ciudad': ciudad,
        'dominioCorreo': dominioCorreo,
        'campus': campus.toMap(),
        'tarifas': tarifas.toMap(),
      };

  @override
  Mapa get datosIgualdad => {'id': id, ...toMap()};
}

// --- personas --------------------------------------------------------------

class Estudiante extends _Valor {
  const Estudiante({
    required this.id,
    this.orgId = orgPorDefecto,
    required this.universidadId,
    required this.nombre,
    required this.telefono,
    this.direcciones = const [],
    this.notas = '',
    this.plan = Plan.porViaje,
    this.planHasta,
    this.metodoPagoHabitual,
    this.autorizoDatosEn,
    this.activo = true,
  });

  factory Estudiante.fromMap(Mapa m, {String? id}) => Estudiante(
        id: id ?? m['id'] as String,
        orgId: m['orgId'] as String? ?? orgPorDefecto,
        universidadId: m['universidadId'] as String,
        nombre: m['nombre'] as String,
        telefono: m['telefono'] as String? ?? '',
        direcciones: [
          for (final d in (m['direcciones'] as List? ?? const []))
            Lugar.fromMap(_mapa(d)),
        ],
        notas: m['notas'] as String? ?? '',
        plan: _enumOpc(Plan.values, m['plan']) ?? Plan.porViaje,
        planHasta: m['planHasta'] as String?,
        metodoPagoHabitual:
            _enumOpc(MetodoPago.values, m['metodoPagoHabitual']),
        autorizoDatosEn: _fechaOpc(m['autorizoDatosEn']),
        activo: m['activo'] as bool? ?? true,
      );

  final String id;
  final String orgId;
  final String universidadId;
  final String nombre;
  final String telefono;
  final List<Lugar> direcciones;
  final String notas;
  final Plan plan;
  final String? planHasta;
  final MetodoPago? metodoPagoHabitual;
  final DateTime? autorizoDatosEn;
  final bool activo;

  @override
  Mapa toMap() => {
        'orgId': orgId,
        'universidadId': universidadId,
        'nombre': nombre,
        'telefono': telefono,
        'direcciones': [for (final d in direcciones) d.toMap()],
        'notas': notas,
        'plan': plan.name,
        'planHasta': planHasta,
        'metodoPagoHabitual': metodoPagoHabitual?.name,
        'autorizoDatosEn': autorizoDatosEn,
        'activo': activo,
      };

  @override
  Mapa get datosIgualdad => {'id': id, ...toMap()};
}

class Vehiculo extends _Valor {
  const Vehiculo({
    required this.placa,
    required this.marca,
    required this.modelo,
    required this.color,
    required this.cupos,
  });

  factory Vehiculo.fromMap(Mapa m) => Vehiculo(
        placa: m['placa'] as String,
        marca: m['marca'] as String? ?? '',
        modelo: m['modelo'] as String? ?? '',
        color: m['color'] as String? ?? '',
        cupos: (m['cupos'] as num?)?.toInt() ?? 0,
      );

  final String placa;
  final String marca;
  final String modelo;
  final String color;
  final int cupos;

  @override
  Mapa toMap() => {
        'placa': placa,
        'marca': marca,
        'modelo': modelo,
        'color': color,
        'cupos': cupos,
      };
}

class Conductor extends _Valor {
  const Conductor({
    required this.id,
    this.orgId = orgPorDefecto,
    required this.nombre,
    required this.telefono,
    this.fotoUrl,
    required this.vehiculo,
    this.universidades = const [],
    this.enTurno = false,
    this.activo = true,
  });

  factory Conductor.fromMap(Mapa m, {String? id}) => Conductor(
        id: id ?? m['id'] as String,
        orgId: m['orgId'] as String? ?? orgPorDefecto,
        nombre: m['nombre'] as String,
        telefono: m['telefono'] as String? ?? '',
        fotoUrl: m['fotoUrl'] as String?,
        vehiculo: Vehiculo.fromMap(_mapa(m['vehiculo'])),
        universidades: _textos(m['universidades']),
        enTurno: m['enTurno'] as bool? ?? false,
        activo: m['activo'] as bool? ?? true,
      );

  final String id;
  final String orgId;
  final String nombre;
  final String telefono;
  final String? fotoUrl;
  final Vehiculo vehiculo;
  final List<String> universidades;
  final bool enTurno;
  final bool activo;

  @override
  Mapa toMap() => {
        'orgId': orgId,
        'nombre': nombre,
        'telefono': telefono,
        'fotoUrl': fotoUrl,
        'vehiculo': vehiculo.toMap(),
        'universidades': universidades,
        'enTurno': enTurno,
        'activo': activo,
      };

  @override
  Mapa get datosIgualdad => {'id': id, ...toMap()};
}

// --- horarios --------------------------------------------------------------

class Horario extends _Valor {
  const Horario({
    required this.id,
    this.orgId = orgPorDefecto,
    required this.universidadId,
    required this.estudianteIds,
    required this.dias,
    required this.horaRecogida,
    required this.origen,
    required this.destino,
    this.conductorId,
    required this.desde,
    required this.hasta,
    required this.tarifaTrayecto,
    this.pausado = false,
  });

  factory Horario.fromMap(Mapa m, {String? id}) => Horario(
        id: id ?? m['id'] as String,
        orgId: m['orgId'] as String? ?? orgPorDefecto,
        universidadId: m['universidadId'] as String,
        estudianteIds: _textos(m['estudianteIds']),
        dias: [for (final d in (m['dias'] as List)) (d as num).toInt()],
        horaRecogida: m['horaRecogida'] as String,
        origen: Lugar.fromMap(_mapa(m['origen'])),
        destino: Lugar.fromMap(_mapa(m['destino'])),
        conductorId: m['conductorId'] as String?,
        desde: m['desde'] as String,
        hasta: m['hasta'] as String,
        tarifaTrayecto: (m['tarifaTrayecto'] as num?)?.toInt() ?? 0,
        pausado: m['pausado'] as bool? ?? false,
      );

  final String id;
  final String orgId;
  final String universidadId;
  final List<String> estudianteIds;

  /// 1 = lunes ... 7 = domingo.
  final List<int> dias;

  /// "HH:mm" en hora de Bogotá.
  final String horaRecogida;
  final Lugar origen;
  final Lugar destino;
  final String? conductorId;

  /// "yyyy-MM-dd".
  final String desde;
  final String hasta;
  final int tarifaTrayecto;
  final bool pausado;

  @override
  Mapa toMap() => {
        'orgId': orgId,
        'universidadId': universidadId,
        'estudianteIds': estudianteIds,
        'dias': dias,
        'horaRecogida': horaRecogida,
        'origen': origen.toMap(),
        'destino': destino.toMap(),
        'conductorId': conductorId,
        'desde': desde,
        'hasta': hasta,
        'tarifaTrayecto': tarifaTrayecto,
        'pausado': pausado,
      };

  @override
  Mapa get datosIgualdad => {'id': id, ...toMap()};
}

// --- viajes ----------------------------------------------------------------

/// Copia del estudiante dentro del viaje (instantánea al crearlo).
class EstudianteEnViaje extends _Valor {
  const EstudianteEnViaje({
    required this.id,
    required this.nombre,
    this.telefono = '',
    this.notas = '',
    this.plan = Plan.porViaje,
    this.planHasta,
    this.metodoPagoHabitual,
  });

  factory EstudianteEnViaje.fromMap(Mapa m) => EstudianteEnViaje(
        id: m['id'] as String,
        nombre: m['nombre'] as String,
        telefono: m['telefono'] as String? ?? '',
        notas: m['notas'] as String? ?? '',
        plan: _enumOpc(Plan.values, m['plan']) ?? Plan.porViaje,
        planHasta: m['planHasta'] as String?,
        metodoPagoHabitual:
            _enumOpc(MetodoPago.values, m['metodoPagoHabitual']),
      );

  final String id;
  final String nombre;
  final String telefono;
  final String notas;
  final Plan plan;
  final String? planHasta;
  final MetodoPago? metodoPagoHabitual;

  @override
  Mapa toMap() => {
        'id': id,
        'nombre': nombre,
        'telefono': telefono,
        'notas': notas,
        'plan': plan.name,
        'planHasta': planHasta,
        'metodoPagoHabitual': metodoPagoHabitual?.name,
      };
}

/// Tarifa por hora de un viaje Nights (copiada de la universidad al crearlo).
class TarifaViaje extends _Valor {
  const TarifaViaje({
    required this.valorHora,
    required this.valorMinutoExtra,
    required this.minutosPactados,
  });

  factory TarifaViaje.fromMap(Mapa m) => TarifaViaje(
        valorHora: (m['valorHora'] as num).toInt(),
        valorMinutoExtra: (m['valorMinutoExtra'] as num).toInt(),
        minutosPactados: (m['minutosPactados'] as num).toInt(),
      );

  final int valorHora;
  final int valorMinutoExtra;
  final int minutosPactados;

  @override
  Mapa toMap() => {
        'valorHora': valorHora,
        'valorMinutoExtra': valorMinutoExtra,
        'minutosPactados': minutosPactados,
      };
}

class Avisos extends _Valor {
  const Avisos({this.recordatorio = false, this.alerta15 = false});

  factory Avisos.fromMap(Mapa m) => Avisos(
        recordatorio: m['recordatorio'] as bool? ?? false,
        alerta15: m['alerta15'] as bool? ?? false,
      );

  final bool recordatorio;
  final bool alerta15;

  @override
  Mapa toMap() => {'recordatorio': recordatorio, 'alerta15': alerta15};
}

/// Línea de cobro de un estudiante dentro de un viaje.
class LineaCobro extends _Valor {
  const LineaCobro({
    required this.estudianteId,
    required this.plan,
    required this.valor,
    this.metodo,
    this.estadoPago,
    this.ajustadoManual = false,
  });

  factory LineaCobro.fromMap(Mapa m) => LineaCobro(
        estudianteId: m['estudianteId'] as String,
        plan: _enumDe(Plan.values, m['plan']),
        valor: (m['valor'] as num).toInt(),
        metodo: _enumOpc(MetodoPago.values, m['metodo']),
        estadoPago: _enumOpc(EstadoPago.values, m['estadoPago']),
        ajustadoManual: m['ajustadoManual'] as bool? ?? false,
      );

  final String estudianteId;
  final Plan plan;
  final int valor;
  final MetodoPago? metodo;
  final EstadoPago? estadoPago;
  final bool ajustadoManual;

  @override
  Mapa toMap() => {
        'estudianteId': estudianteId,
        'plan': plan.name,
        'valor': valor,
        'metodo': metodo?.name,
        'estadoPago': estadoPago?.name,
        'ajustadoManual': ajustadoManual,
      };
}

/// Resultado del cálculo de cobro (la función `calcularCobro` es de otra tarea).
class ResultadoCobro extends _Valor {
  const ResultadoCobro({
    required this.segundosServicio,
    required this.minutosServicio,
    required this.minutosEsperaExcedente,
    required this.minutosCobrables,
    required this.minutosExtra,
    required this.totalViaje,
    required this.lineas,
    required this.revisar,
  });

  factory ResultadoCobro.fromMap(Mapa m) => ResultadoCobro(
        segundosServicio: (m['segundosServicio'] as num).toInt(),
        minutosServicio: (m['minutosServicio'] as num).toInt(),
        minutosEsperaExcedente: (m['minutosEsperaExcedente'] as num).toInt(),
        minutosCobrables: (m['minutosCobrables'] as num).toInt(),
        minutosExtra: (m['minutosExtra'] as num).toInt(),
        totalViaje: (m['totalViaje'] as num).toInt(),
        lineas: [
          for (final l in (m['lineas'] as List? ?? const []))
            LineaCobro.fromMap(_mapa(l)),
        ],
        revisar: m['revisar'] as bool? ?? false,
      );

  final int segundosServicio;
  final int minutosServicio;
  final int minutosEsperaExcedente;
  final int minutosCobrables;
  final int minutosExtra;
  final int totalViaje;
  final List<LineaCobro> lineas;
  final bool revisar;

  @override
  Mapa toMap() => {
        'segundosServicio': segundosServicio,
        'minutosServicio': minutosServicio,
        'minutosEsperaExcedente': minutosEsperaExcedente,
        'minutosCobrables': minutosCobrables,
        'minutosExtra': minutosExtra,
        'totalViaje': totalViaje,
        'lineas': [for (final l in lineas) l.toMap()],
        'revisar': revisar,
      };
}

/// Evento de cambio de estado (`viajes/{id}/eventos`).
class EventoViaje extends _Valor {
  const EventoViaje({
    required this.estado,
    required this.telefonoAt,
    this.servidorAt,
    this.autorUid,
  });

  factory EventoViaje.fromMap(Mapa m) => EventoViaje(
        estado: _enumDe(EstadoViaje.values, m['estado']),
        telefonoAt: _fecha(m['telefonoAt']),
        servidorAt: _fechaOpc(m['servidorAt']),
        autorUid: m['autorUid'] as String?,
      );

  final EstadoViaje estado;
  final DateTime telefonoAt;
  final DateTime? servidorAt;
  final String? autorUid;

  @override
  Mapa toMap() => {
        'estado': estado.name,
        'telefonoAt': telefonoAt,
        'servidorAt': servidorAt,
        'autorUid': autorUid,
      };
}

class Viaje extends _Valor {
  const Viaje({
    required this.id,
    this.orgId = orgPorDefecto,
    required this.universidadId,
    required this.servicio,
    required this.tipo,
    this.horarioId,
    required this.fecha,
    required this.programadoPara,
    this.estudiantes = const [],
    required this.origen,
    this.paradas = const [],
    required this.destino,
    this.conductorId,
    this.conductorNombre,
    required this.estado,
    this.tarifa,
    this.tarifaFija,
    this.editadoManual = false,
    this.avisos = const Avisos(),
    this.cobro,
    this.lineas,
    this.revisar = false,
  });

  factory Viaje.fromMap(Mapa m, {String? id}) => Viaje(
        id: id ?? m['id'] as String,
        orgId: m['orgId'] as String? ?? orgPorDefecto,
        universidadId: m['universidadId'] as String,
        servicio: _enumDe(Servicio.values, m['servicio']),
        tipo: _enumDe(TipoViaje.values, m['tipo']),
        horarioId: m['horarioId'] as String?,
        fecha: m['fecha'] as String,
        programadoPara: _fecha(m['programadoPara']),
        estudiantes: [
          for (final e in (m['estudiantes'] as List? ?? const []))
            EstudianteEnViaje.fromMap(_mapa(e)),
        ],
        origen: Lugar.fromMap(_mapa(m['origen'])),
        paradas: [
          for (final p in (m['paradas'] as List? ?? const []))
            Lugar.fromMap(_mapa(p)),
        ],
        destino: Lugar.fromMap(_mapa(m['destino'])),
        conductorId: m['conductorId'] as String?,
        conductorNombre: m['conductorNombre'] as String?,
        estado: _enumDe(EstadoViaje.values, m['estado']),
        tarifa: m['tarifa'] == null
            ? null
            : TarifaViaje.fromMap(_mapa(m['tarifa'])),
        tarifaFija: (m['tarifaFija'] as num?)?.toInt(),
        editadoManual: m['editadoManual'] as bool? ?? false,
        avisos: m['avisos'] == null
            ? const Avisos()
            : Avisos.fromMap(_mapa(m['avisos'])),
        cobro: m['cobro'] == null
            ? null
            : ResultadoCobro.fromMap(_mapa(m['cobro'])),
        lineas: m['lineas'] == null
            ? null
            : [
                for (final l in (m['lineas'] as List))
                  LineaCobro.fromMap(_mapa(l))
              ],
        revisar: m['revisar'] as bool? ?? false,
      );

  final String id;
  final String orgId;
  final String universidadId;
  final Servicio servicio;
  final TipoViaje tipo;
  final String? horarioId;

  /// "yyyy-MM-dd" en hora de Bogotá.
  final String fecha;
  final DateTime programadoPara;
  final List<EstudianteEnViaje> estudiantes;
  final Lugar origen;
  final List<Lugar> paradas;
  final Lugar destino;
  final String? conductorId;
  final String? conductorNombre;
  final EstadoViaje estado;

  /// Solo Nights.
  final TarifaViaje? tarifa;

  /// Airports y Estudiantes.
  final int? tarifaFija;
  final bool editadoManual;
  final Avisos avisos;
  final ResultadoCobro? cobro;
  final List<LineaCobro>? lineas;
  final bool revisar;

  @override
  Mapa toMap() => {
        'orgId': orgId,
        'universidadId': universidadId,
        'servicio': servicio.name,
        'tipo': tipo.name,
        'horarioId': horarioId,
        'fecha': fecha,
        'programadoPara': programadoPara,
        'estudiantes': [for (final e in estudiantes) e.toMap()],
        'origen': origen.toMap(),
        'paradas': [for (final p in paradas) p.toMap()],
        'destino': destino.toMap(),
        'conductorId': conductorId,
        'conductorNombre': conductorNombre,
        'estado': estado.name,
        'tarifa': tarifa?.toMap(),
        'tarifaFija': tarifaFija,
        'editadoManual': editadoManual,
        'avisos': avisos.toMap(),
        'cobro': cobro?.toMap(),
        'lineas': lineas == null ? null : [for (final l in lineas!) l.toMap()],
        'revisar': revisar,
      };

  @override
  Mapa get datosIgualdad => {'id': id, ...toMap()};
}
