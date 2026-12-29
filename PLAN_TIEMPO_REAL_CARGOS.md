# Plan: los cargos, en tiempo real (parte de la App)

**Fecha:** 2026-12-29 · **Estado:** parte de la App escrita y con tests (A1 a A8), en la 1.0.38+48. Probada en el Galaxy
y el Oppo el 2026-12-29; la señal push del backend también
funciona (Oppo, Desarrollo). Falta el iPhone. A9 no está hecho. Decisiones en el §8.
**Pareja de este documento:** `ENCARGO_TIEMPO_REAL_CARGOS.md`, en la raíz de ArjiApp.

Los §3 y §4 describen el código de **antes** del cambio. Los resultados en teléfono están en
`ARJIPAGOS_PROGRESS.md`.

## 1. Qué se quiere

Si el colegio bloquea, cancela, reactiva, cobra o cambia el importe de un cargo, la App lo enseña al momento. Si el
tutor paga en la App, lo ven al momento caja y el portal web.

## 2. Diseño: tres capas

| Capa | Qué hace | Si falla |
| --- | --- | --- |
| **1. Señal** | Push silencioso «relee tus cargos». La App vuelve a pedir la lista | Lo cubre la 2 |
| **2. Relectura** | Al volver del segundo plano y al entrar a la pantalla | Lo cubre la 3 |
| **3. Freno del cobro** | Adquira: `_revisarAntesDeCobrar`. OpenPay: `crear-cargo` valida en el servidor | **Ya existe. No se toca** |

La señal **no lleva datos**. Bloquear un cargo cambia el `pagable` de los posteriores de su serie, y eso solo lo calcula
bien el servidor.

**Qué esperar de «inmediato»:**

- **App abierta en Android:** uno o pocos segundos.
- **App abierta en iPhone:** normalmente parecido, pero **Apple no garantiza** los push silenciosos y puede retrasarlos
  o descartarlos, sobre todo en bajo consumo. Hay que medirlo.
- **App en segundo plano o cerrada:** se actualiza al volver a ella.

Si en el iPhone no basta, la fase siguiente es conectar la App a Reverb (§8 del encargo). No se hace de entrada: añade
una conexión permanente, autorización nueva y carga en el servidor.

## 3. Lo que hay que arreglar antes

### A1. 🔴 El carrito podría abrir el pago dos veces

`carrito_body.dart`, `_onStateChange`: con `pagoData != null`, **cualquier** estado nuevo hace
`pushNamed('pago_webview')`, y `pagoData` sigue puesto mientras el WebView está abierto. Hoy casi nada emite en ese
momento; con recargas automáticas sí, y se abriría **un segundo formulario de cobro**.

- Navegar solo cuando `pagoData` pasa de nulo a no nulo; el diálogo de error, solo cuando el mensaje aparece.
- Tests: un estado nuevo con el pago abierto no abre otro; pagar, cerrar y volver a pagar **sí** lo abre.

### A2. Los push silenciosos ensucian Notificaciones

`NotificacionBloc._onFcmForegroundMessage` mete en la lista cualquier mensaje, también los que no traen texto: aparece un
aviso «ArjiPagos» vacío y sube el contador. Según el código, ya pasa con `refrescar_banners` y con el push de perfil.

- Ignorar los mensajes cuyo `textoVisibleDelPush(message).hayContenido` sea falso. **No** mirar el título: siempre cae en
  «ArjiPagos».
- El push de pago tiene que seguir entrando en la lista.

### A3. La selección puede quedar con huecos

`depurarSeleccion` solo quita. Si el colegio **reactiva** un cargo anterior a los marcados, la selección se salta uno y
Adquira lo cobraría fuera de orden.

- Tras depurar, dentro de cada `ambitoDeSeleccion` con `aceptaPagosDiversos`, conservar solo los marcados seguidos desde
  el primero pagable.
- `estaDisponibleEnInternet` oculta el cargo en la lista, pero ni `depurarSeleccion` ni el carrito lo miran: unificar el
  criterio.
- Se aplica también en la revisión previa al cobro, que usa la misma función.

## 4. El refresco silencioso

### A4. `EdoCtaListSincronizarEvent` en `EdoCtaListBloc`

Los dos eventos actuales no sirven: `Refresh` **borra la selección**, e `Initial` enseña el esqueleto de carga.

- Sin `isLoading`: la lista no parpadea ni pierde el scroll.
- Conserva la selección, pasada por A3.
- **Un fallo de red no enseña ningún diálogo.** La lista sigue montada debajo del carrito y del WebView, y el diálogo
  saldría encima del pago. Solo va al log.
- Si el BLoC está vacío o cargando, no hace nada.
- **Una petición a la vez**: si llega otra señal mientras se lee, se repite **una** vez al terminar. Un contador descarta
  las respuestas viejas, para que no pisen a una nueva.
- Respeta `GeneracionDeSesion`.

### A5. Lo mismo en `EdoCtaPagadosBloc`

Revertir un pago o cobrar en caja también cambia Pagos Realizados. Recarga silenciosa y **sin** `debeNavegar`.

### A6. `CarritoSincronizarEvent` en `CarritoBloc`

- **Sin pago en marcha:** relee, depura, guarda la selección y actualiza importes. Si salió un cargo o cambió el total,
  enseña el `AlertDialog` que ya existe (`cargosCambiaron` / `importeCambio`).
