# Plan — De Material a Liquid Glass

> Redactado el 2026-12-23, a petición de Carlos. **Es un plan: no hay nada implementado, y no se ejecuta ninguna fase hasta que
> Carlos lo pida.**
> Datos medidos ese día en el código de la 1.0.38+48 y en la rama `liquid_glass` de `flutter/packages`.

## 1. En una página

- **Vía elegida: el paquete oficial `cupertino_ui`.** Todavía no trae Liquid Glass publicado (1.1.8), pero el equipo de Flutter
  tiene los componentes hechos en una rama y ya está pasando piezas a `main`. Sin fecha.
- **No se cambia toda la app.** El cristal va solo en lo que **flota sobre el contenido**: barras, botones de acción, diálogos y
  hojas. Las tarjetas, las listas y los importes siguen sobre fondo sólido. Es también el criterio de Apple.
- **Propuesta: cristal en iPhone y Material 3 en Android** (decisión pendiente, §7).
- **Se puede empezar ya** con las fases 1 y 2, que no cambian nada a la vista y dejan la app lista. La fase 3 es una maqueta de
  usar y tirar. **De la 4 en adelante se espera a la versión oficial.**
- Nada de esto entra en la 1.0.38. Cada fase es su propio cambio, con su prueba en iPhone y Android.

## 2. Qué hay hoy

| | Medido el 2026-12-23 |
| --- | --- |
| Archivos con `flutter/material.dart` | 111 en `lib/`, 36 en `test/` |
| Componentes Cupertino en `lib/` | Ninguno |
| `AppBar` | 12, uno por pantalla |
| Barras inferiores | 2: `TotalSeleccionadoBar` y `CarritoTotalBar` |
| `AlertDialog` | 25, en 20 archivos |
| Botones con texto | 65: 35 `TextButton`, 17 `ElevatedButton`, 12 `FilledButton`, 1 `OutlinedButton` |
| `IconButton` | 20 |
| Otros | 1 `Drawer`, 1 `showModalBottomSheet`, 1 `SwitchListTile`, 5 `Card` |

Que cada pantalla monte sus piezas Material a mano es lo que haría caro el cambio. La fase 2 lo arregla.

**Lo nativo ya tiene Liquid Glass** sin hacer nada: share sheet y diálogo de Face ID.

## 3. Opciones

| Opción | A favor | En contra | Veredicto |
| --- | --- | --- | --- |
| **`cupertino_ui` oficial** | Mantenido por Flutter; componentes completos; respeta accesibilidad; baja la calidad solo en aparatos lentos | Sin publicar y sin fecha | **Elegida** |
| `liquid_glass_widgets` (terceros) | Se puede probar hoy; de ahí sale el código que Flutter está incorporando | Su API cambiará al pasar a la oficial; dependencia ajena en la pantalla de cobro | **Solo para la maqueta** |
| Vistas nativas (`UIGlassEffect` en `UiKitView`) | Es el cristal real de iOS | Vistas nativas dentro del árbol de Flutter: rendimiento, gestos y accesibilidad a mano; solo iOS 26+ | No |
| `BackdropFilter` propio | Sin dependencias | Es la imitación descartada el 2026-09-17 | No |

**Lo que ya hay en la rama oficial** y nos serviría: `GlassAppBar`, `GlassScaffold`, `GlassToolbar`, `GlassButton`,
`GlassIconButton`, `GlassDialog`, `GlassModalSheet`, `GlassSwitch`. En `main`, de momento, solo efectos gráficos y una base interna.

## 4. Reglas que no se negocian

Vienen de la maqueta descartada el 2026-09-17 y de las decisiones ya tomadas en `CLAUDE.md`.

1. **Ningún importe sobre cristal transparente.** En las dos barras inferiores, el total va sobre una base casi opaca y solo el
   botón es de cristal. El fallo de la maqueta fue justo ese: se leían los renglones de la lista por detrás.
2. **Nada de cristal en listas ni tarjetas.** La propia documentación de la rama desaconseja la calidad alta en lo que se desplaza.
3. **No se añaden imágenes de fondo** para que el cristal luzca. Lo que se ve a través es el contenido al desplazarse.
4. **La pantalla del pago no se toca** (`PagoWebViewPage`): cristal sobre un WebView es un caso delicado y ahí se cobra.
5. **Con «Reducir transparencia» o alto contraste, fondo sólido.** Con «Reducir movimiento», sin animaciones.
6. **Los avisos siguen siendo diálogos.** Ni Toast ni SnackBar, aunque el paquete traiga `GlassToast`.
7. **Un interruptor para apagarlo todo**, `kLiquidGlassActivado`, igual que `kDecoracionEstacionalActivada`.
8. **Los BLoC, los casos de uso y los datos no cambian.** Es un trabajo solo de `presentation/` y `core/theme/`.

## 5. Fases

### Fase 1 — De `flutter/material.dart` a `material_ui` · se puede hacer ya

Flutter 3.50 ya declara obsoleto el import antiguo (los 147 `info` del análisis). Va primero porque `material_ui` y `cupertino_ui`
son la misma separación del SDK. **Comprobado el 2026-12-23 en el código de los paquetes:**

- `material_ui` (1.14.0) depende de `cupertino_ui`: al hacer esta fase, `cupertino_ui` ya entra en la app.
- `material_ui` trae **su propio** `Theme`, `ThemeExtension` y `Scaffold`, distintos de los del SDK. Por eso el import se cambia en
  **todos los archivos a la vez**: uno que se quede con el antiguo no encontraría nuestro tema ni la decoración estacional.
