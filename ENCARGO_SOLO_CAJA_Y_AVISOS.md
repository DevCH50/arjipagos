# Cargos «Solo caja» y avisos con imagen — encargo para Flutter

Encargo del **2026-12-19**, desde el proyecto ArjiPagos (servidor). Reúne lo que cambió en el
servidor y lo que la app debe hacer.

> **No publicar la versión nueva antes de que el servidor esté en Producción.** Carlos avisa. La
> app que ya está instalada sigue funcionando sin cambios.

## Resumen

| Cambio en el servidor | ¿Qué hace la app? | Prioridad |
| --- | --- | --- |
| 1. El cajero puede dejar un cargo en «Solo caja» | Mostrarlo sin dejar pagarlo | **Alta** |
| 2. La lista del teléfono puede quedarse vieja | Volver a pedirla justo antes de abrir Adquira | **Alta** |
| 3. Avisos urgentes y aclaraciones, con imagen en el cuerpo | Comprobar que la imagen se vea | Media |
| 4. Cobranza personalizada (push) | Nada; solo comprobar | Baja |

No hay endpoints nuevos.

---

## 1. Cargos «Solo caja»

El cajero puede marcar un cargo para que **solo se pague en la escuela**. Mientras siga pendiente, no
se pagan en línea **ni ese cargo ni los posteriores de su serie** (mismo alumno y mismo `pago_id`).
Los anteriores sí. El servidor ya calcula todo esto: **la app no tiene que deducir nada**.

### El contrato

`POST /api/v1/alumno/estado-de-cuenta-sin-pagar` (el de siempre, con token) acepta un parámetro
nuevo y opcional:

```json
{ "user_id": 123, "incluir_bloqueados": 1 }
```

| Petición | Qué llega |
| --- | --- |
| Sin `incluir_bloqueados` (app actual) | Los cargos «Solo caja» **no vienen** en la lista |
| Con `incluir_bloqueados: 1` (app nueva) | Vienen todos; los que no se pueden pagar traen `pagable: false` |

Cada renglón de `alumnos[].estado_de_cuenta[]` trae un campo nuevo. Extracto (los demás campos no
cambian):

```json
{
  "id": 22225,
  "pago_id": 310,
  "num_pago": 4,
  "descripcion_corta": "COLEGIATURA DICIEMBRE",
  "total": 5200,
  "pasarela": "adquira",
  "pagable": false
}
```

- `pagable` es un booleano y viene siempre, con o sin el parámetro.
- `total` llega como hoy: sin decimales cuando no tiene centavos (`5200`), así que leerlo como `num`.
- El motivo del bloqueo **no** se manda: es interno de la escuela.
- El filtro `emisorfiscal_id` sigue funcionando y se puede combinar.

### Lo que debe hacer la app

1. Mandar `incluir_bloqueados: 1` **solo cuando ya respete `pagable`**. Las dos cosas van en la misma
   versión: si se manda sin respetarlo, la familia podría pagar un cargo «Solo caja».
2. Leer el campo con valor por defecto, para no fallar si no llega:

   ```dart
   pagable: json['pagable'] as bool? ?? true,
   ```

3. Con `pagable == false`:
   - Mostrar el cargo, con un candado y el texto **«Este pago se realiza en la escuela.»**
   - No dejar seleccionarlo ni agregarlo al carrito, tampoco con «seleccionar todo».
   - No sumarlo en el total **a pagar**. Sigue siendo un adeudo: si hay un total de lo que se debe,
     ahí sí cuenta.
   - No tomarlo como «el que sigue por pagar» de su serie.
4. Si un cargo del carrito llega como `pagable: false`, o ya no llega, sacarlo del carrito.

---

## 2. Volver a pedir la lista antes de abrir Adquira

**El problema:** la app manda al tutor directo a Adquira, sin pasar por nuestro servidor. Si la lista
lleva rato abierta y el cajero bloquea o cobra un cargo, la app todavía lo dejaría pagar. Ese dinero
se cobra de verdad.

**Al pulsar «Pagar»**, antes de abrir Adquira:

1. Pedir de nuevo `estado-de-cuenta-sin-pagar`, con los mismos parámetros de la pantalla.
2. Comprobar que **cada** cargo elegido siga en la respuesta y que su `pagable` no sea `false`.
3. Según el resultado:

| Resultado | Qué hacer |
| --- | --- |
| Todos siguen y son pagables | Abrir Adquira, con los `total` **recién recibidos** |
| El importe cambió | Enseñar el total nuevo y pedir confirmación antes de abrir Adquira |
| Alguno falta o trae `pagable: false` | **No abrir Adquira.** Avisar, actualizar la pantalla y el carrito |
| La consulta falla (sin red, tiempo agotado, error) | **No abrir Adquira.** Ofrecer «Reintentar» |

