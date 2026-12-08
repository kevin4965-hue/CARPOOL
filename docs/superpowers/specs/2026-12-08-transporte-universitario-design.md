# Diseño: app de transporte para estudiantes universitarios

Fecha: 2026-12-08 · Estado: aprobado por el dueño (2026-12-08)
Nombre comercial de la app: **por definir** (lo decide el dueño del negocio). En el código se usa el nombre provisional `transporte_u`.

## 1. Intención

El dueño opera un **negocio de transporte para estudiantes universitarios que ya funciona**: 5 conductores con sus vehículos y 20 estudiantes, en Colombia. Hoy todo pasa por WhatsApp y por él mismo:

- Los estudiantes piden por WhatsApp.
- Hay **horarios fijos** (viajes recurrentes, por ejemplo casa → universidad cada día a la misma hora) y **servicios a pedido** fuera de la universidad (ir a un bar, hacer varias diligencias, con el conductor esperando entre paradas).
- **El dueño asigna el conductor** de cada viaje a mano.
- **Cobro por tiempo:** se pacta una tarifa por hora y, si el servicio se excede, se cobra por minuto adicional.
- **Formas de pago:** Nequi, transferencia, tarjeta de crédito o mensualidad, según el servicio.

**Lo que más le duele hoy:** (1) acordarse de los horarios fijos y (2) saber dónde está cada conductor.

**Para qué es la app:** ordenar y digitalizar la operación actual y, sobre todo, **crecer**: llevar el servicio a más universidades y más estudiantes. Debe funcionar en **Android y iPhone**.

No es una copia de Uber. El modelo es de **conductor por horas con reservas**, no de "el más cercano cobra por kilómetro". No se reutiliza código, marca ni diseño de Uber.

## 2. Objetivos, no-objetivos y anti-objetivos

**Objetivos**
- Fase 1: que el dueño deje de depender de su memoria para los horarios fijos, y que vea en un mapa dónde está cada conductor y en qué estado.
- Que el tiempo de cada servicio quede registrado de forma exacta (inicio, paradas, fin), para cobrar por hora y por minuto extra sin discusiones.
- Una base que soporte **varias universidades y ciudades** sin rehacer nada.
- Una sola base de código para Android e iPhone.

**No-objetivos (por ahora)**
- Emparejamiento automático pasajero-conductor. Con 5 conductores, el despacho es manual y eso es correcto.
- Precios por kilómetro, tarifa dinámica o cobro por demanda.
- Pagos en línea dentro de la app en la fase 1 (llegan en la fase 3).
- Navegación paso a paso propia: el conductor usa Google Maps o Waze con un enlace.

**Anti-objetivos (sería un fracaso aunque funcione)**
- Que despachar desde el panel tome **más** tiempo que hacerlo por WhatsApp.
- Que la app del conductor le gaste la batería o los datos al punto de que prefiera no usarla.
- Que los datos de una universidad queden visibles para el despachador de otra.
- Que los estudiantes o sus ubicaciones queden expuestos: son en su mayoría jóvenes, y la seguridad es un valor del servicio.

## 3. Restricciones

- **Plataformas:** Android e iPhone para las apps móviles; panel en navegador web (PC o celular).
- **Mercado:** Colombia. Idioma español, moneda COP (sin decimales), zona horaria `America/Bogota`.
- **Escala inicial:** 5 conductores, 20 estudiantes y 1 despachador (el dueño). El diseño debe aguantar decenas de universidades y miles de estudiantes sin cambiar la arquitectura.
- **Costos:** empezar en planes gratuitos o de muy bajo costo (Firebase Spark/Blaze con uso mínimo; Google Maps dentro de la capa gratuita).
- **iPhone desde la fase 1:** hay conductores con iPhone, así que la app del conductor sale para Android **y** iPhone desde la fase 1. El dueño tiene una **Mac** para compilar la versión de iPhone. Para instalarla en los iPhone de los conductores (TestFlight) y publicarla en la App Store hace falta una cuenta de Apple Developer (99 USD al año). En Google Play, la cuenta cuesta 25 USD una sola vez.
- **Ubicación en segundo plano:** Android exige un servicio en primer plano con notificación visible; iOS exige el permiso de ubicación "Siempre" y justificar su uso en la revisión de la App Store.
- **Entorno del dueño:** Windows con Android Studio, un Samsung Galaxy A07 para pruebas y GitHub (`kevin4965-hue`).

## 4. Enfoques considerados

