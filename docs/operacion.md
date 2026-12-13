# Guía de operación (para el dueño)

Esta guía explica, sin términos técnicos, cómo manejar el negocio con el panel web y la app del conductor. Lo que dice «el técnico» lo hace quien instaló el sistema.

## 1. Primer administrador

1. Entre a la consola de Firebase (console.firebase.google.com), abra el proyecto → **Authentication** → **Agregar usuario**. Escriba su correo y una contraseña.
2. Avise al técnico: él convierte ese usuario en administrador (un comando de una sola vez).
3. Entre al panel (`https://<ID_DEL_PROYECTO>.web.app`) con ese correo y contraseña. Si ya había abierto sesión, ciérrela y vuelva a entrar.

El administrador ve todo; el despachador solo ve sus universidades.

## 2. Preparar el negocio

Menú lateral del panel (los marcados «admin» solo los ve el administrador):

- **Universidades** (admin): agregar cada universidad (nombre, ciudad, ubicación del campus).
- **Tarifas** (admin): elegir la universidad y cambiar los valores. Valores iniciales:
  - Nights: $ 60.000 por hora; minuto adicional $ 1.000.
  - Airports: $ 70.000 de lunes a viernes; $ 80.000 sábados, domingos y festivos.
  - Estudiantes: valor por trayecto por defecto.

  Cambiar una tarifa afecta solo los viajes que se creen después; los viajes ya creados conservan sus valores (el despachador puede ajustarlos en cada viaje).
- **Despachadores** (admin): crear la cuenta (correo y contraseña inicial) y elegir sus universidades. Entregue la contraseña al despachador.
- **Conductores** (admin): crear la cuenta (correo y contraseña inicial) con los datos del vehículo (placa, marca, modelo, color, cupos). Entregue correo y contraseña al conductor.
- **Estudiantes**: «Nuevo estudiante» con nombre, teléfono, universidad, direcciones (Casa, Trabajo…) y notas. **Es obligatorio marcar que el estudiante autorizó el tratamiento de sus datos** (Ley 1581); sin eso no se crea. Elija su **plan** (semestral, mensualidad o por viaje) y la fecha «plan hasta». Un plan vencido se cobra como «por viaje» y aparece marcado «Plan vencido».
- **Horarios**: los viajes fijos (por ejemplo casa → universidad). Se registran una vez con días, hora, origen, destino, conductor habitual, vigencia y tarifa por trayecto. Cada noche el sistema crea solo los viajes de los próximos 7 días.

### Pago en efectivo y otros métodos

Cada viaje finalizado tiene una línea por estudiante con su método (efectivo, Nequi, Daviplata, transferencia, tarjeta, mensualidad, semestral). En esta fase el pago **se marca a mano**: cuando se recibe el efectivo, abra el viaje en **Finalizados** y marque la línea como «pagado».

## 3. Instalar la app

**Android (conductores):** el técnico entrega el archivo `app-release.apk` o lo instala por cable. En el teléfono permita «instalar apps desconocidas». Abra la app, entre con su correo y contraseña y acepte el aviso de privacidad (solo la primera vez). Acepte la ubicación («Permitir siempre») y las notificaciones, y, si la app lo pide, excluya la app del ahorro de batería.

**iPhone:** necesita la Mac del dueño y la cuenta de Apple Developer (el técnico sigue el procedimiento del `README.md`). El conductor instala la app **TestFlight** desde la App Store, acepta la invitación que le llega por correo e instala la app desde allí. Permita la ubicación «Siempre» y las notificaciones.

## 4. Un día normal

- **Hoy:** viajes del día por conductor. Los que no tienen conductor aparecen arriba. Los festivos de los próximos 7 días salen como aviso.
- **Asignar:** en un viaje sin conductor, elija el conductor (o reasigne). El conductor recibe una notificación al instante y otra 30 minutos antes de la recogida.
- **Nuevo viaje:** para servicios a pedido. Elija el servicio (Nights o Airports), busque al estudiante por nombre o teléfono, ponga recogida, paradas y destino (con autocompletado), hora, horas pactadas (Nights) o tarifa (Airports; se propone según el día) y el conductor.
- **Mapa:** dónde está cada conductor, con color según su estado.
- **Finalizados:** viajes terminados con su cobro. Desde allí se marcan los **pagos** y se exporta el **CSV** (se abre en Excel con tildes y columnas separadas).
- **Alertas:** a 15 minutos de la recogida, si un viaje no tiene conductor o el conductor no ha marcado «en camino», usted y los despachadores reciben una notificación en la app móvil (rol de despachador).

### Festivos

El panel muestra los festivos próximos de Colombia. Ese día **no se cancela solo**: use «Cancelar viajes de ese día» y confirme.

## 5. Un conductor sin señal

- La app guarda en el teléfono cada marca (en camino, en el punto, en curso, espera, fin) y la envía cuando vuelve la señal. El cronómetro sigue funcionando sin internet.
- En el mapa, si un conductor en turno lleva más de 3 minutos sin reportar, aparece como «sin señal». No es una falla: cuando vuelva la señal, las marcas llegan solas.
- Un viaje con marcas enviadas con retraso (más de 2 minutos de diferencia entre la hora del teléfono y la del servidor) queda con la insignia **«Revisar»**. Ábralo en Finalizados, compare los tiempos con lo que cuenta el conductor y ajuste el cobro si hace falta. El cobro usa la hora del teléfono del conductor.
- Si pasa mucho tiempo, llame al conductor.

## 6. Desactivar a alguien

Estudiantes, conductores y despachadores se desactivan desde su lista («Desactivar» → confirmar). Una persona desactivada no puede entrar y deja de aparecer en las listas; su historial se conserva. No se borra nada.

## 7. Prueba de punta a punta (después del despliegue)

La corren juntos el dueño y el agente, con datos de prueba: una universidad, un conductor y dos estudiantes de prueba, y el Galaxy A07 con la app instalada.

1. Crear un viaje a pedido de 1 h con el conductor asignado. **Esperado:** llega la notificación al A07.
2. Pasar por todos los pasos, con 2 min de espera entre paradas, apagando los datos móviles a mitad de camino. **Esperado:** el panel muestra al conductor «sin señal» a los 3 min, y al volver la señal llegan las marcas.
3. Finalizar. **Esperado:** el total del servidor coincide con el resumen del conductor, y el viaje queda marcado «Revisar» (porque hubo marcas sin señal).
4. Exportar el CSV y abrirlo en Excel. **Esperado:** columnas separadas y tildes correctas.
5. Borrar los datos de prueba.