Texto sugerido para el tercer caso: **«Algunos pagos cambiaron y ya no se pueden hacer desde la app.
Actualizamos tu estado de cuenta.»**

Mientras se consulta, deshabilitar el botón para evitar dobles toques.

### OpenPay

No necesita esta consulta: `POST /api/v1/openpay/crear-cargo` ya valida en el servidor. Si el cargo
quedó en «Solo caja» responde **422**, sin cobrar nada:

```json
{ "success": false, "message": "Estos cargos no se pueden pagar en línea; ellos o un pago anterior del mismo concepto se pagan en la escuela: COLEGIATURA DICIEMBRE." }
```

Mostrar `message` tal cual y actualizar la lista.

### Lo que no cambia

Si el bloqueo llega cuando el tutor **ya está dentro** de la pasarela y el pago se completa, el
servidor **sí lo aplica** y responde éxito, como siempre. No hay que tratarlo aparte.

---

## 3. Avisos urgentes y aclaraciones

En la web ahora se puede elegir el tipo del aviso y agregarle una imagen **dentro de la nota**,
distinta de la de la tirilla. `POST /api/v1/banners` conserva **las mismas 6 claves**; el servidor
manda todo ya compuesto:

```json
{
  "id": 41,
  "titulo": "AVISO URGENTE: Suspensión de clases",
  "imagen_url": "https://arjipagos.moriah.mx/storage/banners/tirilla.jpg",
  "fecha": "19-12-2026",
  "cuerpo": "![Suspensión de clases](https://arjipagos.moriah.mx/storage/banners/cartel.jpg)\n\nMañana no habrá clases.",
  "cuerpo_formato": "markdown"
}
```

- `titulo` puede empezar con `AVISO URGENTE: ` o `ACLARACIÓN: `. Se muestra tal cual.
- La imagen va al inicio de `cuerpo`: como `![…](url)` si es `markdown`, o como `<p><img …></p>` si es
  `html`. En `texto` nunca hay imagen.

### Lo que debe comprobar la app

1. Que la imagen se vea en el modal de la nota, al ancho disponible y sin desbordarse.
2. Que haya un indicador mientras carga (puede pesar hasta 3 MB, en JPG, PNG o WEBP).
3. Que, si no carga, el texto se lea igual y no salga un error.
4. Que los títulos largos no se corten: con el prefijo pueden pasar de 160 caracteres.
5. Que la misma imagen se vea en la **bandeja de notificaciones**. Ahí `message` siempre es HTML, así
   que llega como `<img>`.

Si ya se ve bien, no hay nada que programar en este punto.

---

## 4. Cobranza personalizada

El colegio puede mandar un aviso escrito a mano sobre cargos vencidos concretos. Llega como cualquier
otro push y queda en la bandeja, con `campania: "avisos_de_adeudo"`, que ya se usaba. **No requiere
cambios.**

Los cargos en «Solo caja» no generan avisos de cobro.

---

## Cómo probarlo

Usar el servidor de **desarrollo**, con la cuenta de pruebas. No hacer cobros reales.

**«Solo caja»** (el bloqueo se pone en la web, en Estados de Cuenta, con el candado del cargo):

1. Bloquear el segundo mes de una serie pendiente. En la app: el primero se puede pagar; el segundo y
   los siguientes salen con candado.
2. Pulsar «seleccionar todo», si existe: no debe tomar los que llevan candado.
3. Quitar el bloqueo y actualizar: todos vuelven a poder pagarse.

**Lista vieja:**

4. Abrir la app y elegir un cargo. **Sin actualizar**, bloquearlo en la web y pulsar «Pagar»:
   **Adquira no debe abrirse**.
5. Lo mismo, pero en modo avión: no debe abrirse y debe ofrecer «Reintentar».
6. Con un cargo de OpenPay: debe verse el mensaje del servidor.

**Avisos:** al publicar un aviso visible le llega un push a **todos los teléfonos registrados**,
también desde desarrollo, porque esa base es copia de la real. Pedirle a Carlos que prepare la prueba.

---

## Pendiente

- [ ] 1. Leer `pagable`, mandar `incluir_bloqueados` y mostrar el candado.
- [ ] 2. Volver a pedir la lista antes de abrir Adquira.
- [ ] 3. Comprobar la imagen en el modal y en la bandeja.
- [ ] Publicar la versión cuando el servidor esté en Producción.
- [ ] Decidir con Carlos si se sube `version_minima`: las versiones anteriores no listan los cargos
      «Solo caja», pero conservan el hueco de la lista vieja (punto 2).