- **Con `isProcesandoPago`:** no hace nada; `_revisarAntesDeCobrar` ya está leyendo.
- **Con el WebView abierto:** no hace nada; se relee al salir.

### A7. `SincronizadorDeCargos`, quien reparte

Un solo punto que escucha y decide, en vez de una suscripción por BLoC. Un widget en el `builder` de `MaterialApp`, junto
a `SesionObserver`, que no pinta nada.

- Escucha `onMessage` con `campania == 'estado_cuenta'` y `accion == 'refrescar'`, y el regreso del segundo plano
  (como mucho cada 10 s, constante en `AppDurations`).
- Agrupa las señales de 400 ms.
- Si trae `dispersion_s`, espera al azar entre 0 y ese valor, con un máximo de 120.
- **Nunca durante el pago:** con `RutaActualObserver.pagoEnPila`, lo deja pendiente y lo lanza al salir.
- Sin sesión, nada.
- Recorre `RegistroEmisores` (`.todos`): cada emisor relee lo suyo, sin saber del otro.
- `cerrarSesionCompleta` cancela lo pendiente.

`fcm_primer_plano` y `AppDelegate.swift` **no se tocan**: el silencioso no trae texto y no pinta nada.

### A8. Decirle al servidor qué versión somos

Mandar `version_app` en el alta del dispositivo. El backend solo enviará la señal a quien la mande. El alta tiene que
repetirse tras actualizar la App sin cerrar sesión: comprobado leyendo el código, `MenuPrincipalBloc` la hace en cada
arranque con sesión.

### A9. De paso, si Carlos quiere

El backend ya manda un push silencioso cuando cambia el perfil, pero **la App no lo atiende**: solo relee al volver del
segundo plano. Con A7 es una condición más.

## 5. Qué verá el tutor

| Cambio en el colegio | En la lista | En el carrito | Con el banco abierto |
| --- | --- | --- | --- |
| Bloqueo («Solo caja») | Pasa a «Solo caja» y se desmarca, con los posteriores de su serie | Sale, con aviso | Sigue; se actualiza al salir |
| Cancelación | Desaparece | Sale, con aviso | Sigue; ver abajo |
| Reactivación o pago revertido | Aparece | Si deja un hueco, salen los posteriores, con aviso | Al salir |
| Cambio de importe | Importe nuevo | Importe y total nuevos, con aviso | Se cobra el de antes |
| Cobro en caja | Desaparece y pasa a Pagos Realizados | Sale, con aviso | Ver abajo |

**Lo que ninguna señal puede evitar:** con el formulario del banco ya abierto, el cobro lo termina el banco. Si el cargo se
cancela o se cobra en caja en ese minuto, el dinero sale igual y administración lo resuelve a mano, como hoy.

## 6. Orden de trabajo

| Paso | Qué | Necesita al backend |
| --- | --- | --- |
| 1 | A1, A2 y A3 | No |
| 2 | A4, A5, A6 y A7 con el regreso del segundo plano | No |
| 3 | A7 con el push, y A8 | Sí: B5 del encargo |
| 4 | Medir en Galaxy, Oppo e iPhone | Sí |
| 5 | Decidir si hace falta Reverb en la App | — |

Los pasos 1 y 2 ya aportan solos: hoy la App **no relee ningún cargo** al volver del segundo plano.

**Versión:** la 1.0.38+48 está probada y sin publicar. Esto no debe entrar en ella: iría en la siguiente.

## 7. Pruebas

**Tests nuevos:** los de A1, A2 y A3; sincronizar conserva la selección válida, no emite `isLoading`, no enseña diálogo
si falla la red, descarta respuestas viejas y no resucita datos tras cerrar sesión; el sincronizador agrupa, espera al
pago y reparte a los dos emisores sin mezclarlos.

**Tests existentes que deben seguir en verde sin cambiarlos:** `edo_cta_push_emisor`, `carrito_revision_previa`,
`carrito_pasarela`, `limpiar_sesion_descarta_cargas`, `carga_unica_por_login`, `fcm_primer_plano`,
`ios_delegate_notificaciones` y `mantenimiento_sobre_pago`. Si alguno falla, se corrige el código, no el test.

**En dispositivo, contra la VM, en claro y oscuro:** con la lista abierta, bloquear, desbloquear, cancelar, revertir,
cambiar un importe y cobrar en caja. Repetir con el carrito abierto, con el WebView abierto **sin pagar**, en segundo
plano y sin red. Apuntar los segundos de cada uno. Como cambia ciclo de vida y push: Galaxy, Oppo e iPhone.

**Marcha atrás:** si el backend apaga su interruptor, no llegan señales y la App solo relee al volver y al
salir del pago. Para quitar también eso, sacar `SincronizadorDeCargos` del `builder` de `main.dart` y publicar.

## 8. Decisiones de Carlos

1. ¿Empezamos con push silencioso y dejamos Reverb en la App para después de medir? **Recomendado: sí.**
2. Si algo del carrito cambia, ¿quitar el cargo afectado, conservar el resto y avisar? **Recomendado: sí.** En la lista,
   actualizar sin avisos.
3. ¿Publicamos antes la 1.0.38+48 y esto va en la siguiente? **Recomendado: sí.**
4. ¿Quién hace la parte del backend, y puede `CATutorP533` recibir push desde desarrollo? → **Resuelto (2026-12-29):** lo hizo el backend; pueden Admin y `CATutorP811`.