| Enfoque | Qué es | Ventajas | Desventajas |
|---|---|---|---|
| **A. Por fases: panel + app del conductor primero** *(elegido)* | Fase 1 resuelve horarios y ubicación; luego la app del estudiante y después los pagos | Resuelve los dos dolores cuanto antes; operación ordenada antes de abrir a los estudiantes | Los estudiantes siguen en WhatsApp durante la fase 1 |
| B. Todo de una vez | App del estudiante, app del conductor, panel y pagos juntos | Producto completo | Mucho más tiempo antes de aliviar los dolores actuales |
| C. Herramientas existentes | Google Calendar + ubicación compartida de Google Maps | Funciona de inmediato y sin programar | No es una app propia, no calcula cobros y no escala |

**Tecnología** (decidida con el dueño): **Flutter** (un código para Android, iPhone y web) + **Firebase** (autenticación, base de datos Firestore en tiempo real, Cloud Functions, notificaciones FCM). Se descartó Kotlin porque solo sirve para Android. React Native es viable, pero Flutter se integra mejor con Firebase y Google Maps.

**Por qué el enfoque A:** el dueño priorizó los horarios y la ubicación de los conductores. La app del estudiante es clave para crecer, pero rinde más sobre una operación ya ordenada.

## 5. Lo que ya está decidido

1. **Flutter + Firebase.**
2. **Fases:**
   - **Fase 1:** panel de despacho web + app del conductor.
   - **Fase 2:** app del estudiante (pedir viajes a pedido, reservar horarios fijos, seguir al conductor en el mapa, historial).
   - **Fase 3:** pagos en línea con una pasarela colombiana (Wompi o Mercado Pago, que cubren tarjeta, Nequi y PSE), mensualidades y reportes.
3. **Multiuniversidad desde el inicio:** todo dato pertenece a una organización (el negocio) y a una universidad.
4. **Una sola app móvil con roles:** al iniciar sesión, el conductor ve el modo conductor y, en la fase 2, el estudiante ve el modo estudiante. Así hay una sola app que publicar en cada tienda. *(Propuesta mía, aceptada con el plan.)*
5. **Panel de despacho en la web**, aparte de la app móvil.
6. **Despacho manual:** el despachador asigna el conductor; no hay emparejamiento automático.
7. **El cronómetro del viaje lo lleva la app del conductor** (inicio, paradas y fin) y de él sale el cobro.
8. **Verificación de estudiantes por correo institucional** (fase 2). *(Propuesta mía, no objetada.)*
9. **Reglas de cobro** de 6.7, confirmadas por el dueño.
10. **Android y iPhone desde la fase 1** para la app del conductor.

**Decisiones mías, tomadas tras la revisión del diseño** (el dueño puede corregirlas):
- **Alertas con el panel cerrado:** el administrador y los despachadores también pueden entrar a la app móvil con **rol de despachador**, una versión reducida con la agenda de hoy, el mapa y las alertas. Las alertas de 6.3 llegan como notificación push al celular. No se usa la notificación del navegador porque no es confiable, sobre todo en iPhone.
- **Una sola organización** (el negocio del dueño) con muchas universidades. Los datos llevan igualmente el identificador de organización, por si algún día otras empresas usan la plataforma, pero no se construye la gestión de varias organizaciones.
- **Horas del viaje:** cada cambio de estado guarda la hora del teléfono del conductor y la hora del servidor. El cronómetro funciona sin señal y los cambios se envían al volver la conexión. **El cobro usa la hora del teléfono**, y si difiere más de 2 minutos de la del servidor, el viaje queda marcado para revisión en el panel.

## 6. Fase 1 en detalle

### 6.1 Roles

| Rol | Qué hace | Cómo accede |
|---|---|---|
| **Administrador** (el dueño) | Todo: universidades, despachadores, conductores, tarifas; ve todas las universidades | Panel web |
| **Despachador** | Gestiona estudiantes, horarios y viajes de **sus** universidades; asigna conductores; ve el mapa | Panel web |
| **Conductor** | Ve sus viajes, comparte su ubicación en turno y registra los tiempos del viaje | App móvil |
| **Estudiante** | En la fase 1 no usa la app: es un registro que crea el despachador (nombre, teléfono, universidad, direcciones frecuentes). Desde la fase 2 entra con su propia cuenta. | — |

En la fase 1 los únicos usuarios son el dueño y sus conductores. Las cuentas de los conductores las crea el administrador desde el panel (correo y contraseña inicial), para no depender del envío de SMS.