- **Lo mismo puede pasarles a paquetes que siguen con el Material del SDK:** `pdfx`, `photo_view` y `flutter_spinkit`, sin versión
  migrada en el caso de `pdfx` y `flutter_spinkit`. Mirar en claro y oscuro el visor del ticket y los indicadores de carga.

Pasos:

- Cambiar el import en los 147 archivos.
- Revisar a la vez `google_fonts` 9, `cached_network_image` 4 y `flutter_widget_from_html_core` 0.18, bloqueados por esto mismo.
- **Termina cuando:** 0 `info` por ese motivo, tests en verde y la app se ve **idéntica** en iPhone, Galaxy y Oppo.

### Fase 2 — Una capa propia de componentes · se puede hacer ya

Crear `lib/src/presentation/widgets/diseno/` con una pieza por función. Por dentro, el Material de hoy, sin cambio visible:

| Pieza | Sustituye a |
| --- | --- |
| `BarraSuperiorApp` | Los 12 `AppBar` |
| `BarraInferiorApp` | El contenedor de las dos barras de total |
| `DialogoApp` | Los 25 `AlertDialog` |
| `BotonPrincipalApp`, `BotonSecundarioApp`, `BotonIconoApp` | Los botones |
| `InterruptorApp` | El `SwitchListTile` de Configuraciones |

El estilo se decide en **un solo sitio**, una `ThemeExtension` (`EstiloSuperficies`), como la decoración estacional. Ninguna pantalla
pregunta la plataforma. El aviso de `CLAUDE.md` sobre `context.read` en el AppBar de `EdoCtaPage` y `CarritoPage` sigue vigente.

- **Orden:** Configuraciones (la más simple), Facturas, Notificaciones, Pagos Realizados, y al final Estados de Cuenta y Carrito.
- **Test guardián:** falla si una pantalla vuelve a usar `AppBar` o `AlertDialog` directamente.
- **Termina cuando:** la app se ve idéntica y todas las pantallas usan la capa.
- **Vale la pena aunque Liquid Glass nunca llegue:** hoy cambiar el aspecto de un diálogo son 20 archivos.

### Fase 3 — Maqueta · antes de decidir nada visual

En una rama aparte que **no se fusiona**, con `liquid_glass_widgets` o la rama oficial: Estados de Cuenta, Carrito y un diálogo.

- Capturas lado a lado, hoy y con cristal, en claro y oscuro.
- Scroll medido en modo `profile`, en el iPhone 17 y en el Oppo.
- **Carlos decide si sigue.** Si no convence, el plan acaba aquí y las fases 1 y 2 se quedan como mejora.

### Fase 4 — Adoptar el oficial · BLOQUEADA hasta que se publique

**Se desbloquea cuando** una versión de `cupertino_ui` en pub.dev, no preliminar, exporte los componentes de cristal y su changelog
lo diga. Entonces, una entrega por paso y en este orden:

1. Botones de icono y barra superior de Configuraciones y Facturas.
2. Diálogos y la hoja inferior.
3. Resto de barras superiores.
4. Barras de total de Estados de Cuenta y Carrito, las últimas: ahí se decide un pago.

Ojo: ya tenemos un `GlassContainer` propio (el del login) y el paquete trae otro con el mismo nombre. Renombrar el nuestro antes.

### Fase 5 — Verificación y publicación

| Qué | Criterio |
| --- | --- |
| Legibilidad | Contraste ≥ 4.5:1 en textos e importes, con contenido claro y oscuro pasando por detrás |
| Fluidez | En `profile`, sin tirones al desplazar la lista más larga; sin calentamiento apreciable |
| Accesibilidad | Reducir transparencia, Reducir movimiento, alto contraste, letra al 130 % |
| Tamaños | iPhone pequeño, 17 Pro Max y las dos pantallas del iPhone Duo |
| Android | Idéntico a hoy en Galaxy, Oppo y Android 7 (si se confirma la decisión 1) |
| Marcha atrás | Con `kLiquidGlassActivado = false` la app queda exactamente como antes |

Publicar primero por TestFlight. Mantener el interruptor al menos dos versiones.

## 6. Riesgos

| Riesgo | Qué se hace |
| --- | --- |
| La versión oficial tarda o cambia mucho | Las fases 1 y 2 no dependen de ella; la 4 no empieza hasta que se publique |
| Apenas se nota, por el fondo liso | Es lo que responde la fase 3, antes de invertir más |
| Peor lectura de importes | Reglas 1 y 2, y el contraste como criterio de salida |
| Gasto de batería o tirones | Medir en `profile`; bajar la calidad o volver al fondo sólido |
| Los umbrales de rendimiento del paquete son provisionales | Su documentación los llama experimentales: medir en nuestros teléfonos |
| Se rompen tests que buscan widgets Material | 19 búsquedas por tipo en `test/`: cambiarlas en la fase 2 |

## 7. Decisiones que faltan (Carlos)

1. **¿Android también lleva cristal?** Propuesta: **no**. Técnicamente se puede, pero en Android resulta ajeno, y `minSdk` 24
   incluye teléfonos lentos.
2. **¿Se hacen ya las fases 1 y 2?** Propuesta: **sí**, después de publicar la 1.0.38 y cada una en su versión.
3. **¿Y la maqueta de la fase 3?** Propuesta: tras la fase 2, que la hace mucho más corta.

## 8. Qué mirar en cada actualización de Flutter

- Changelog de `cupertino_ui`: <https://pub.dev/packages/cupertino_ui/changelog>
- Issue general: <https://github.com/flutter/flutter/issues/170310>
- Efectos gráficos: <https://github.com/flutter/flutter/issues/197365>
- Preferencias del sistema: <https://github.com/flutter/flutter/issues/196170>
- Rama con los componentes: <https://github.com/flutter/packages/tree/liquid_glass/packages/cupertino_ui>