### 6.2 Datos principales

- **Universidad:** nombre, ciudad, dominio de correo institucional (para la fase 2) y ubicación del campus.
- **Estudiante (pasajero):** nombre, teléfono, universidad, direcciones guardadas (casa, etc.), notas y forma de pago habitual (incluida la mensualidad).
- **Conductor:** nombre, teléfono, foto, vehículo (placa, marca, modelo, color, cupos), universidades o ciudad donde opera y estado (fuera de turno, disponible, asignado, en viaje).
- **Tarifa por hora (servicios a pedido):** valor por hora y valor del minuto adicional, por universidad, con la opción de ajustar los valores y las horas pactadas en cada viaje.
- **Horario fijo (plantilla):** estudiante(s), días de la semana, hora de recogida, origen, destino, conductor habitual, vigencia (desde y hasta) y **tarifa fija por trayecto**.
- **Viaje:**
  - Tipo (fijo o a pedido) y, si es fijo, la plantilla que lo generó.
  - Fecha y hora programadas.
  - Estudiante(s), origen, paradas y destino.
  - Conductor asignado.
  - Estado: `pendiente` → `asignado` → `en camino` → `en el punto` → `en curso` ⇄ `en espera` → `finalizado`, o `cancelado`.
  - Marcas de tiempo reales.
  - Tarifa aplicada, minutos cobrables y total calculado del viaje.
  - **Una línea por estudiante:** plan (`mensualidad`, `por viaje`), valor que le corresponde, método de pago y estado (`pendiente` o `pagado`). En la fase 1 el pago se marca a mano.
- **Ubicación del conductor:** la última posición, con su hora, en un documento por conductor; además, el recorrido de cada viaje para resolver reclamos.

### 6.3 Horarios fijos sin depender de la memoria

- El despachador registra una sola vez cada horario fijo.
- **Cada noche**, una tarea programada (Cloud Function) genera los viajes de los próximos 7 días a partir de las plantillas vigentes, ya con el conductor habitual asignado.
- Se puede editar o cancelar un viaje concreto (por ejemplo, un festivo o un estudiante que avisa que no va) sin tocar la plantilla.
- **Avisos:**
  - Al conductor: notificación cuando se le asigna un viaje y otra **30 minutos antes** de la recogida.
  - Al despachador: alerta en el panel y notificación si a **15 minutos** de la recogida un viaje **no tiene conductor** o el conductor **no ha marcado «en camino»**.
- Festivos de Colombia: el panel los muestra y permite cancelar en bloque los viajes de ese día. No se cancelan solos.

### 6.4 Saber dónde está cada conductor

- Mientras el conductor está **en turno** (un interruptor en la app), la app envía su ubicación **cada 15 segundos en movimiento y cada 60 segundos detenido**. Fuera de turno no envía nada.
- El panel muestra un **mapa en vivo** con cada conductor coloreado por estado, la hora de su última posición y, al tocarlo, su viaje actual y el siguiente.
- Si un conductor en turno deja de reportar más de 3 minutos, el panel lo marca como «sin señal».

### 6.5 Panel de despacho (web)

- **Hoy:**
  - Línea de tiempo de los viajes del día por conductor.
  - Viajes sin asignar arriba.
  - Asignar o reasignar con un toque o arrastrando.
- **Mapa en vivo** (6.4).
- **Nuevo viaje a pedido:**
  - Formulario rápido: estudiante (buscar por nombre o teléfono), recogida, paradas y destino (con autocompletado de direcciones), hora, horas pactadas y conductor.
  - Objetivo: cargar un pedido de WhatsApp en **menos de 30 segundos**.
- **Horarios fijos:** lista y calendario semanal; crear, editar y pausar.
- **Estudiantes, conductores, universidades y tarifas:** altas, bajas y cambios.
- **Viajes finalizados:**
  - Tiempos reales, total calculado y estado de pago, que se marca a mano.
  - Exportar a Excel o CSV por rango de fechas.

### 6.6 App del conductor (Android e iPhone)

- Inicio de sesión con correo y contraseña.
- Interruptor **En turno / Fuera de turno**.
- **Mis viajes de hoy** y próximos: hora, estudiante, teléfono (llamar o abrir WhatsApp), direcciones y notas.
- **Pantalla del viaje**, con un botón grande para cada paso: *Voy en camino* → *Llegué* → *Inicio del servicio* → (*Parada / espera* ⇄ *Reanudar*) → *Fin del servicio*.
- **Cronómetro** visible y resumen al finalizar: tiempo total, tiempo pactado, minutos extra y total a cobrar.
- Botón para **abrir la ruta en Google Maps o Waze**.
- Notificaciones de asignación y de recordatorio.

### 6.7 Cálculo del cobro (reglas confirmadas por el dueño)

**Servicios a pedido (por hora):**

```
minutos_cobrables = minutos_servicio + max(0, minutos_espera_recogida − 5)
total = valor_hora × horas_pactadas
      + max(0, minutos_cobrables − horas_pactadas × 60) × valor_minuto_extra
```

- **Minutos de servicio:** desde *Inicio del servicio* hasta *Fin del servicio*. **Incluyen las esperas entre paradas**, porque el conductor queda a disposición.
- **Espera al recoger:** el tiempo entre *Llegué* e *Inicio del servicio* tiene **5 minutos de cortesía**; lo que pase de 5 minutos se suma a los minutos cobrables.
- **Lo pactado es el mínimo:** si el servicio dura menos que las horas pactadas, se cobran igual las horas pactadas.
- **Minutos extra:** se cobra **cada minuto empezado**. Los segundos redondean siempre hacia arriba: 3 min 20 s = 4 minutos. Este redondeo se aplica tanto al exceso como a la espera al recoger.

**Viajes de horario fijo:**
- **Sin mensualidad:** **tarifa fija por trayecto**, definida en cada horario fijo. No depende del tiempo; los tiempos se registran igual.
- **Con mensualidad:** el estudiante no paga ese viaje (método `mensualidad`, valor 0); solo se registran los tiempos.

**Viajes con varios estudiantes:**
- **El cobro y el pago se registran por estudiante dentro del viaje**, no por viaje. Cada estudiante tiene en el viaje su línea con plan, valor, método y estado de pago.
- **Cada estudiante paga según su propio plan:** quien tiene mensualidad no paga ese viaje, y los demás pagan por el viaje.
- **Reparto entre quienes pagan:** el total del viaje (por tiempo o por trayecto) se **divide en partes iguales entre los estudiantes que no tienen mensualidad**. *(Mi decisión; el dueño confirmó solo el caso mixto.)* El despachador puede ajustar a mano el valor de cada estudiante.

El cálculo se hace en el servidor (Cloud Function) al finalizar el viaje, a partir de los tiempos registrados, y queda guardado con el desglose para mostrarlo en el panel y, en la fase 2, al estudiante.

### 6.8 Seguridad y datos

- Reglas de seguridad de Firestore por rol y universidad:
  - Un despachador solo lee y escribe en sus universidades.
  - Un conductor solo ve sus propios viajes y solo escribe su ubicación y los estados de sus viajes.
- Las ubicaciones se guardan solo durante el turno.
- Los recorridos de los viajes se borran a los 90 días. *(Mi propuesta.)*
- Respaldos automáticos de Firestore. Protección de datos personales conforme a la Ley 1581 de 2012: aviso de privacidad y autorización de tratamiento al crear cuentas.

## 7. Fases 2 y 3 (resumen, para no cerrar puertas)

- **Fase 2 · App del estudiante:**
  - Registro con correo institucional.
  - Pedir un servicio a pedido y reservar o pausar sus horarios fijos.
  - Ver al conductor llegar en el mapa, con aviso de «tu conductor está llegando».
  - Historial y calificación del servicio.
  - Las solicitudes llegan al panel como `pendiente`: el despacho sigue siendo manual.
- **Fase 3 · Pagos y crecimiento:**
  - Pasarela de pagos (tarjeta, Nequi, PSE) con cobro al finalizar o prepago de horas.
  - Mensualidades con renovación.
  - Facturación.
  - Reportes por universidad, por conductor y de ingresos.
  - Panel por universidad para despachadores nuevos.

## 8. Lo que queda a criterio de quien construya

- Gestión de estado en Flutter (Riverpod, Bloc…), estructura de carpetas y navegación.
- Paquetes concretos para mapas (por ejemplo `google_maps_flutter`), ubicación en segundo plano y autocompletado de direcciones, dentro de lo que permitan Android, iOS y los costos de Google Maps.
- Diseño visual: limpio, legible al sol y con botones grandes en la app del conductor. Colores y logo, provisionales hasta que el dueño defina la marca.
- Esquema exacto de colecciones e índices de Firestore, siguiendo 6.2.
- Estrategia de pruebas, entornos (desarrollo y producción) y despliegue del panel en Firebase Hosting.
