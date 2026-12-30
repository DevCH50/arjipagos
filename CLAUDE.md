# Arjipagos - Aplicación de Pagos

## Descripción

Aplicación móvil Flutter para gestión de pagos. Plataformas: Android e iOS.

## Comandos

```bash
# Desarrollo
flutter run                              # Ejecutar app
flutter pub get                          # Instalar dependencias
flutter pub run build_runner build       # Generar código (injectable)

# Tests
flutter test                             # Ejecutar todos los tests
flutter test --coverage                  # Tests con cobertura

# Build
flutter build apk --release              # APK para Android
./scripts/build_ios.sh                   # Build iOS (restaura LastUpgradeCheck automáticamente)

# Release (script automatizado)
./scripts/release.sh                     # Build APK
./scripts/release.sh 1.2.0               # Build con nueva versión
./scripts/release.sh --install           # Build e instalar en dispositivo
./scripts/release.sh 1.2.0 --install     # Build, versión e instalar
./scripts/release.sh 1.2.0 --bundle      # Build APK + App Bundle (Play Store)

# Utilidades
flutter pub run flutter_launcher_icons   # Regenerar iconos
# NO ejecutar flutter_native_splash:create — ver aviso mas abajo
```

## Assets: qué se empaqueta y qué no

`pubspec.yaml` declara los assets **archivo por archivo**, NO por carpeta. Es
deliberado: declarar `assets/arji/` empaqueta todo lo que haya dentro —incluido
lo que git ignora—, y así se colaron **34 MB** de insumos de diseño y respaldos
dentro de la app (el APK pasó de 95.5 MB a 61.6 MB al sacarlos).

| Carpeta | Se empaqueta | Va al repo | Para qué |
| --- | --- | --- | --- |
| `assets/` | Sí, solo los archivos declarados | Sí | Lo que carga el código en runtime |
| `assets/disenio/iconos/` | No | Sí | Fuentes del icono para flutter_launcher_icons |
| `assets/disenio/iconos/anterior/` | No | Sí | Icono anterior, por si hay que volver atrás |
| `assets/disenio/splash/` | No | Sí | Fuente del splash |
| `otros/` | No | **No** | Almacén local (ver abajo) |

**`assets/disenio/` vive DENTRO de `assets/` y aun así no se empaqueta**, porque lo único que
entra al bundle es lo declarado archivo por archivo. Comprobado con `flutter build bundle`:
`build/flutter_assets/assets/` pesa 364 KB y contiene solo `logo_arji.png` y
`background_shopping.jpg`.

Eso vuelve la regla de arriba **más** crítica, no menos: bastaría con que alguien cambiara la
lista por un `- assets/` para meter los insumos de diseño en la app de golpe. Si algún día hace
falta declarar una carpeta entera, sacar `disenio/` de `assets/` primero.

## `otros/` — el almacén local

**En `otros/` va todo aquello que no debe subir al repositorio pero sí hay que conservar.**

Insumos en bruto, respaldos, material que ya no usa nadie, notas, exportaciones, capturas de
depuración. Si algo hay que guardar y no pinta nada en el repositorio, ahí va. Está en el
`.gitignore` desde siempre, así que basta con mover el archivo dentro para que deje de subir.

Es lo contrario de borrar: nada se pierde, simplemente deja de viajar al remoto. Ante la duda
entre borrar algo y dejarlo en el repo "por si acaso", la respuesta es **moverlo a `otros/`**.

Hoy guarda, entre otras cosas, `otros/sin_usar/` (34 MB de material de diseño que no usa
ningún build) y `otros/iconos_3d/` con las instrucciones del icono de iOS 18.

**Al añadir un asset nuevo:** darlo de alta en `pubspec.yaml` **y** en
`test/unit/assets_declarados_test.dart`, que falla si el código carga algo sin
declarar. Sin ese test, olvidarlo compila pero revienta en runtime con
"Unable to load asset".

## NO ejecutar `flutter_native_splash:create`

El splash generado está **hecho a mano encima de lo que produjo el generador** y
volver a ejecutarlo lo destroza. Comprobado el 2026-08-23: reescribe los cuatro
`styles.xml` (rompiendo el edge-to-edge de Android 15), **borra** los
`drawable-night-*/splash.png`, y cambia `ios/Runner/Info.plist` y
`LaunchScreen.storyboard`.

No depende de la ruta de la imagen: es la versión actual del paquete, que genera
distinto de la que se usó en su día. Si alguien lo ejecuta por error:
`git checkout -- android/app/src/main/res ios/Runner`.

Cambiar el splash implica rehacer a mano el edge-to-edge después. Los drawables
y el storyboard ya generados están versionados; ahí es donde se toca.

## Edge-to-edge de Android 15: hacen falta las DOS mitades

El aviso de Play «Es posible que la vista de extremo a extremo no funcione para todos los
usuarios» salió **tres veces** (1.0.22, y 1.0.33 con todo lo demás limpio). Se quita con dos cosas a
la vez, y ninguna basta sola:

1. **`enableEdgeToEdge()` nativo en `MainActivity.onCreate`**, después de `super.onCreate`. Play
   revisa la `Activity`: el `SystemChrome.setEnabledSystemUIMode(edgeToEdge)` de `main.dart` dibuja
   igual, pero Play no lo ve. Solo es posible porque la base es `FlutterFragmentActivity`
   (desciende de `ComponentActivity`); con `FlutterActivity` no compila.
2. **Ningún `windowDrawsSystemBarBackgrounds`** en los CUATRO `styles.xml` (`values`,
   `values-night`, `values-v31`, `values-night-v31`). `flutter_native_splash:create` lo vuelve a
   meter.

Test guardián: `test/unit/edge_to_edge_android_test.dart`. Desde el 2026-10-08 (1.0.34+43). **Confirmado ese
mismo día: Play ya no dio el aviso al publicar la 1.0.34+43.**

### Y el aviso hermano: «APIs o parámetros obsoletos» — que R8 no ofusque androidx

Arreglar el primero **destapó otro** en la misma 1.0.34+43: *«Tu aplicación usa APIs o parámetros
obsoletos para la vista de extremo a extremo»*, señalando `Window.setStatusBarColor` /
`setNavigationBarColor` en `d.s.M`, `d.t.M`, `d.v.M`. Eran las ramas para Android < 15 del propio
`enableEdgeToEdge()` (`androidx.activity.EdgeToEdgeApi23/26/29`), **ofuscadas por R8**: con el nombre
perdido, Play no las atribuye a la librería y las cuenta como nuestras. Las mismas llamadas del motor
de Flutter, que conserva su nombre, no las señala.

- **La regla:** `-keepnames class androidx.activity.EdgeToEdge* { *; }` en
  `android/app/proguard-rules.pro`. Solo conserva nombres; R8 sigue quitando lo que no se use.
- **Quitar `enableEdgeToEdge()` no es salida**: vuelve el aviso de la sección anterior.
- **No llamar nunca a `statusBarColor`/`navigationBarColor` desde `MainActivity`** ni desde Kotlin
  propio: esas sí serían nuestras, con nombre o sin él. El test lo vigila.
- **El test unitario solo ve el archivo de reglas, no lo que R8 produce.** Lo que mira el binario
  es `./scripts/verificar_edge_to_edge_dex.sh [apk|aab]`: saca el dex con `dexdump` y falla si una
  clase que no sea `androidx` ni `io.flutter` llama a esas APIs. `release.sh` lo ejecuta solo.
  Comprobado el 2026-10-26 en los dos sentidos: con el AAB de antes de la regla da `Ld/s; Ld/t;
  Ld/v;` —lo mismo que Play— y con la regla pasa el APK y el AAB.
- **Si un día falla con otra clase**, es que una actualización de androidx, de un plugin o de AGP
  metió otro llamador: si es de androidx, ampliar el `-keepnames` a su clase; si es de un plugin,
  conservar también su nombre; si es nuestra, quitar la llamada.
- **Y los tipos de la firma de `enable` también conservan nombre** (`ComponentActivity` y
  `SystemBarStyle`), desde la 1.0.36+45. Con solo la regla de `EdgeToEdge*`, la 1.0.35+44 llevaba la
  llamada como `enable$default(Lxh;Lxu0;Lxu0;…)` y Play volvió a dar el **primer** aviso, el de «no
  funcione para todos los usuarios». Comprobarlo en el AAB: `dexdump -d` sobre `base/dex/*.dex` y
  buscar `EdgeToEdge;.enable$default:(Landroidx/activity/ComponentActivity;…`. Es la hipótesis más
  probable, no algo que Play haya confirmado: si el aviso vuelve con la 1.0.36, la causa es otra.

## NO borrar los runtimes de simulador (aunque el proyecto no los use)

**En Xcode 26 el soporte de dispositivo y el runtime del simulador son UN SOLO componente.**
`xcrun simctl runtime delete all` se lleva los dos y deja la Mac **sin poder compilar ni archivar
para iPhone**. Comprobado a las malas el 2026-10-01, liberando espacio.

Es contraintuitivo precisamente por la decisión de más abajo —aquí no se usan simuladores—, así que
borrarlos parece gratis. No lo es.

**Cómo se ve el daño.** El build muere con un mensaje que no menciona simuladores ni plataformas:

```
No Xcode build settings have been found. Please check possible errors above.
Encountered error while building for device.
```

Y `xcodebuild -showdestinations` deja de ofrecer destinos; con `-showdestinations` tras reiniciar
`com.apple.CoreSimulator.CoreSimulatorService` aparece el motivo real:

```
Ineligible destinations for the "Runner" scheme:
  { platform:iOS, id:dvtdevice-DVTiPhonePlaceholder-iphoneos:placeholder, name:Any iOS Device,
    error:iOS 26.2 is not installed. Please download and install the platform from
    Xcode > Settings > Components. }
```

**`xcodebuild -showsdks` da falsa confianza:** sigue listando `iOS 26.2` y
`iPhoneOS.platform` sigue dentro de `Xcode.app`, porque el SDK no es lo que falta. Lo que falta es
el componente de plataforma, cuyo *cryptex* vive fuera, en
`/Library/Developer/CoreSimulator/Cryptex`, y queda en **0B**.

**Arreglo:** `xcodebuild -downloadPlatform iOS`. Son **10.47 GB** y no se puede pedir solo el
soporte de dispositivo: lo que baja se llama «iOS 26.3.1 Universal Simulator» y trae los dos.
Después, verificar con `-showdestinations` que «Any iOS Device» vuelve a estar bajo *Available*,
no bajo *Ineligible*.

**Con Xcode 27.3 (2026-12-23) se compila y se archiva sin ningún runtime instalado** (`simctl list runtimes` sale vacío). La regla
se mantiene: no borrarlos sin motivo.

**Qué sí se puede borrar sin romper nada**, comprobado el mismo día:

| Qué | Cuánto | Nota |
| --- | --- | --- |
| `~/Library/Developer/Xcode/iOS DeviceSupport/<version>` de versiones que ya no lleva ningún aparato | ~6.6 GB cada una | Mirar antes `xcrun devicectl device info details` o `xctrace list devices`: **no borrar la del iOS que lleva el iPhone hoy** |
| `~/Library/Developer/Xcode/DerivedData` | varios GB | Se regenera, **con Xcode cerrado**. Si después sale `Missing package product`, cerrar Xcode y, desde `ios/`: `xcodebuild -resolvePackageDependencies -workspace Runner.xcworkspace -scheme Runner` |
| `~/Library/Caches/org.swift.swiftpm` | ~600 MB | Se regenera, pero obliga a reclonar los 12 repos de Firebase: el primer build después tarda mucho más |
| Instantáneas locales de Time Machine | lo que retengan | Retienen el espacio recién liberado y caducan solas en ~24 h; `tmutil deletelocalsnapshots <fecha>` lo adelanta |
| Archives antiguos | ~215 MB cada uno | **Mover, no borrar**: son los dSYM con los que se simbolizan los crashes de las versiones publicadas. A `otros/archives_ios/` |


## Dos máquinas: la Mac hace iOS, la Linux hace Android

**Los builds están repartidos y no son intercambiables.**

| Máquina | Qué se hace ahí |
| --- | --- |
| **Mac** (Apple silicon, `Mac17,8`) | Solo iOS: limpieza obligatoria, `./scripts/build_ios.sh`, Archive y Distribute a App Store Connect |
| **Linux** | Solo Android: `flutter build apk --release`, `flutter build appbundle --release`, `adb install` y la subida a Play Console |

Las instrucciones de release de abajo describen **el trabajo de Android**, y por tanto solo
aplican en la Linux. En la Mac no hay que lanzarlas: ni siquiera hace falta el SDK de Android.

Dos consecuencias prácticas:

- **No dar por hecho que un APK o un AAB existe en la máquina donde se está.** Si
  `ARJIPAGOS_PROGRESS.md` dice que el AAB "ya está generado", puede estar en la otra máquina
  —o haber desaparecido aquí—: `build/` es local y el `flutter clean` de la limpieza iOS lo
  borra entero. Pasó el 2026-08-24, con el AAB de la 1.0.26+35 listo.
- **Al listar lo que falta para publicar, separar por máquina.** Que iOS esté subido no dice
  nada del estado de Android, y al revés.

## Backend local: la VM de Homestead

**El ArjiApp de desarrollo corre en una VM, no en la Linux:** `~/Projects/Laravel/Homestead-ArjiApp`.
**Autorizado (Carlos, 2026-12-03 y 2026-12-04) a entrar y salir con `vagrant ssh` las veces que
haga falta**, desde ese directorio, sin preguntar.

- Dentro, ArjiApp está en `/var/www/arjiapp` (es `~/Projects/Laravel/ArjiApp`). Responde en
  `http://localhost:8000` desde la Linux; desde los teléfonos, `http://<IP de la Linux>:8000`
  (`hostname -I`).
- La base es el PostgreSQL de la VM. Leer, sí: `vagrant ssh -c "cd /var/www/arjiapp && php artisan
  tinker --execute='…'"`. **Escribir en tablas de negocio o en la configuración, no**: lo hace Carlos
  desde la web (Admin → Configuración, p. ej. el modo mantenimiento).
- Con la VM encendida el emulador de Android no arranca (VirtualBox ocupa KVM) si no es por software, lento pero
  suficiente para una pasada: `ANDROID_I_WANT_MY_TCG=yes emulator -avd Android7_API24 -accel off -no-window -no-snapshot
  -gpu swiftshader_indirect` (2026-12-29).
- Entrar a la VM no es «meterse al backend»: tocar el código de ArjiApp sigue necesitando que
  Carlos lo pida.

## Instrucciones para Release (Agente)

> **Esto se ejecuta en la máquina Linux.** Ver la sección anterior.


**Cuando el usuario diga:** "nueva versión", "release", "sube versión", "build release", "genera APK"

**Ejecutar estos comandos UNO DESPUÉS DEL OTRO, nunca a la vez:**

```bash
# 1. App Bundle
flutter build appbundle --release

# 2. APK, solo cuando haya terminado el anterior
flutter build apk --release
```

**Compilar los dos a la vez rompe el binario sin avisar.** Los dos Gradle comparten `build/` y se pisan.
El 2026-09-17 (1.0.31+40) uno acabó en `BUILD FAILED`; el 2026-12-23 (1.0.38+48) fue peor: los dos
terminaron con «✓ Built» y `armeabi-v7a/libapp.so` quedó **cortada a la mitad**, así que la app no habría
abierto en un teléfono de 32 bits. Ni los tests ni el dex lo ven. Volver a compilar no lo arregla —Gradle
reutiliza el archivo dañado—: hace falta `flutter clean`.

**Después de los builds, verificar el binario — OBLIGATORIO antes de subir a Play:**

```bash
./scripts/verificar_edge_to_edge_dex.sh       # aviso de APIs obsoletas de Play
./scripts/verificar_bibliotecas_nativas.sh    # bibliotecas enteras en las 3 arquitecturas
```

Los dos revisan el APK y el AAB de `build/`, y `release.sh` los ejecuta solo. Si uno falla, **no se sube**:
el primero, por el aviso de edge-to-edge (ver «Y el aviso hermano»); el segundo, porque la app no abriría
en parte de los teléfonos.

**Después de los builds: PREGUNTAR antes de instalar en el dispositivo.**

El Oppo es el teléfono de diario de Carlos, no un banco de pruebas. Y la instalación no es
inocua: el release y el debug tienen firmas distintas, así que hay que **desinstalar primero**
—lo que borra la sesión y los datos de la app—. Pasó el 2026-08-25 con la 1.0.27+36.

**Desde el 2026-11-18 hay dos Android de pruebas, con reparto fijo** (decisión de Carlos):

| Cuándo | Dónde |
| --- | --- |
| Día a día y antes de cada release | **Galaxy S26 Ultra** (`SM-S948B`, Android 17, One UI) |
| Cambios de ciclo de vida, lanzador, push en segundo plano o biometría | **Galaxy y Oppo** (`CPH2639`, Android 16, ColorOS) |
| Antes de subir a Play | Pasada rápida en los dos |

El Oppo ya no aporta «Android viejo» (está a una versión del Galaxy); aporta **ColorOS**, donde
salieron el relanzamiento desde el lanzador y Play reinstalando la versión de la tienda. **Ninguno de
los dos cubre Android 7–9** (`minSdk` 24, el diálogo propio de huella en API < 28).

Las mismas reglas en los dos: cambiar a un build de otra firma obliga a desinstalar y perder la
sesión, y nunca se teclea una tarjeta por adb. **Ojo: Play
actualiza solo** a la versión de la tienda, firmada con la llave de Play: desde ese momento un
release nuestro ya no entra con `adb install -r` (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) y hay que
desinstalar. Pasó en el Galaxy el 2026-11-19, en cuanto salió la 1.0.35+44. Se mira con
`dumpsys package mx.moriah.arjipagos | grep installerPackageName` (`com.android.vending` = Play). Donde
este documento cuenta algo «en el Oppo», es lo que se probó allí en su día.

Para verificar en dispositivo, usar el build de `flutter run` (debug). El release solo se
instala si Carlos lo pide:

```bash
# Solo cuando lo pida. Requiere desinstalar antes: las firmas no coinciden.
adb uninstall mx.moriah.arjipagos
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

**Si especifica versión** (ej: "nueva versión 1.3.0"):

1. Editar `pubspec.yaml` línea `version:` → `version: 1.3.0+N` (incrementar N)
2. Ejecutar builds e instalar

**Rutas de salida:**

- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`

**Reglas de versionado — OBLIGATORIAS:**

1. La versión en `pubspec.yaml` debe ser MAYOR a la publicada en Play Store y App Store. Si coincide o es menor, incrementar patch +1 y build number +1 (ej: `1.0.19+27` → `1.0.20+28`).
2. Si ya existe una versión en `pubspec.yaml` que aún NO ha sido publicada en ninguna tienda, NO crear ni incrementar a una nueva versión. Usar esa versión pendiente para el release. Solo crear versión nueva si el usuario lo indica explícitamente.

**Verificar antes de release a producción:**

- `ApiConfig.isProduction = true`
- Permiso INTERNET en AndroidManifest.xml

## iOS — Archive & Distribute (App Store)

### Limpieza obligatoria antes de cualquier build iOS

> **Todo lo de esta sección ocurre en la Mac.**

Siempre ejecutar esta secuencia antes de Archive o build en dispositivo físico, para garantizar que se usen las últimas versiones:

```bash
flutter clean
flutter pub get
cd ios && pod install
./scripts/build_ios.sh    # En lugar de `flutter build ios` directo
```

Luego abrir `Runner.xcworkspace` (NO `Runner.xcodeproj`).

### Checklist antes de Archive

1. Ejecutar limpieza obligatoria (ver sección anterior)
2. Verificar `ApiConfig.isProduction = true`
3. Abrir `Runner.xcworkspace` (NO `Runner.xcodeproj`)
4. Menú: **Product → Archive**
5. En Organizer: **Distribute App → App Store Connect**

Si Xcode ofrece **"Update to recommended settings"**, rechazarlo: toca ajustes del proyecto
blindados. Lo único que ya no importa es que suba `LastUpgradeCheck`: desde el 2026-09-17 el
Podfile solo pone un **suelo** (`LAST_UPGRADE_MINIMO`), así que un valor mayor se respeta.

### iOS 27 — qué hacía falta y qué está hecho

Revisado el 2026-09-17, con iOS 27 ya publicado (14-sep-2026) y Xcode 27 admitiendo envíos.
**Compilar con el SDK de iOS 27 no es obligatorio hasta abril de 2027**, pero lo que rompe al
compilar con él ya está resuelto:

### La Mac de iOS: Apple silicon desde el 2026-12-23

**`Mac17,8` (M5 Pro), macOS Tahoe 26.7.5, Xcode 27.3 (SDK de iOS 27.3).** La 1.0.37+46 fue la primera versión archivada, subida y
publicada desde ella, el mismo día. Lo que App Store Connect exige desde **abril de 2027**:

1. **Compilar con el SDK de iOS 27** o posterior: hecho.
2. **Capturas del iPhone Duo**, para las apps que usen el SDK de iOS 27.1 o posterior: pendientes (ver abajo).

**La anterior era una MacBook Pro 15" de 2018, Intel.** No admite Tahoe ni Xcode 27 y se quedó en Sequoia 15 y Xcode 26.3: **no
vale como respaldo para publicar desde abril de 2027**. Donde este documento cuenta algo de Xcode 26 o de tiempos «en la Intel»,
es de esa máquina. La migración está en `MIGRAR_A_NUEVA_MAC_2027.md`.

**Flutter va siempre a la par en la Mac y en la Linux.** Hoy, **3.50.4 en las dos**, desde el
2026-12-23 (solo arreglos; ninguno de iOS). El `pubspec.lock` resuelto con una versión fija
paquetes (`test_api` 0.7.14 con la 3.50) que el `flutter_test` de otra no acepta, y un `flutter pub get` en la máquina atrasada
lo reescribiría. Flutter avisa de que dejará de compilar en Macs Intel; a esta ya no le afecta.

**El iPhone Duo** (a la venta el 23-oct-2026, con iOS 27; plegable, dos pantallas):

| | Pantalla exterior | Pantalla interior |
| --- | --- | --- |
| Capturas para App Store Connect | 1398 × 2034 px | 2007 × 2853 px |
| Tamaño aproximado en puntos (÷ 3) | ~466 × 678 | ~669 × 951, casi cuadrada (1.42 : 1) |

Las dos admiten vertical y horizontal; las vistas previas en video son 886 × 1920. Una app que **no**
se compila con el SDK 27.1 corre en la pantalla interior a su tamaño de siempre, en modo
compatibilidad; con el 27.1 ocupa la pantalla entera y tiene que **redimensionarse en vivo** al
plegar y desplegar.

**Qué toca a esta app:**

- **⚠️ Desde la 1.0.37+46 la app se compila con el SDK 27.3**, así que en el Duo ya no corre en modo compatibilidad: debe
  ocupar la pantalla interior entera. **No se ha visto nunca en un Duo ni en su simulador**; es lo primero que hay que mirar.
- **Solo vertical.** `Info.plist` declara solo `UIInterfaceOrientationPortrait`, lleva
  `UIRequiresFullScreen = true` y `main.dart` fija `portraitUp`. En una pantalla casi cuadrada eso
  puede no bastar; **no cambiarlo sin tener el Duo (o su simulador) delante**, porque
  hoy Apple no ha publicado cómo trata esa combinación.
- **Ancho de ~669 pt** en la pantalla interior, el doble de un iPhone pequeño. **Cubierto desde el
  2026-10-07** por `test/widgets/iphone_duo/pantallas_iphone_duo_test.dart`: Login, Menú, Estados de
  Cuenta (los dos emisores), Carrito con un pago, Pagos Realizados, Facturas, Notificaciones y
  Configuraciones, en las dos pantallas del Duo, claro y oscuro, letra al 100 % y 130 % (72 casos).
  Falla con cualquier desborde —comprobado metiendo uno a propósito—. Los tamaños viven en
  `test/helpers/pantallas_iphone_duo.dart`; si el simulador da otros puntos, se cambian **solo
  ahí**. Al añadir una pantalla nueva, darla de alta en la lista del test. Lo que **no** cubre es si
  se ve bien estirada: eso se mira en el simulador.
- **Flutter no da en iOS la bisagra ni las zonas de la pantalla** (`MediaQuery.displayFeatures` solo
  se llena en Android). Esta app no necesita saber dónde está la bisagra: con que se redimensione bien
  es suficiente, y **no se mete ningún paquete de terceros** para eso.

| Requisito | Estado |
| --- | --- |
| Ciclo de vida **UIScene** (sin él la app **no arranca**, no es un aviso) | Hecho: `UIApplicationSceneManifest` en `Info.plist` y `FlutterImplicitEngineDelegate` en el `AppDelegate` |
| Flutter con soporte de Xcode 27 | Hecho: desde la 3.47.4 (hoy 3.50.4), que además trae el arreglo de la pantalla blanca al depurar (#189284) |
| Deployment target ≥ 15.0 (por debajo, el build falla con "Target Integrity") | Hecho: 15.0 en el proyecto y forzado en los pods por el `post_install` |
| Plugins compatibles con escenas | Hecho: `firebase_messaging` 16.7.0, `local_auth_darwin` 2.0.4, `url_launcher_ios` 6.4.2, `webview_flutter_wkwebview` 3.26.1 |
| `LastUpgradeCheck` / `LastUpgradeVersion` | 2730 los dos (Xcode 27.3) |

**La primera vez tarda, y no está colgado.** Al conectar un iPhone con una versión de iOS que la Mac
no ha visto, Xcode muestra *"Copying shared cache symbols from iPhone…"* y se trae unos **5.7 GB** a
`~/Library/Developer/Xcode/iOS DeviceSupport/`. En la Mac Intel fue más de una hora **por
cable** (`xcrun devicectl device info details` → `transportType: wired`). El cuello de botella es el
propio teléfono, no el transporte: quitarle el WiFi o cambiar de cable no lo acelera. Sí ayuda
tenerlo desbloqueado y sin Modo de bajo consumo. **No desconectar ni cerrar Xcode a medias.** Solo
pasa una vez por versión de iOS; las carpetas de versiones que ya no lleva ningún aparato se pueden
borrar (pesan lo mismo cada una).

**Si la Mac no reconoce el iPhone** (2026-12-23): mirar primero si sale en `ioreg -p IOUSB`. Si no sale, es el cable, el puerto o
el permiso de accesorios de la Mac. Si sale pero Xcode no lo lista, falta emparejar: reconectarlo desbloqueado y tocar «Confiar».
`devicectl list devices` solo consulta; `devicectl device info details` puede iniciar un emparejamiento y dejarlo a medias.

Sobre las pruebas en el iPhone:

- **Las pruebas en el iPhone no necesitan depurador.** El botón Run ya usa Release y
  `AppLogger` solo habla en Debug, así que hoy el iPhone no da ni una línea de la app. Push,
  webview del pago, share sheet y Face ID se comprueban mirando la pantalla: sirve una build por
  **TestFlight**. Lo único que exige `flutter run` es leer los avisos de `AppLogger` del cobro
  —el de configuración provisional de Adquira y el rastro del cobro por OpenPay—.

  **Añadida a la lista el 2026-09-24: el cobro de «Otros pagos» por OpenPay en iPhone.** El
  separador de la referencia cambia con la plataforma (`I` en iOS, `A` en Android) y es lo que le
  dice al backend por qué canal entró el pago. Hay test que lo fija en las dos
  (`test/unit/blocs/carrito_pasarela_test.dart`), pero el formulario de OpenPay dentro del
  `WKWebView` solo se ve en un iPhone.

**Probado en el iPhone 17 con iOS 27 el 2026-09-18**, con la 1.0.31+40 lanzada desde Xcode 26.3:

| Qué | Resultado |
| --- | --- |
| Push con la app **minimizada** | Llega; al tocarlo abre la app y refresca el estado de cuenta |
| Push con la app **abierta** | Sale el banner y se actualiza la lista de avisos — lo que estaba roto desde abril |
| Webview del pago | Abre y navega |
| Ticket PDF y factura ZIP, share sheet | Abren y se comparten |
| Face ID | Funciona: probado el 2026-10-01 con la 1.0.32+41, y el 2026-10-07 con la 1.0.33+42 desde el interruptor de Configuraciones |

En iOS 27 el sistema aplica Liquid Glass a lo nativo (share sheet, diálogo de Face ID, webview);
la interfaz de Flutter la pinta la app y no cambia.

**Pendiente permanente: revisar en CADA actualización de Flutter si ya trae Liquid Glass de
verdad.** Encargo de Carlos del 2026-09-17; no hace falta que lo vuelva a pedir. Hoy el SDK no
tiene ninguna clase de ese estilo y `cupertino_ui` sigue reproduciendo el iOS anterior.

**Revisado el 2026-09-24 con Flutter 3.47.4, el 2026-09-28 con 3.47.5 y el 2026-10-06 y 2026-10-07 con 3.47.6 y el 2026-10-08 con 3.47.7 y el 2026-10-26 con 3.47.8 y el 2026-11-18 con 3.50.0 y el 2026-12-04 con 3.50.1 y el 2026-12-18 con 3.50.3 y el 2026-12-23 con 3.50.4: sigue sin haberlo, y hay fecha.** Comprobado contra el
SDK instalado, no contra un artículo:
`grep -rliE "liquidglass|liquid_glass" $FLUTTER/packages/flutter/lib/` **no devuelve nada**, y en
`$FLUTTER/packages/` no hay ningún `cupertino` suelto. El equipo de Flutter declaró en el issue
[#170310](https://github.com/flutter/flutter/issues/170310) que **no** está desarrollando el diseño
Apple'26 dentro de la librería Cupertino actual ni acepta contribuciones: el trabajo irá a un
`package:cupertino` independiente, al desacoplar Material y Cupertino del SDK, **previsto para
finales de 2026**.

**2026-10-01: ese paquete ya existe y se llama `cupertino_ui`** (1.1.1 en pub.dev, de flutter.dev).
Por ahora es una **copia** del Cupertino del SDK: su changelog no menciona Liquid Glass ni ningún
estilo nuevo. A partir de ahora, la revisión de cada actualización incluye **el changelog de
`cupertino_ui`**, que es donde aparecerá primero. **2026-10-06:** Flutter 3.47.6 y `cupertino_ui`
sigue en 1.1.1, sin novedades. **2026-10-07:** `cupertino_ui` 1.1.2, solo arreglos (`CupertinoMagnifier`,
`showCupertinoSheet`); `grep -i liquid` en su `lib/` no devuelve nada. **2026-10-08:** Flutter 3.47.7 y
`cupertino_ui` sigue en 1.1.2, sin novedades. **2026-10-26:** Flutter 3.47.8 y `cupertino_ui` 1.1.4,
solo arreglos (`CupertinoMagnifier`, `CupertinoPicker`); su changelog no menciona Liquid Glass.
**2026-11-18:** Flutter 3.50.0 y `cupertino_ui` 1.1.7, solo arreglos (`CupertinoSlider`,
`CupertinoSheetRoute`, `CupertinoActionSheet`); ni el SDK ni el changelog mencionan Liquid Glass.
**2026-12-04:** Flutter 3.50.1 y `cupertino_ui` sigue en 1.1.7, sin novedades.
**2026-12-18:** Flutter 3.50.3 y `cupertino_ui` 1.1.8, solo arreglos
(`CupertinoNavigationBarBackButton`, `CupertinoTextSelectionToolbar`); nada de Liquid Glass.
**2026-12-23** (y revisado el 2026-12-29)**:** Flutter 3.50.4 y `cupertino_ui` 1.1.8, sin Liquid Glass en lo publicado. **Pero ya se está haciendo:** en
`flutter/packages` tienen una rama `liquid_glass` y en diciembre pasaron a `main` los shaders, `ProgressiveBlur` y un
`StyleVariant` interno (PR 13971, 13992, 13731, 14092). Sin fecha. Seguirlo en los issues 197365 y 196170 de `flutter/flutter`.
Usarlo exigirá añadir `cupertino_ui`; la app es Material 3, así que no cambiará sola.
**El plan de migración está en `PLAN_LIQUID_GLASS.md`**: leerlo antes de proponer o tocar nada de esto.

Lo que hay en pub.dev —`cupertino_liquid_glass`, `liquid_glass_widgets`, `cupertino_native`— es o
bien una imitación con `BackdropFilter`/shaders, o bien *platform views* nativas. Lo primero es la
maqueta que ya se descartó (ver abajo); lo segundo mete vistas nativas en medio del árbol de
Flutter, con su coste de rendimiento y sin arreglar el motivo real del descarte —que las pantallas
tienen **fondo liso** y no hay nada que desenfocar—. **La respuesta hoy sigue siendo no.** Volver a
mirarlo cuando aparezca el `package:cupertino` oficial.

Ese día se montó una maqueta imitándolo con `BackdropFilter` y se vio en el Oppo. **Descartada**,
por tres motivos que siguen valiendo mientras no haya soporte oficial: (1) por la barra inferior
translúcida se leían los renglones de la lista que pasaban por detrás, justo donde el usuario
compara importes, y en oscuro era peor; (2) las pantallas tienen **fondo liso**, así que no hay
nada que desenfocar —para que se notara habría que meterles una imagen de fondo, que es un
rediseño mayor—; y (3) era una imitación que habría que tirar después. Cuando haya soporte
oficial, proponerlo con la misma maqueta comparativa y medir el scroll en modo `profile`.

### Apariencias del icono (iOS 18) — decidido: NO se usan

**Resuelto el 2026-08-23. El catálogo no lleva variantes Dark ni Tinted, y es
deliberado.** No volver a añadirlas sin leer esto entero.

**Por qué.** `AppIcon.appiconset` está en formato antiguo: 11 entradas `iphone`,
13 `ipad`, 1 `ios-marketing`, y **ningún slot `universal`**. En ese formato
**Xcode no muestra el control "Appearances" en el inspector** — no existe ningún
hueco Dark/Tinted donde soltar un PNG. Habilitarlo exige migrar al formato
*single-size* (un solo 1024 universal), lo que **borra las 25 entradas por
tamaño**, y el objetivo de despliegue es iOS 15.

**Qué pasa si alguien arrastra PNG al catálogo.** Xcode los copia dentro de
`AppIcon.appiconset/` pero **no los referencia en `Contents.json`**, porque no hay
slot al que asignarlos. Quedan como *huérfanos* y Xcode avisa en cada build:

```
The app icon set "AppIcon" has N unassigned children.
```

Es un **aviso amarillo** —no bloquea build, instalación, Archive ni la subida a
App Store Connect— pero ensucia el log. Pasó dos veces el 2026-08-23 antes de
entender la causa.

**Estado actual.** El appiconset tiene 25 entradas en `Contents.json` y 21 PNG,
con **0 huérfanos y 0 fantasmas**. Verificable así:

```bash
python3 -c "
import json,os
p='ios/Runner/Assets.xcassets/AppIcon.appiconset'
d=json.load(open(p+'/Contents.json'))
refs={i.get('filename') for i in d['images'] if i.get('filename')}
files={f for f in os.listdir(p) if f.endswith('.png')}
print('HUERFANOS (causan el aviso):',sorted(files-refs) or 'ninguno')
print('FANTASMAS (rompen el build):',sorted(refs-files) or 'ninguno')
"
```

En iOS 18+ el sistema aplica su propio tratamiento automático al icono normal en
modo oscuro y con tinte. Se pierde el control fino sobre esas dos variantes; a
cambio, el catálogo queda coherente y sin avisos.

**Dónde está el material, por si algún día se retoma:**

| Ruta | Qué hay |
| --- | --- |
| `assets/disenio/iconos/` | Fuentes 3D, incluidas `icono_ios_oscuro_3d.png` e `icono_ios_tinte_3d.png` (1024×1024). Va al repo, **no** se empaqueta |
| `otros/iconos_3d/` | Los `Icon-App-1024x1024@1x-dark.png` y `-tinted.png` que estuvieron versionados hasta el 2026-08-23. **No** va al repo (`otros/` está en `.gitignore`) |

Retomarlo implica la migración a *single-size* y volver a probar el icono en
dispositivo antes de un Archive. **No** editar `Contents.json` a mano: además de
ser frágil, `flutter_launcher_icons` lo reescribe entero en cada ejecución.

Para deshacer cualquier cambio del catálogo: `git checkout ios/Runner/Assets.xcassets/`.

### Configuración crítica — NO modificar sin revisar

| Archivo           | Valor fijo                                    | Motivo                                           |
| ----------------- | --------------------------------------------- | ------------------------------------------------ |
| `project.pbxproj` | `LastUpgradeCheck = 2730`                     | Xcode 27.3, el instalado en la Mac. Es un **suelo**: si Xcode lo sube, se respeta |
| `Runner.xcscheme` | `LastUpgradeVersion = "2730"`                 | Mismo motivo                                     |
| `AppDelegate.swift` | el delegate de `UNUserNotificationCenter` lo pone el **plugin** | Con `self` de delegate, `onMessage` no llega a Dart. Ver abajo |
| `Runner.xcscheme` | `LaunchAction buildConfiguration = "Release"`  | El botón Run instala un build AOT autónomo en el iPhone físico (sobrevive cerrar/reabrir). Flujo solo-dispositivo; no se usan simuladores |
| `Runner.xcscheme` | `ArchiveAction buildConfiguration = "Release"` | El Archive/Distribute usa ESTA acción (no LaunchAction) |
| `Podfile`         | `objective_c` usa `dwarf`                     | XCFramework precompilado — no puede generar dSYM |
| `Package.swift` (SPM generado) | plataforma `.iOS("15.0")`        | Firebase exige 15.0; el `post_install` del Podfile lo fuerza |

### Errores conocidos y soluciones

**Ruido normal en la consola de Xcode — NO son fallos**

Estos mensajes salen en cada arranque y **no hay nada que corregir**. Verificados
en iPhone 17 Pro Max con iOS 26.6.1 el 2026-08-23, ampliados el 2026-08-24 tras
recorrer todos los módulos de la app, y de nuevo el 2026-08-26 con la 1.0.28+37
(las cinco últimas filas). La fila de `xpc_user_sessions_get_foreground_uid` se añadió el
2026-08-28 con la 1.0.29+38, al entrar a pagar. Las dos últimas filas se añadieron el
2026-09-09 con la 1.0.30+39, al arrancar en el iPhone 17. Las filas a partir de
`non-launching port` se añadieron el 2026-09-18 con la 1.0.31+40 en **iOS 27**, recorriendo pago,
tickets, facturas y los push en los dos planos; se buscaron también en los paquetes SPM y en los
plugins de `~/.pub-cache`. La fila de `RBSAssertionErrorDomain Code=2` se añadió el 2026-10-01 con
la 1.0.32+41, al abrir el formulario de OpenPay en el iPhone 17. Las de `InAppReviewPlugin`,
`/app/id6760574386` y `TUIKeyplaneView` se añadieron el 2026-10-07 con la 1.0.33+42, probando
Configuraciones. Las cuatro anteriores a `Message from debugger` se añadieron el 2026-10-08 con
la 1.0.34+43, pagando por Adquira en el iPhone 17. Las de `WebProcessProxy::gpuProcessExited` y
`remainingRunTimeInSeconds` se añadieron el 2026-12-04 con la 1.0.36+45 en iOS 27, abriendo varias
veces la webview del pago. Ninguno de estos símbolos aparece
en `lib/`, `ios/Runner/` ni en los Pods — se comprueba con `grep -rI` antes de darlos por ruido:

| Mensaje | Qué es |
| --- | --- |
| `FIRMessaging ... will swizzle remote notification receiver handlers` | Firebase avisa de que intercepta los handlers de push. Silenciarlo con `FirebaseAppDelegateProxyEnabled = NO` obliga a implementarlos a mano: **no tocar**, rompería las notificaciones |
| `FlutterView implements focusItemsInRect:` | Log interno del engine de Flutter sobre UIKit |
| `Using the Impeller rendering backend (Metal)` | Informativo, y es buena señal |
| `empty dSYM file detected` en `objective_c` | Esperado: es un XCFramework precompilado sin debug info. Lo que exige App Store Connect es que el **UUID** del dSYM coincida con el del binario, y coincide (comprobar con `dwarfdump --uuid`) |
| `Unable to simultaneously satisfy constraints` con `_UIModernBarButton` / `_UIButtonBarButton` | Bug interno de UIKit en la barra del *share sheet* nativo. Todas las clases implicadas son de UIKit, ninguna del proyecto. UIKit se autorepara |
| `LaunchServices`, `canmaplsdatabase`, `sandbox extension`, `RBS`, `usermanagerd`, `WebContent`, `GPUProcessProxy IdleExit` | Ruido del sistema por permisos que una app normal no tiene |
| `Failed to request default share mode` / `error fetching item for URL` al abrir un PDF o ZIP | Ruido de LaunchServices al resolver el tipo de archivo desde `open_filex`. Los archivos abren bien |
| `Reading from public effective user settings` | El sistema leyendo preferencias. Informativo |
| `Gesture: System gesture gate timed out` | UIKit cierra el reconocedor de gestos de borde cuando vence el plazo sin que el gesto se complete. Sale al navegar con gestos |
| `RTIInputSystemClient ... dismissAutoFillPanel ... requires a valid sessionID` | iOS intenta cerrar el panel de autorrelleno cuando ya no hay sesión de texto activa. Es constante en Flutter porque el engine gestiona su propio `TextInput` y UIKit no se entera. Sale una línea por cada teclado que se cierra |
| `Snapshotting a view (UIKeyboardImpl) that is not in a visible window` | UIKit fotografía su propio teclado para la animación de salida cuando ya lo quitó de pantalla. Clase de UIKit, no del proyecto |
| `The variant selector cell index number could not be found` | UIKit construyendo las celdas de variantes del teclado (los tonos de piel y variantes de presentación de emoji). Sale en tandas, una línea por celda. Comprobado el 2026-08-25: el símbolo no aparece en `lib/`, `ios/Runner/` ni en los Pods — no sale del proyecto |
| `containerToPush is nil, will not push anything to candidate receiver for request token: …` | El subsistema de continuidad de iOS evaluando si hay algo que ofrecer a un dispositivo cercano. No hay actividad que empujar, así que no empuja nada. Sale intercalado con las tandas del teclado |
| `Unable to hide query parameters from script (missing data)` | WebKit intentando aplicar su protección contra rastreo por enlace en el `WKWebView` del pago, sin datos que aplicar |
| `WebProcess::markAllLayersVolatile: Failed to mark layers as volatile` | WebKit liberando las capas de la webview al dejar de estar en primer plano |
| `xpc_user_sessions_get_foreground_uid() failed with error 1 - Operation not permitted` | El proceso `WebContent` de WebKit preguntándole a XPC qué sesión de usuario está en primer plano. Su sandbox —más estrecho que el de la app— no tiene ese permiso: la consulta falla, WebKit sigue adelante y no usa el dato para nada. Sale al abrir el `WKWebView` del pago, una línea por proceso. **Ver dos PID distintos de `WebContent` es normal**: es el *process swap* de WebKit al navegar a otro origen (la pasarela mandando del sitio de Adquira al del banco) |
| `Failed to terminate process … RBSRequestErrorDomain Code=3 "No such process found"` | WebKit cerrando un proceso `WebContent` que ya había salido solo. Llega tarde y no encuentra a quién matar |
| `Error acquiring assertion … RBSAssertionErrorDomain Code=2 "Specified target process N does not exist"` | La tercera de la misma familia: WebKit pidiendo una `assertion` sobre un `WebContent` que ya no existe. Se distingue de las dos de arriba por el dominio y el código — `RBSServiceErrorDomain` 1 es el permiso negado, `RBSRequestErrorDomain` 3 el cierre que llega tarde, y este 2 el proceso que ya se fue. Sale en el *process swap* de la webview, al navegar de la pasarela a nuestra URL de retorno |
| `[PID=N] WebProcessProxy::gpuProcessExited: reason=IdleExit` | La misma salida por inactividad del proceso de GPU de WebKit que `GPUProcessProxy … IdleExit`, contada desde cada proceso `WebContent` que lo usaba. Sale al cerrar la webview del pago |
| `ProcessAssertion::remainingRunTimeInSeconds failed to get identifier for process with PID=0` | WebKit preguntando cuánto tiempo en segundo plano le queda a un proceso que aún no tiene PID o que ya terminó (`PID=0`). De la familia de las `assertion` de arriba; sale en el *process swap* de la webview |
| `-- LLDB integration loaded --` | El depurador de Xcode adjuntándose. Solo sale al correr desde Xcode, nunca en la app instalada |
| `Thread Performance Checker … waiting on a thread without a QoS class` con traza a `third_party/skia/include/private/SkSemaphore.h:79` | Inversión de prioridades **dentro del engine**. El hilo principal espera en un semáforo de Skia, cuyos hilos de trabajo (`SkTaskGroup`/`SkExecutor`) se crean sin QoS. Es `user-interactive` porque desde Flutter 3.47 el hilo de UI va **fusionado con el de plataforma** en iOS: por eso el backtrace enseña frames de Dart (`App`, `kDartSnapshotText`) colgando de `UIApplicationMain`. Lo detecta `libRPAC.dylib`, que **solo inyecta Xcode al lanzar desde el IDE** — no viaja en el binario que sube a App Store. Que aparezca Skia con Impeller activo no es contradicción: Impeller dibuja, pero Skia sigue haciendo trabajo de CPU como decodificar imágenes, y de ahí que salga en el arranque. **Ningún frame sale de `lib/` ni de `ios/Runner/`**, así que no hay nada que corregir. Se puede apagar en Edit Scheme → Run → Diagnostics, pero eso escribe en `Runner.xcscheme`, que es archivo blindado: desmarcarlo sin commitear no rompe nada. Comprobado el 2026-09-09 en iPhone 17: la app arrancó y navegó con normalidad |
| `non-launching port is incompatible with service identifier "com.apple.PointerUI…"` | El sistema de puntero de iOS 27 (trackpad o ratón). Sale al arrancar |
| `WebContent[…] Couldn't open <private> due to No such file or directory` / `Permission denied` | El proceso aislado de WebKit tanteando archivos del sistema que su sandbox no alcanza. Una tanda por cada apertura de la webview del pago |
| `Error acquiring assertion … web-browser-engine.rendering/networking/webcontent` y `Failed to acquire RBS assertion 'XPCConnectionTerminationWatchdog'` | WebKit pidiendo un permiso reservado a los navegadores (BrowserEngineKit). Se lo niegan y la webview sigue igual |
| `Only support loading options for CKShare and SWY types` / `error fetching file provider domain` | El share sheet preguntando por iCloud y «Compartido contigo» al abrir un PDF o ZIP |
| `Plugin query method called` | El share sheet buscando las extensiones instaladas |
| `Starting a zoom transition from a nil view will trigger a fallback transition` | La vista previa del archivo se abre sin vista de origen y usa la animación normal. Solo estética |
| `cannot add handler to 0 from 0 - dropping` | Ruido interno de iOS, a ráfagas durante el uso normal |
| `… may only be set for UIKBDynamicRenderFactory, changes not saved` | El teclado de iOS configurándose. Cinco líneas cada vez que aparece |
| `Unable to simultaneously satisfy constraints` con `TUIPredictionViewCell` / `TUICandidateGradientContentLabel` | Como el de `_UIModernBarButton`, pero en la barra de predicciones del teclado. UIKit se autorepara |
| `Unable to simultaneously satisfy constraints` con `TUIKeyplaneView` / `TUIKeyboardContentView` / `UIKeyboardImpl` | El mismo, en el cuerpo del teclado (`_UITemporaryLayoutHeight` contra `TUIKeyplane.height`). Clases de UIKit; se autorepara |
| `InAppReviewPlugin: handle openStoreListing` | El plugin `in_app_review` avisando de que abre la ficha de la tienda. Sale al pulsar «Calificar la app» en Configuraciones |
| `sandbox_extension_issue_file failed for /app/id6760574386` / `unable to make sandbox extension` | iOS intentando tratar la ruta de la URL de la App Store como un archivo. `6760574386` es nuestro `AppUrls.appStoreId`, así que apunta a la ficha correcta, y la App Store abre igual |
| `Conversion error! {{0, 956}, {440, 320}} was converted to …` | UIKit recalculando el marco del teclado (`440 × 956` es la pantalla del 17 Pro Max) mientras la ventana se encoge al minimizar, o con alto `0` si el teclado ya estaba oculto. Una línea por fotograma |
| `Client not entitled … com.apple.runningboard.process-state` / `elapsedCPUTimeForFrontBoard couldn't generate a task port` | iOS intentando medir la CPU de la app con un permiso que una app normal no tiene |
| `sandbox_extension_issue_file failed for /var/containers/Bundle/Application/…/Runner.app` / `Could not create a sandbox extension` | El sistema intentando emitir una extensión de sandbox sobre el propio paquete de la app, que es de solo lectura. Sale una vez al arrancar |
| `UAFCommonUtilities copyBootSessionUUID … Operation not permitted` y tandas de `UAFAssetSetConsistencyToken … com.apple.linguisticdata` | El teclado cargando sus datos lingüísticos (predicción, autocorrección). Pide el UUID de arranque del kernel, el sandbox se lo niega y sigue con uno vacío. Sale al abrir el primer teclado |
| `RTIInputSystemClient … textSuggestionsChanged: Can only set suggestions for an active session` / `performInputOperation … UIEmojiSearchOperations` | De la familia de `dismissAutoFillPanel`: el teclado mandando sugerencias o la búsqueda de emoji a una sesión de texto que Flutter ya cerró |
| `Failed to terminate process: Error Domain=com.apple.extensionKit.errorDomain Code=18` con `RBSRequestErrorDomain Code=3` dentro | La misma de `No such process found`, envuelta por ExtensionKit: WebKit cerrando un `WebContent` que ya había salido |
| `Reported frame time is older than the last one; clamping` | El motor de Flutter corrigiendo microsegundos entre dos cuadros. Visto el 2026-12-23 con la 1.0.37+46 |
| `Message from debugger: killed` | **No es un crash.** Es el depurador terminando el proceso: sale al pulsar Stop en Xcode o al relanzar. Un crash de verdad trae otra firma —una señal (`EXC_BAD_ACCESS`, `SIGABRT`) o una línea `Fatal error:`— y ninguna de las dos aparece aquí |

**Con el botón Run no sale NI UNA línea de la app, y es lo esperado**

`AppLogger._log()` está envuelto en `if (kDebugMode)`, y el botón **Run** de Xcode usa
`LaunchAction buildConfiguration = "Release"`. Resultado: en el iPhone físico la consola es
solo sistema, Flutter y WebKit — cero salida de ArjiPagos. **Un log sin líneas de la app no
significa que algo no se ejecutara.**

Consecuencia a tener presente: **los avisos del cobro también son invisibles ahí** —el de
configuración provisional de Adquira (`CarritoBloc._cobrarPorAdquira`) y el
`[Carrito] Cobro por OpenPay — ref: … | Emisor fiscal 2` de `_cobrarPorOpenpay`, que es el rastro
con el que se sigue un cobro de "Otros pagos"—. Para verlos hace falta `flutter run`, que fuerza
Debug. Comprobado el 2026-08-28 y de nuevo el 2026-09-24.

**Si sale una línea `flutter:` con el botón Run, es un fallo.** El 2026-10-08 salieron
`flutter: Respuesta JSON: {…}` y `flutter: Pago exitoso: …`: `PagoResponseHandler` usaba
`debugPrint`, que **escribe también en Release** —y en la app publicada, en el registro del
teléfono—. Pasado a `AppLogger`. Test guardián: `test/unit/sin_debugprint_en_lib_test.dart`, que
falla con cualquier `print`/`debugPrint` en `lib/` fuera de `AppLogger`.

**Error: `Failed to change device orientation ... BSActionErrorDomain Code=1`**

- Causa: `main.dart` pedía `DeviceOrientation.portraitDown`, pero el `Info.plist`
  solo declara `UIInterfaceOrientationPortrait`, y los iPhone con Dynamic Island
  no admiten upside-down por hardware. iOS respondía `response-not-possible`.
- Solución (aplicada el 2026-08-23): `setPreferredOrientations` pide **solo**
  `portraitUp`. No añadir `portraitDown` sin declarar antes
  `UIInterfaceOrientationPortraitUpsideDown` en el `Info.plist` — y aun así no
  funcionará en iPhone moderno.

**Error: "Missing dSYM" al subir a App Store Connect**

- Causa: pod `objective_c` es XCFramework precompilado, no puede generar dSYM
- Solución: ya está en `Podfile` — el pod usa `dwarf` en vez de `dwarf-with-dsym`
- Si reaparece, verificar que el bloque `if target.name == 'objective_c'` siga en el Podfile y correr `pod install`

**Flujo de ejecución: solo dispositivo físico (sin simuladores)**

- Decisión del proyecto: NO se usan simuladores (consumen mucho espacio). **Única excepción: el del iPhone Duo**, para sus capturas y para ver la app en él. El botón **Run** de Xcode usa `LaunchAction buildConfiguration = "Release"`, que instala en el iPhone físico un build AOT **autónomo** que sobrevive cerrar/reabrir la app.
- Un build **Debug** en dispositivo físico es "tethered-only" (JIT): funciona conectado a la Mac pero **crashea al cerrarlo y reabrirlo suelto**. Por eso NO se usa Debug para correr en dispositivo.
- Las configs `Release` y `Profile` tienen `SUPPORTED_PLATFORMS = iphoneos` (solo dispositivo). Con `LaunchAction = Release`, Xcode no ofrece simuladores — es intencional.
- Si algún día se necesita el simulador o hot reload: usar `flutter run` (fuerza Debug) o cambiar temporalmente `LaunchAction` a `Debug` en **Edit Scheme**, pero NO commitear ese cambio (el valor versionado debe seguir en `Release`).
- El **Archive** NO depende de la `LaunchAction`; usa la `ArchiveAction`, que también está en `Release`.

**Error: "The package product 'firebase-core'/'firebase-messaging' requires minimum platform version 15.0 ... but this target supports 13.0"**

- Causa: el proyecto usa Swift Package Manager. Flutter regenera `ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift` con el default `.iOS("13.0")` en cada `flutter pub get` / `flutter clean`, pero Firebase exige 15.0. La corrección de Flutter (`updateMinimumDeployment`) solo se aplica en `flutter build ios` por CLI, NO al compilar desde Xcode.
- Solución permanente (automática): el `post_install` del `Podfile` fuerza la plataforma a `.iOS("15.0")` en cada `pod install`. Como `pod install` es parte del flujo manual (`flutter clean && flutter pub get && pod install`) y de todo `flutter build`, la corrección es automática.
- NO borrar ese bloque del Podfile. Si el error reaparece, correr `pod install` desde `ios/` y verificar que `Package.swift` quede en `.iOS("15.0")`. NO editar el `Package.swift` a mano (es efímero y se regenera).

**`UIViewControllerBasedStatusBarAppearance` va en `true` — no devolverlo a `false`**

Con `false`, Flutter usa `setStatusBarStyle`, que iOS 27 ignora al compilar con su SDK (`… is a no-op on 27.0 and later` en la
consola): la app deja de decidir el color de la hora y la batería. Desde el 2026-12-23. Test:
`test/unit/ios_barra_de_estado_test.dart`.

**Avisos amarillos de los plugins: los apaga `scripts/silenciar_avisos_plugins.sh`**

- `firebase_messaging`, `flutter_local_notifications`, `in_app_review` y `open_filex` van por Swift Package Manager, y ahí no
  llegan los `GCC_WARN_INHIBIT_ALL_WARNINGS` del Podfile. El script los compila desde una copia en
  `ios/Flutter/ephemeral/PluginsSilenciados/` con los avisos apagados; ni su código ni `~/.pub-cache` cambian.
- Lo lanzan solos `pod install` y `build_ios.sh`. **Si los avisos vuelven**, es que algo rehízo los enlaces:
  cerrar Xcode y ejecutar el script.
- **En la Mac, `flutter test` y `flutter analyze` van con `--no-pub`**: sin él hacen un `pub get` por dentro y los avisos
  vuelven (comprobado el 2026-12-23). Quitar `--no-pub` solo tras cambiar dependencias, y ejecutar el script después.
- **Tapa también uno real:** `firebase_messaging` 16.7.1 declara `scene:willConnectToSession:options:` como `void` y Flutter
  espera un `BOOL`. Al actualizarlo, quitarlo de la lista del script y mirar si ya está corregido.

**Nota: `LastUpgradeCheck` / `LastUpgradeVersion` ya no los degrada Flutter**

- Flutter los bajaba a `1510` en cada build porque no reconocía el Xcode instalado. **Flutter 3.47
  ya no lo hace**: su migración se salta cualquier valor igual o superior a 1510 (comprobado en
  `xcode_project_object_version_migration.dart`, "Skip if the value is already at or above").
- El `post_install` del `Podfile` mantiene el blindaje como red de seguridad, pero desde el
  2026-09-17 **solo sube**: `LAST_UPGRADE_MINIMO` (hoy `2730`) es un suelo, y un valor mayor
  escrito por Xcode se respeta. Bajárselo a la fuerza dejaría el aviso "Update to recommended
  settings" para siempre.
- Al cambiar de versión de Xcode, tocar **solo** `LAST_UPGRADE_MINIMO` en el `Podfile` y
  `TARGET_VERSION` en `scripts/build_ios.sh`.

**En Android, el aviso con la app abierta lo pinta `mostrarAvisosEnPrimerPlano()` — y no exige data-only**

Con la app en primer plano Android **no pinta el push por su cuenta**, ni siquiera con bloque
`notification`. Lo tapa `FcmService.mostrarAvisosEnPrimerPlano()`, desde el 2026-09-18.

**No copiarle la condición `esDataOnly` del background.** Allí sí hace falta —el sistema ya pintó el
aviso antes de que Dart arrancara y otro sería un duplicado—; aquí volvería a perder todos los
avisos normales. Y **no activarlo en iOS**: el banner ya lo saca
`setForegroundNotificationPresentationOptions`, y saldría dos veces.

Qué se enseña lo decide `textoVisibleDelPush()`, el mismo en los dos caminos. **`hayContenido` no es
`titulo.isNotEmpty`**: el título siempre cae en `'ArjiPagos'` si falta, así que mirarlo haría que
cada push de puro refresco pintara una notificación vacía. Test: `test/unit/services/fcm_primer_plano_test.dart`.

**El `device_id` vive en `SecureStorage`, JAMÁS en `SharedPref`.** Mismo motivo que la biometría:
`logout()` hace `sharedPref.clear()`, y el id tiene que sobrevivir al cierre de sesión para que el
siguiente login actualice la fila del aparato en vez de crear otra. Lo genera y guarda
`DispositivoStorage`, una vez y para siempre. La columna del backend es **única**; que en iOS vaya
con `first_unlock_this_device` es lo que impide que el iCloud Keychain lo copie a otro iPhone. Test
guardián: `test/unit/dispositivo_id_no_en_sharedpref_test.dart`. El contrato con el servidor está en
`ENCARGO_DEVICE_ID.md`, en la raíz de ArjiApp.

**Las notificaciones en primer plano dependen de quién sea el delegate — no tocar el AppDelegate**

`AppDelegate.swift` llama a `FLTFirebaseMessagingPlugin.configureNotificationCenterDelegate()`
y **no** implementa `willPresent`. Es lo que pide el README del plugin para apps con UIScene: los
plugins se registran después de `didFinishLaunching` y Apple exige el delegate antes.

**No volver a `UNUserNotificationCenter.current().delegate = self` con un `willPresent` propio.**
El plugin ve que `self` es un `FlutterAppDelegate`, decide no ponerse de delegate y confía en que
Flutter le reenvíe la llamada; un `willPresent` sobrescrito corta ese reenvío y
`FirebaseMessaging.onMessage` **no llega nunca a Dart** con la app abierta. Estuvo así desde el
2026-04-17: en iPhone, el push de pago no refrescaba el estado de cuenta ni metía el aviso en la
lista. Los push silenciosos (la tirilla de avisos) sí funcionaban, porque entran por
`didReceiveRemoteNotification`. Cómo se ve el banner lo decide Dart, en
`FcmService.configurarHandlers`. Test guardián: `test/unit/ios_delegate_notificaciones_test.dart`.

## Bloqueo biométrico (Face ID / huella) — tres cosas que no se pueden tocar

Añadido el 2026-08-25 con `local_auth` 3.x. El plan completo está en `PLAN_FACE_ID.md`; lo que
falta del backend, en `PLAN_FACE_ID_BACKEND.md`. **Solo está hecho el cerrojo** —pedir la
identidad al volver a la app—, que es 100 % local y no habla con el servidor. El login
biométrico está sin hacer y espera tres endpoints.

**1. `MainActivity` extiende `FlutterFragmentActivity`, no `FlutterActivity`.**
`BiometricPrompt` de androidx necesita una `FragmentActivity` para adjuntar su fragmento. La
guarda del *launcher relaunch bug* del `onCreate` se conserva intacta y sigue funcionando
(comprobado: la tarea se queda en `sz=1` tras un intent del launcher).

**2. `NormalTheme` deriva de AppCompat en `values/` y `values-night/`. No devolverlo a
`@android:style/Theme.*`: es un CRASH, no un detalle estético.**
`androidx.biometric` 1.1.0 pinta su propio diálogo con `androidx.appcompat.app.AlertDialog$Builder`
cuando `isUsingFingerprintDialog()` da true, y ese constructor revienta con *"You need to use a
Theme.AppCompat theme"* si el tema no desciende de AppCompat. Ocurre con `SDK_INT < 28` —el
`minSdk` aquí es 24— y también en API 28 sin sensor de huella. Verificado leyendo el bytecode.
Los `values-v31/` **no** se tocaron: cubren API 31+, donde ese camino no se toma, y son los que
mandan en el edge-to-edge. `LaunchTheme` tampoco.

**3. La preferencia del bloqueo vive en `SecureStorage`, JAMÁS en `SharedPref`.**
`AuthRepositoryImpl.logout()` hace `sharedPref.clear()`. Lo que se guarde ahí se borra en cada
cierre de sesión — que es exactamente cuando el login biométrico lo va a necesitar. Sería un
fallo silencioso, sin crash. Hay test guardián:
`test/unit/biometria_no_en_sharedpref_test.dart`.

**Detalles de diseño que parecen arbitrarios y no lo son:**

- El cerrojo es un **overlay en el `builder` del `MaterialApp`**, como `ActualizacionObserver`.
  No es una ruta del `Navigator`: ver la sección de abajo sobre el *Stack Overflow*.
- **Gracia de 30 s** antes de bloquear al volver del segundo plano, y **nunca** encima de
  `pago_webview`. Sin eso, el cerrojo salta cuando el usuario sale a copiar el código que le
  mandó el banco y no puede terminar de pagar. La ruta visible la sigue `RutaActualObserver`,
  para no tocar `PagoWebViewPage`.
- Mientras el diálogo nativo está abierto se **ignoran los cambios de ciclo de vida**: en
  Android el propio `BiometricPrompt` hace que la app reporte `paused`, y sin esa guarda el
  cerrojo se rebloquea a sí mismo en bucle.
- Si el aparato deja de admitir biometría, **el bloqueo se apaga solo**. El interruptor para
  apagarlo está dentro de la app; sin esto, quien borre sus huellas se queda encerrado fuera.

`ios/Runner/Info.plist` **debe** llevar `NSFaceIDUsageDescription`: sin esa clave iOS no da un
error, **mata el proceso** en cuanto se invoca Face ID.

## TLS: la app empaqueta las raíces del servidor

`ConfianzaTls` **añade** (no sustituye: no es *pinning*) dos raíces a las del sistema, porque el
`minSdk` es 24 y el almacén de un Android 7 se quedó en 2016:

| Raíz | Para qué |
| --- | --- |
| `assets/certs/isrg_root_x1.pem` | Let's Encrypt, que el servidor usó hasta noviembre de 2026 |
| `assets/certs/sectigo_public_server_root_r46.pem` | **ZeroSSL, desde el 2026-11-25.** Raíz de 2021: ningún Android 7 la trae |

**Si `test/unit/confianza_tls_test.dart` falla en «Contra el servidor real», no es ruido: el servidor
cambió de certificado y los teléfonos viejos se han quedado fuera.** Pasó con el cambio a ZeroSSL y
se tomó por un fallo de red durante días. Ver qué raíz cierra la cadena con
`openssl s_client -connect arjipagos.moriah.mx:443 -showcerts`, copiarla del almacén de Mozilla
(`/etc/ssl/certs`), comprobar su huella y añadirla a `ConfianzaTls.rutasCertificados`, al
`pubspec.yaml` y a `assets_declarados_test.dart`.

**Lo empaquetado solo cubre las peticiones de Dart.** El `WebView` del pago usa el almacén del
sistema: en un Android 7, la vuelta del pago a nuestro dominio solo valida si el **servidor** manda
la R46 con firma cruzada de *USERTrust RSA*, que sí está en Android 7. **Hecho por el backend el
2026-12-04** (la cadena trae un tercer certificado, emitido por USERTrust). El certificado caduca el
2027-02-23: al renovarlo, comprobar que siga mandando la firma cruzada.

## La sesión la manda el servidor: `401` general y perfil desde `/me`

Desde el 2026-12-04 el backend **revoca tokens** al cambiar la contraseña de un tutor o darlo de baja.
La app responde así:

- **`SesionRevocada`**: cada servicio que manda `Bearer` llama a `sesionRevocada.revisar(código,
  token)` con la respuesta. Un `401` publica el token. **Un servicio nuevo con `Bearer` tiene que
  hacerlo también**: lo exige `test/unit/sesion_revocada_test.dart`. Excepciones a propósito:
  `OpenpayService` (el cobro ya trata su 401 con su diálogo) y la baja de FCM (corre dentro del
  cierre de sesión y lanzaría otro).
- **`SesionObserver`** (en el `builder`, dentro del cerrojo) solo actúa si el token rechazado es **el
  de la sesión guardada**: una respuesta tardía de otra sesión no echa a nadie. Hace
  `cerrarSesionCompleta`, va al login y abre `SesionTerminadaDialog`. Nunca encima del pago, uno solo
  aunque lleguen varios 401, y nada si ya corre un cierre (`cierreDeSesionEnCurso`).
- **Un `403` no es sesión revocada**: es pedir datos ajenos. En este backend el `401` solo lo da
  `auth:sanctum`.
- **Perfil:** el mismo observador pide `GET /api/v1/me` al arrancar y al volver del segundo plano
  (como mucho cada 30 s, `intervaloRevisionPerfil`), reescribe el usuario guardado
  (`AuthRepositoryImpl.refrescarPerfil`) y lo pinta en el menú (`MenuPrincipalPerfilActualizado`).
  Un fallo no cambia nada. **No reescribe una sesión que se cerró durante la consulta**: el contador
  estático de cierres lo impide, porque una escritura tardía resucitaría al usuario que se fue.

## Cargos en tiempo real: una señal, no los datos

Desde el 2026-12-29 (1.0.38+48), si el colegio cambia un cargo, la app vuelve a pedir su lista. Plan en
`PLAN_TIEMPO_REAL_CARGOS.md`; el del backend, en `ENCARGO_TIEMPO_REAL_CARGOS.md` (raíz de ArjiApp).

- **`SincronizadorDeCargos`** (en el `builder`) decide cuándo: push silencioso `estado_cuenta`/`refrescar`, volver del
  segundo plano (como mucho cada 10 s) y salir del pago. **Nunca con `pago_webview` en la pila.**
- **`RelecturaSilenciosa`** es el mixin de los tres BLoC de cargos: una lectura a la vez, gana la carga visible y **un fallo no
  se enseña**. Una carga nueva en esos BLoC tiene que llamar a `empezarCargaVisible()` y `terminarCargaVisible()`.
- **La selección se depura en memoria y en el almacén.** Con solo la de memoria, la lista enseñaba 1 pago y el carrito 4.
- **El carrito abre el WebView solo cuando `pagoData` es nuevo**, y un aviso nuevo actualiza el diálogo abierto. Sin eso,
  una relectura abriría otro pago u otro diálogo encima.
- **El alta del teléfono manda `version_app`.** El servidor solo manda la señal a versiones ≥ 1.0.38 que la envían: las
  anteriores enseñarían un aviso vacío.
- La señal **no protege el dinero**: eso lo hacen el servidor y `_revisarAntesDeCobrar`.

Tests: `sincronizar_cargos_test.dart`, `sincronizador_de_cargos_test.dart` y `un_solo_webview_test.dart`.

## Modo mantenimiento: la app lo consulta en cuatro momentos

**El servidor no bloquea nada**: `POST /login` no mira el mantenimiento y no lo va a mirar (decisión de
Carlos, 2026-12-03, encargo `ENCARGO_MANTENIMIENTO_APP.md` en la raíz de ArjiApp). Todo el bloqueo es
de la app, con `GET /api/v1/app/version`:

| Momento | Quién | Detalle |
| --- | --- | --- |
| Arranque | `ActualizacionObserver`, primer frame | Forzado |
| Volver del segundo plano | `ActualizacionObserver` | Si pasaron **30 s** (`intervaloRevisionMantenimiento`) |
| Llegar al login | `LoginPage.initState` | Mismo intervalo; tras cerrar sesión siempre consulta, porque `logout()` borra la marca |
| Pulsar «Entrar» | `LoginBloc._onLoginSubmitted` | Espera como mucho **5 s** (`timeoutVersionLogin`) y **no** llama al login si hay mantenimiento **o versión obligatoria** |

- **Un fallo de la consulta nunca bloquea.** Ni en el arranque ni en «Entrar»: un servidor caído no
  deja a nadie fuera, y el login fallará solo si no hay servidor.
- **El aviso de versión *sugerida* sale como mucho cada 15 min** (`intervaloAvisoSugerido`, marca
  `ultimo_aviso_sugerido`). Sin eso, con consultas cada 30 s el «Ahora no» no serviría de nada. La
  obligatoria y el mantenimiento no se filtran.
- **Nunca encima del pago.** Si `pago_webview` está **en la pila** —aunque tenga un diálogo sin nombre
  encima, como el «¿cancelar el pago?»—, el diálogo espera a que salga
  (`RutaActualObserver.pagoEnPila`). No basta con `hayPagoEnCurso`, que solo mira la ruta de arriba.
- **El login no pinta su propio diálogo**: deja el resultado en `LoginState.bloqueo` y `LoginResponse`
  se lo pasa al `ActualizacionBloc` (`ActualizacionBloqueoDetectadoEvent`), que abre el mismo del
  arranque.

Tests: `actualizacion_bloc_test.dart`, `login_bloc_test.dart` (grupo «Mantenimiento antes de entrar»)
y `test/widgets/common/mantenimiento_sobre_pago_test.dart`.

## Emisores fiscales: cada uno es una app aparte, y no se pueden mezclar

**Un cobro de Adquira entra en UNA cuenta bancaria.** Cada `emisorfiscal_id` es un contrato
distinto con el proveedor, con su propia cuenta. De ahí sale toda la regla: **los emisores son
totalmente independientes y ninguno sabe que existe el otro.**

El backend manda `emisorfiscal_id` **dentro de cada pago** de `estado_de_cuenta[]` (no en la
raíz de la respuesta, donde estuvo al principio). `EstadoDeCuenta.emisorFiscalId` lo lee
tolerando texto, número y ausencia; si falta cae en `kEmisorFiscalPredeterminado` (1), que es
como se comportaba la app cuando había un solo contrato.

### Todo lo que va por emisor

| Qué | Dónde |
| --- | --- |
| **Pasarela con la que cobra** (Adquira u OpenPay) | `ConfiguracionAdquira.pasarela` |
| Endpoint y parámetros de Adquira (`idexpress`…) | `ConfiguracionAdquira` — inertes si la pasarela es OpenPay |
| Reglas de selección y referencia | `PoliticaEmisor` |
| Clave del almacén de selección | `seleccion_pagos_ef1`, `_ef2`, … |
| Instancia de `EdoCtaListBloc` y `CarritoBloc` | `lib/src/di/RegistroEmisores.dart` |
| Ruta y título de su pantalla | `ConfiguracionAdquira.ruta` / `.titulo` |

**Añadir un EF3 es una entrada más en `ConfiguracionAdquira` y su ruta en `main.dart`.** No hay
que tocar pantallas, widgets ni BLoCs: el registro instancia uno por cada emisor conocido.

### Lo que NO se puede volver a hacer

1. **Ni una clave de almacén compartida.** Hasta el 2026-08-26 los dos emisores escribían en
   `edo_cta_pagos_seleccionados`. Consecuencia: recargar una lista, limpiar la selección,
   vaciar un carrito **o completar un pago** borraba también la selección del otro emisor. El
   del pago era el peor: liquidabas en uno y perdías el carrito preparado en el otro. Esa clave
   se descarta al arrancar (`descartarSeleccionCompartidaAntigua`); no repartirla es
   deliberado, porque aquí no se sabe de qué emisor es cada pago guardado.

2. **`EdoCtaListBloc` y `CarritoBloc` NO van en `blocProviders`.** Hay una instancia por emisor
   y viven en el registro; cada pantalla toma la suya con `BlocProvider.value`, así que los
   widgets de dentro siguen usando `context.read<...>()` sin enterarse. El cierre de sesión las
   vacía **todas** recorriendo `.todos`, y `LoginResponse` las recarga todas — el contrato de la
   sección anterior sigue en pie, pero por registro y no por `context.read`.
   Al sacarlos de `blocProviders` se perdió el `..add(EdoCtaListInitialEvent())` que los
   arrancaba: por eso la carga inicial la dispara ahora `EdoCtaPage`, y solo si su BLoC está
   vacío.

3. **El ámbito de emisor va junto al de ciclo, siempre.** La respuesta del servidor trae los
   pagos de todos los emisores juntos, así que cualquier recorrido de `alumno.estadoDeCuenta`
   tiene que filtrar por emisor además de por ciclo. Sin eso: el orden ascendente pedía marcar
   antes pagos de la otra pantalla, el arrastre al deseleccionar vaciaba el carrito ajeno, y el
   tope de la referencia contaba pagos que ese cobro no incluye.

4. **El push de pago solo refresca su emisor.** Llega con `campania: "pago"`,
   `accion: "pago_exitoso"` y `emisorfiscal_id` (texto, como todo en FCM). Cada `EdoCtaListBloc`
   lo escucha y **descarta el que no es suyo**. `EdoCtaPagadosBloc` es otra historia: se
   refresca con cualquier pago, porque muestra todos. Probado con un push real el 2026-08-26.

5. **Pagos Realizados no se toca.** No tiene `emisorfiscal_id` ni le hace falta.

6. **`emisorfiscal_id` se manda en las dos peticiones**, desde el 2026-08-28: en el `toMap()` de
   `PagoRequest` que va a Adquira, y en el body de `POST /alumno/estado-de-cuenta-sin-pagar/`.
   Comprobado en dispositivo que el backend **ya filtra en servidor** por ese campo: el mismo
   usuario y el mismo endpoint devuelven pagos con el 1 y una lista vacía con el 2.

   **En el endpoint el parámetro es opcional, y omitirlo significa «todos». No ponerle valor por
   defecto.** `MenuPrincipalBloc` usa ese mismo endpoint para la familia y los alumnos del menú,
   que no son de ningún emisor; con un filtro allí, los alumnos que solo tuvieran pagos del
   emisor 2 desaparecerían del menú sin que nada fallara. Hay test guardián.

   Desde el 2026-09-24 el emisor 2 ya no cobra por Adquira, así que `emisorfiscal_id` **solo viaja
   en la petición del estado de cuenta**; el `toMap()` de `PagoRequest` lo sigue mandando, pero solo
   lo usa el emisor 1. En OpenPay el emisor no se manda: el backend lo deduce de los cargos que
   nombra la `referencia`, y rechaza el cobro si no es de los suyos.

### En el AppBar de `EdoCtaPage` y `CarritoPage` no se usa `context.read`

**Se habla con `_bloc`, la instancia que el `State` ya tiene. Usar `context.read` ahí es un
crash inmediato**, y es consecuencia directa de que estos dos BLoC vivan en el registro y no en
la raíz.

`_buildAppBar()` es un método del `State`, así que el `context` que ve dentro es el del `State`,
y ése está **por encima** del `BlocProvider.value` que monta el propio `build`. La búsqueda no
encuentra nada:

```
ProviderNotFoundException: Could not find the correct Provider<EdoCtaListBloc>
  #3 _EdoCtaPageState._buildAppBar.<anonymous closure> (EdoCtaPage.dart:132)
```

Pasó el 2026-09-08: el botón de recargar tiraba la pantalla en las dos entradas del menú. Lo
desconcertante es que el `BlocBuilder` de al lado sí funciona —un widget se coloca donde se
usa, no donde se construye—, así que el botón de limpiar selección aparecía y desaparecía bien
mientras el otro reventaba. Y no se vio venir porque mientras `EdoCtaListBloc` colgaba de
`blocProviders` la búsqueda encontraba el de la raíz.

Los `BlocBuilder` del AppBar llevan `bloc:` por lo mismo: ahí dentro nada depende del provider.
El resto de la pantalla —`EdoCtaBody`, `TotalSeleccionadoBar`, `PagoItem`, `CarritoBody`…— son
widgets aparte que sí quedan debajo del provider, y siguen usando `context.read` sin problema.

Test guardián: `test/unit/appbar_encuentra_su_bloc_test.dart`, que **monta la pantalla y pulsa
el botón**. Lleva anotadas sus dos trampas: los BLoC hay que crearlos dentro del `testWidgets`
—uno creado en `setUp` nace fuera de la zona `FakeAsync` y ningún `pump` resuelve sus
`Future`— y **no vale `pumpAndSettle`**, porque el punto del alumno anima sin parar.

### Cada emisor cobra por SU pasarela: el 1 por Adquira, el 2 por OpenPay

**Regla general de Carlos (2026-09-28): emisor 1 → Adquira, emisor 2 → OpenPay. Sin excepciones por
usuario.** El backend manda desde ese día un campo `pasarela` en cada cargo (`openpay` | `adquira`,
según si el usuario está en `OPENPAY_USUARIOS_PRUEBA`); **la app no lo usa, a propósito**, y el
emisor 2 nunca vuelve a Adquira. Consecuencia: mientras OpenPay esté limitado a usuarios de prueba,
cualquier otro tutor recibe 422 en «Otros pagos».

**Decisión de Carlos del 2026-10-01: la 1.0.32 se publica sin esperar las llaves.** El backend apaga
`esta_disponible_en_la_app_movil` en los **conceptos** del emisor 2; el filtro es de servidor, así
que esos cargos no llegan a la app y «Otros pagos» sale vacío, con Reintentar. **Al llegar las
llaves, en este orden:** llaves + `OPENPAY_SANDBOX=false` + vaciar `OPENPAY_USUARIOS_PRUEBA`, y
**después** encender los conceptos; al revés, los tutores reciben 422. Todo es del backend: la app
no cambia.

**Desde el 2026-09-24 los dos emisores ni siquiera comparten proveedor.** El contrato 2 nunca llegó
a tener datos propios de Adquira, y en vez de seguir esperándolos se le cambió de pasarela.

Lo decide **`ConfiguracionAdquira.pasarela`** (`PasarelaPago.adquira` | `.openpay`), y de ahí sale
todo lo demás:

| | Emisor 1 «Pagos Pendientes» | Emisor 2 «Otros pagos» |
| --- | --- | --- |
| Pasarela | Adquira | OpenPay («Botón de pago») |
| Cómo se consigue la URL | Es fija: `configuracion.endpoint` | La pide el backend en cada cobro |
| Cómo la abre el WebView | **POST** con formulario y `Authorization` | **GET**, y sin ninguna cabecera |
| Parámetros del cobro | `PagoRequest.toMap()` (`idexpress`, `mediospago`…) | Solo `{referencia}`; el importe lo calcula el servidor |

`CarritoBloc._onPagar` bifurca con un `switch (configuracion.pasarela)` hacia `_cobrarPorAdquira`
—el código de siempre, movido tal cual— o `_cobrarPorOpenpay`. **Añadir una pasarela nueva es un
valor más en el enum y una rama más en ese `switch`**: no hay que tocar pantallas ni widgets.

Las dos terminan igual: el WebView aterriza en un retorno **nuestro** que responde
`{success, message}`, así que `WebViewScripts.detectarRespuestaJson` y `PagoResponseHandler` sirven
a ambas sin un solo cambio.

**Tres cosas que no se pueden deshacer:**

1. **`params` vacío significa «cargar con GET».** Es la señal que distingue las dos pasarelas dentro
   del WebView, y evita meter un campo nuevo en `PagoWebViewArgs`. Lo decide
   `PeticionWebView.desde()`, que está fuera de la pantalla para poder probarlo.
2. **Al GET de OpenPay no se le manda NINGUNA cabecera, y menos el `Bearer`.** Esa URL es de un
   dominio de OpenPay; mandarle el token sería entregarle a un tercero la credencial con la que se
   lee el estado de cuenta y las facturas del tutor. Test:
   `test/unit/pago_webview/peticion_webview_test.dart`.
3. **Una respuesta sin la clave `success` no se cree.** Laravel contesta los errores de framework
   con `{"message": "The POST method is not supported for route…"}`, y ese texto no se le enseña a
   un padre. Solo se muestra el `message` cuando viene con `success`, que es lo que manda siempre el
   controlador de OpenPay.

#### OpenPay no vuelve solo: al cerrar, se pregunta en qué quedó

**Tras pagar, OpenPay enseña su comprobante y espera a que el tutor pulse «Finalizar».** Si cierra
con la ✕ —o con el botón atrás—, el retorno no llega nunca. Desde el 2026-09-28 la app guarda el
`order_id` de `crear-cargo` (viaja en `PagoWebViewArgs.orderId`) y, al cerrar sin retorno, consulta
`GET /api/v1/openpay/estado?order_id=…` con `OpenpayService.verificarCobro`. Si llega `pendiente`,
reintenta dos veces con **3 s** entre medias (el backend sugería 3 y 6; se quedó en 3 y 3). **En el
Oppo tarda unos 10 s** cuando se cierra sin pagar, porque cada consulta tarda ~1 s.

**Una consulta fallida también se reintenta** (red caída, un 502, un JSON sin `estado`:
`EstadoCobroOpenpay.consultaFallida`), desde el 2026-09-29; el `sin_verificar` del backend no, porque
es una respuesta de verdad. Y cada consulta tiene **su propio timeout de 20 s**
(`AppDurations.timeoutEstadoOpenpay`, decisión de Carlos), no los 30 s generales: el tutor la espera
delante de una capa. Peor caso, ~66 s. `crear-cargo` sigue con los 30 s.

El documento del backend que lo pide es «App del cobro OpenPay»
(`https://claude.ai/artifact/7Bmt684DepeyPtut5MafK1`), pareja del de backend
(`https://claude.ai/artifact/8mhy57Y7QXXeu1YQpqeC3f`).

| estado | Diálogo | Después |
| --- | --- | --- |
| `pagado` | El de éxito de siempre | Vacía el carrito y vuelve a la lista del emisor |
| `rechazado` | «Pago rechazado» con el `message` | Al carrito, con la selección |
| `pendiente` | «No se completó el pago» | Al carrito, con la selección |
| `sin_verificar` / `sin_aplicar`, red caída, lo que no se entienda | «No pudimos confirmar tu pago» («NO vuelvas a pagar») | **Vacía el carrito** y vuelve a la lista recargada |

Decisiones de Carlos del 2026-09-28, que no se deshacen:

- **En OpenPay la ✕ no pregunta «¿cancelar el pago?».** El tutor puede estar en el comprobante de un
  pago ya hecho. En Adquira sí se sigue preguntando.
- **Sin «Reintentar» en `rechazado`.** Se vuelve al carrito y «Pagar» crea un cobro nuevo, con otro
  `order_id`.
- **«Sin confirmar» vacía el carrito.** Puede que el dinero sí saliera: con un «Pagar» delante con
  los mismos cargos, el tutor pagaría dos veces. La lista recargada le dice la verdad.
- **Un retorno de OpenPay con `success: false` tampoco se cree:** puede ser «pagaste pero no
  identificamos los cargos». Manda la consulta de estado.
- **Un retorno con `success: true` sí se cree, sin consultar.** El documento del backend pide
  consultar «siempre»; no se hace porque ese JSON lo responde nuestro servidor **después** de aplicar
  el pago, y consultar solo añadiría ~1 s de espera.
- **El texto de `pendiente` no invita a pagar otra vez:** «Si ya pagaste, se verá reflejado en unos
  minutos. Si no, tus pagos siguen en el carrito». Un `pendiente` puede ser un cobro que OpenPay aún
  termina.
- **Si `crear-cargo` falla, el motivo decide qué pasa al cerrar el diálogo** (`ErrorCobroOpenpay`,
  `actuarTrasFalloCobro`): **401 → cierre de sesión completo y al login**; **422 → vacía el
  carrito, recarga la lista del emisor y vuelve a ella** (los cargos ya no se pueden cobrar así, y
  reintentar daría el mismo error); cualquier otro → se queda en el carrito. El 401 de Laravel llega
  **sin `success`** («Unauthenticated.») y por eso se mira antes que esa clave.
- **Al consultar se suelta el foco del formulario** (`WebViewScripts.soltarFoco` y `TextInput.hide`).
  Sin eso, el teclado se quedaba abierto encima de la capa y del diálogo si el tutor cerraba mientras
  tecleaba la tarjeta. Visto en el Oppo.

La tabla vive en `AvisoCierreCobro` (Dart puro), y lo que pasa al terminar el pago —el carrito, los
diálogos, a dónde se vuelve— en `DesenlacePago`, fuera de la página. Tests:
`test/unit/pago_webview/cierre_openpay_test.dart`, que monta la pantalla con un WebView falso
(`test/helpers/fake_webview_platform.dart`), y `aviso_cierre_cobro_test.dart`.

**Al probar en el Oppo, cuidado con Google Pay.** Al teclear en el campo del número de tarjeta, el
autocompletado de Google ofrece la **tarjeta real** de Carlos y se queda con lo que se teclea. Pasó
el 2026-09-28: se canceló a tiempo y no llegó al formulario. **No automatizar por adb el número de
tarjeta**; esa parte la teclea Carlos.

**En OpenPay, cada página recibe un `viewport` móvil si no trae uno** (`WebViewScripts.viewportMovil`,
desde el 2026-10-08). El simulador de 3D Secure no lo declara: Android lo pinta igual a 360 px, pero
el WKWebView de iOS lo pinta a ~980 px y lo encoge, y **en el iPhone la letra salía diminuta** aunque
`estilosResponsivos` la pusiera a 20 px. Si la página ya trae su `viewport` —la del banco— se respeta.
**Solo OpenPay**: lo decide `PeticionWebView.ajustaViewport` (true en el GET, false en el POST de
Adquira), y Adquira no cambia. No le pongas `user-scalable=no` ni `maximum-scale`: el pellizco para
ampliar tiene que seguir funcionando. Tests en `peticion_webview_test.dart`.

**Por qué la app no llama a OpenPay directamente.** Crear el cobro
(`POST /v1/{merchant}/checkouts`) va firmado con la **llave privada** `sk_…` —la documentación del
botón de pago lo dice literal: «HEADER PRIVATE_API_KEY»—, y una `sk_` dentro del APK se saca con
`unzip` y `strings`: sirve para crear cargos y **hacer devoluciones** en el comercio. Las llaves
viven en el `.env` del backend y **en este repo no va ninguna**.

#### ⚠️ `ef2` conserva `esProvisional: true`, y no es un olvido

Sus campos de Adquira (`endpoint`, `idExpress`…) **siguen siendo copia de los del emisor 1**, pero
con `PasarelaPago.openpay` **no los lee nadie**: `_cobrarPorAdquira` ni se ejecuta. Se conservan, y
con ellos la marca, como red de seguridad del día que alguien devuelva este emisor a Adquira: si lo
hace **sin cambiar el `idexpress`, el dinero vuelve a entrar en la cuenta del emisor 1** y Adquira
no se queja, porque para él la operación es válida.

**Quitar `esProvisional` solo cuando existan de verdad los datos del contrato 2 en Adquira**, no por
el hecho de haber pasado a OpenPay. El aviso de `AppLogger` ahora sale **solo en la rama de
Adquira**, que es donde significa algo.

El plan completo está en `Plan OpenPay Frontend.md`; lo que falta del servidor, en su §7.

### «Solo caja» y la revisión antes de Adquira (2026-12-22)

- **`incluir_bloqueados: 1` y `pagable` van juntos.** `EdoCtaService` pide los cargos «Solo caja», que
  llegan con `pagable: false`. Quien deje de respetar `pagable` tiene que quitar el parámetro, o se
  podrían pagar. La serie bloqueada la calcula el servidor: la app no deduce nada.
- **Adquira no se abre sin volver a pedir la lista** (`CarritoBloc._revisarAntesDeCobrar`): cobra sin
  pasar por nuestro servidor, así que es el único freno contra una lista vieja. Ante cualquier duda
  —también si la consulta falla—, no se abre. OpenPay no la lleva: `crear-cargo` ya valida.
- **`CarritoPage.dispose` abandona el cobro a medias.** El BLoC sobrevive a la pantalla; sin eso, una
  respuesta tardía dejaba `pagoData` puesto y el pago se abría solo al volver al carrito.
- Tests: `carrito_revision_previa_test.dart`, `solo_caja_test.dart`, `avisos_del_carrito_test.dart`.

### Adquira: el código 5 no es un rechazo

**Adquira rechaza con `codigo: 5` («Ya se encuentra un pago con esa referencia») una referencia que
ya cobró.** Casi siempre es un pago hecho cuyo aviso de vuelta se perdió (se cerró la app, se cayó la
red). Desde el 2026-10-08 el backend manda `codigo` en el JSON del rechazo, y la app, con un 5,
enseña «Tu pago pudo haberse cobrado… No vuelvas a pagar», **sin «Reintentar»**, vacía el carrito y
vuelve a la lista recargada (`PagoResult.referenciaYaCobrada`, `AvisoCierreCobro.referenciaYaCobrada`).

- **Adquira no tiene consulta de estado.** No hay `/adquira/estado` posible; no volver a pedirlo. Y
  la app **no** le avisa al servidor de que algo está pagado: `/pago-realizado` es pública y no
  verifica el `hash`.
- **La referencia lleva la plataforma** (`I` iOS, `A` Android, `W` web). El 5 solo frena un
  reintento desde el mismo tipo de aparato: con los mismos cargos desde otra plataforma, Adquira
  abre un cobro nuevo. Un 5 hay que resolverlo en el colegio, aplicando el pago a mano.
- **Para reproducir un 5 desde el Oppo** se fuerza temporalmente `PoliticaEmisor.separador` a
  `separadorIOS` y se revierte con `git checkout` al terminar. Así se probó con un 5 real.

## «No hay…» no es «Error al cargar»

**Un `404` con `success: false` significa «este usuario no tiene nada», y debe pintar el estado
vacío de la pantalla, nunca el de error.** Lo devuelve el backend cuando no hay familia asignada
—ni alumnos, ni estados de cuenta, ni facturas—:

```json
{"success": false, "message": "El usuario no tiene una familia asignada."}
```

Hasta el 2026-08-28 los services metían eso en su rama de error y la pantalla sacaba **«Error al
cargar»** en rojo con un `AlertDialog` encima. Los estados vacíos ya existían; no se llegaba a
ellos porque el cuerpo de cada pantalla comprueba el error **antes** que la lista vacía.

Lo resuelve `esRespuestaSinDatos()` (`lib/src/data/api/RespuestaSinDatos.dart`), que usan
`EdoCtaService`, `EdoCtaPagadosService` y `FacturaService` para devolver un
`Success` vacío —hay un constructor `.vacio()` en cada modelo de respuesta—.

**Se exigen las dos condiciones, `404` Y `success: false`.** El `404` de Laravel cuando la ruta
no existe llega **sin** esa clave y tiene que seguir siendo un error de verdad. Tragarse
cualquier `404` convertiría un fallo de despliegue —una ruta renombrada, un prefijo mal puesto—
en una pantalla vacía y silenciosa, que es peor que el problema original. Hay tests por los dos
lados en `test/unit/respuesta_sin_datos_test.dart`.

**El usuario siempre debe poder recargar.** Las cuatro pantallas llevan **refresh en el App Bar**
—sin condicionarlo a ningún estado, tampoco a `isLoading`— y botón **Reintentar** tanto en el
estado de error como en el vacío. Que ahora no haya nada no significa que no vaya a haberlo en
cuanto el colegio dé de alta un pago.

## El concepto del pago se lee entero

**No abreviar y no recortar.** El concepto es lo que le dice al usuario qué está pagando.

`EstadoDeCuenta.descripcionCompleta` devuelve el texto tal como llega, solo con los espacios
colapsados —el backend manda `'REINSCRIPCION SECUNDARIA  26 / 27  '`— y en mayúsculas, porque no
es constante con ellas. **No volver a meter un mapa de sustituciones**: hasta el 2026-08-28
'COLEGIATURA' salía como 'COL' y 'SECUNDARIA' como 'SEC', y el usuario leía un código. Hay un
test guardián que falla si reaparece cualquiera de aquellas abreviaciones.

Lo pinta **`ConceptoPago`** (`lib/src/presentation/widgets/ConceptoPago.dart`), y las tres
pantallas que muestran conceptos usan ese mismo widget: Estados de Cuenta, Carrito y Pagos
Realizados. **Tamaño fijo `bodyLarge`, sin `maxLines` y sin `overflow`**: si no cabe, envuelve.

**No devolverlo a la rampa que encogía.** Antes se llamaba `ConceptoEscalonado` y medía con
`TextPainter` para bajar de escalón (16 → 14 → 12) hasta caber en una línea. Con los conceptos
enteros casi todos bajaban, la lista quedaba con un renglón a 16 y el siguiente a 14, y además
descuadraba con el importe, que conservaba su tamaño. **Decisión de Carlos el 2026-08-28:**
entre altura pareja con letras dispares y tipografía uniforme con alturas dispares, se elige la
segunda — el tamaño de la letra es lo que el ojo compara entre renglones, la altura no.

El importe va del **mismo tamaño que el concepto y en negrita**: destaca por peso y color, no por
ser más grande. Hay tests que fijan las dos cosas.

## Volver al login: NUNCA montar un segundo `MyApp`

**`MyApp` solo se instancia en el `runApp` de `lib/main.dart`.** Para volver al login —cierre
de sesión, o al terminar de cambiar la contraseña— se navega a la ruta con nombre:

```dart
Navigator.restorablePushNamedAndRemoveUntil(context, 'login', (route) => false);
```

**Por qué.** Hasta el 2026-08-24 el cierre de sesión hacía esto:

```dart
navigator.pushAndRemoveUntil(
  MaterialPageRoute(builder: (_) => const MyApp()),  // ← MAL
  (route) => false,
);
```

Eso monta un **segundo `MaterialApp` dentro del que ya corre**. Los dos declaran el mismo
`navigatorKey` (`appNavigatorKey`, un `GlobalKey<NavigatorState>`), así que Flutter
**reparenta** el `Navigator` existente hacia dentro del nuevo `MaterialApp`… que vive dentro
de una ruta de **ese mismo `Navigator`**. El árbol queda cíclico y `redepthChildren` desborda
la pila:

```
I flutter : Stack Overflow
I flutter : #3  SlottedContainerRenderObjectMixin.redepthChildren
I flutter : #4  RenderObject.redepthChild        ← se repite hasta agotar la pila
```

Es un fallo de Dart: reventaba **igual en Android y en iOS**. Los `restorationScopeId`
duplicados iban por el mismo camino.

**Usar la variante `restorable*`**, como ya hace `SplashPage`. Sin ella, la pila que Android
guarda al reciclar el proceso conserva `menu_principal` y devuelve al usuario a una pantalla
para la que ya no hay sesión.

**Los BLoCs sobreviven al cierre de sesión.** Los de `blocProviders` viven en la raíz de la
app, así que al no recrearse `MyApp` conservan los datos del usuario anterior. Se ataca por los
dos lados, y hacen falta los dos:

1. **Al cerrar sesión se vacían.** `cerrarSesionCompleta(context)` manda un evento
   `…LimpiarSesion` a `MenuPrincipalBloc`, `EdoCtaListBloc`, `EdoCtaPagadosBloc` y
   `FacturaBloc`, y cada uno emite su **estado inicial entero**. No vale un `copyWith`: el de
   estos estados nunca vacía un campo (`familia ?? this.familia`), así que arrastraría lo del
   usuario que se va. **Desde el 2026-12-04 también `CarritoBloc` (todos los emisores),
   `NotificacionBloc`, `BannerBloc` y `LoginBloc`**, aunque los tres primeros se recarguen al abrir
   su pantalla: mientras tanto seguían en memoria (el contador de avisos del anterior salía en el
   menú del siguiente).

   **El de `LoginBloc` es de seguridad.** Los validadores del formulario leen `state.email.error`,
   no el texto del campo, y `LoginSubmitted` manda `state.email.value`/`state.password.value`. Sin
   limpiarlo, tras cerrar sesión los campos salían vacíos pero el estado guardaba usuario y
   contraseña: **pulsar «Iniciar Sesión» sin escribir nada volvía a entrar en la cuenta anterior**.

   **Y cada limpiado invalida las cargas en vuelo** (`GeneracionDeSesion`, un contador por BLoC).
   Los manejadores corren a la vez: una carga que esperaba al servidor volvía *después* del
   limpiado y repintaba la familia del que se fue. Toda carga nueva de un BLoC de datos anota
   `generacionDeSesion` al empezar y comprueba `esDeOtraSesion` tras cada `await`. Si el alta de FCM
   termina tras el cierre, `MenuPrincipalBloc` manda la baja con el mismo token (el servidor borra
   por usuario **y** token, así que no toca a otro).

   Fuera de la memoria, `LimpiezaLocalDeSesion` borra los `.pdf`/`.zip` descargados (primer nivel
   de la carpeta temporal), la caché de imágenes entera —fotos de alumnos incluidas— y los avisos de la bandeja. **No se
   borran, a propósito,** el `device_id` ni la preferencia biométrica. Tampoco se dejó de hacer el
   `sharedPref.clear()` completo: la consulta de mantenimiento tras cerrar sesión depende de que
   borre su marca. Tests: `limpiar_sesion_descarta_cargas_test.dart` y
   `limpieza_local_de_sesion_test.dart`.

   **`NotificacionBloc` nace vacío y el contador lo pide la campana** (`NotificacionBadgeButton`,
   en su `initState`), una vez por cada entrada al menú. Con la carga en el `create`, el contador
   solo se pedía una vez por arranque: tras cerrar sesión y entrar con otra cuenta la campana se
   quedaba sin punto. Test: `test/widgets/notificaciones/campana_pide_contador_test.dart`.
2. **Al entrar se recargan, y en orden.** `LoginResponse` **espera** (`await`) a que la sesión
   esté escrita antes de mandar los eventos de recarga, porque cada servicio lee el token y el
   `user_id` del almacenamiento. El guardado va directo por el `locator`, no por el BLoC: un
   evento de BLoC no se puede esperar.

**Si se añade un BLoC de datos a `blocProviders`, hay que vaciarlo en `cerrarSesionCompleta` y
recargarlo en `LoginResponse`.**

**Y su `create` NO dispara ninguna carga.** `MenuPrincipalBloc`, `EdoCtaPagadosBloc` y `FacturaBloc`
nacen vacíos. `blocProviders` es **perezoso**: en el primer login tras abrir la app esos BLoC nacen
dentro de `LoginResponse._entrar`, en el `context.read`. Hasta el 2026-09-18 su `create` hacía
`..add(InitialEvent)`, así que se pedía todo dos veces —la carga del `create` y la recarga de
`_entrar`— y la primera competía además con el guardado de la sesión. Medido en el Oppo: 4/2/2
peticiones (estados de cuenta / pagados / facturas) donde tocan 3/1/1.

Quién carga, entonces:

- **Tras el login**, `LoginResponse`, y es la única carga.
- **Al llegar sin pasar por el login** —arrancar con sesión guardada, o Android restaurando la app—,
  la pantalla, con un `_cargarSiHaceFalta()` que solo pide si el BLoC está vacío y no cargando:
  `MenuPrincipalPage` (menú y Pagos Realizados) y `FacturasPage`. Es el patrón de `EdoCtaPage`.

No choca con `LoginResponse` porque los handlers emiten `isLoading: true` en cuanto arrancan, un
frame antes de que la pantalla mire. Test guardián: `test/unit/carga_unica_por_login_test.dart`.
El de `sesion_no_arrastra_usuario_anterior_test.dart` ya no reconoce los BLoC de datos por el
`..add(` del `create`: exige clasificar **todos** los de `blocProviders`.

**No volver al `Future.delayed(500 ms)`.** Hasta el 2026-08-25 la recarga se lanzaba con un
temporizador a ojo, sin ninguna garantía de que la sesión nueva estuviera guardada. Cuando
`flutter_secure_storage` —que cifra contra el keystore— tardaba más que el temporizador, la
recarga leía una sesión que aún no existía, no emitía nada, y **la familia del usuario anterior
se quedaba en pantalla para siempre**, sin error ni aviso. Reproducido en el Oppo entrando con
`CATutorM974` y luego con `CATutorM820`.

Hay dos tests guardianes: `test/unit/no_reinstancia_myapp_test.dart` falla si alguien vuelve a
instanciar `MyApp` fuera de `lib/main.dart`, y
`test/unit/sesion_no_arrastra_usuario_anterior_test.dart` falla si vuelve el temporizador, si
se deja de esperar el guardado, o si aparece un BLoC de datos nuevo sin vaciar.

## Decoración estacional — el icono del lanzador NO se toca

**La app se decora por dentro según el mes. El icono del lanzador se queda fijo, y es una
decisión tomada, no un pendiente.**

Cambiar el icono instalado exige en Android `<activity-alias>` y habilitar/deshabilitar
componentes; al deshabilitar uno, **muchos lanzadores borran el acceso directo del escritorio**
—ColorOS entre los peores— y un padre se queda sin forma de entrar a pagar, sin aviso. En iOS,
`setAlternateIconName` dispara una alerta del sistema que **no se puede silenciar**. No volver a
plantearlo sin leer esto.

### Cómo funciona

Es una **`ThemeExtension`**, la única del proyecto: `DecoracionEstacional`, adjuntada dentro de
`AppTheme._buildTheme` para que la reciban los seis temas con la paleta de su brillo.

**Ningún widget pregunta qué mes es.** Se lee con
`Theme.of(context).extension<DecoracionEstacional>()`. Si hace falta decorar una pantalla nueva,
se monta `AdornoEstacional` o `FranjaEstacional` y ya: fuera de temporada no ocupan nada.

| Archivo | Qué hay |
| --- | --- |
| `core/theme/estacional/temporada.dart` | El calendario. **No importa Flutter**: es la regla pura, y por eso se puede probar sin montar widgets |
| `core/theme/estacional/decoracion_estacional.dart` | La `ThemeExtension` y las paletas, clara y oscura |
| `presentation/widgets/estacional/` | `ListonEstacional`, `FranjaEstacional`, `AdornoEstacional` y el painter |

`temporadaDe(fecha)` **recibe la fecha, no la lee**. El único `DateTime.now()` está en
`DecoracionEstacional.deHoy()`. Si eso se rompe, los tests empiezan a pasar o fallar según el mes
en que se ejecuten.

La temporada se resuelve **al arrancar la app**, no en vivo: quien la deje abierta durante la
medianoche del 30 de septiembre verá el cambio al reabrirla. Es aceptable y no merece un
temporizador.

### Las dos palancas de marcha atrás

1. **`kDecoracionEstacionalActivada = false`** en `temporada.dart`. La app vuelve **exactamente**
   a como estaba: el listón del menú devuelve el `Divider` que ocupaba ese hueco, «Avisos» pierde
   la cinta y el splash su motivo. Comprobado en dispositivo. Hay un test que verifica que
   apagarlo deja los doce meses sin decorar.
2. `git reset --hard antes-decoracion-estacional` tira el trabajo entero.

**`kTemporadaForzada` tiene que quedar en `null`.** Sirve para mirar diciembre en septiembre
durante el desarrollo y solo funciona en depuración, pero dejarlo puesto haría que quien arranque
la app viera un mes que no es. Hay test guardián.

### Lo que no se debe deshacer

- **El banderín del papel picado lleva contorno.** Sin él, **el blanco del mes patrio desaparece**
  sobre el fondo crema: se ven el verde y el rojo con un hueco en medio.
- **El festón va en zigzag, no en arcos.** Con arcos, a 15 px, cada banderín parecía un par de
  flechas enfrentadas.
- **Nada se dibuja sobre las tarjetas de avisos.** Son contenido del colegio; un motivo encima se
  leería como parte del aviso. El acento va junto al rótulo de la sección.
- **Ningún color de la decoración toca `primary`, `error` ni `success`.** Son colores propios, así
  que ningún estado de la app puede volverse ilegible por culpa del mes.
- **Todo se dibuja con `CustomPainter`; no hay ni un asset.** Añadir PNG obligaría a darlos de
  alta en `pubspec.yaml` y en `assets_declarados_test.dart`, y a multiplicarlos por tema y
  densidad.

## Arquitectura

Clean Architecture con BLoC pattern:

```
lib/src/
├── core/           # Utilidades, constantes, extensiones
├── data/           # Repositorios, datasources, modelos
├── di/             # Inyección de dependencias (get_it + injectable)
├── domain/         # Entidades, casos de uso, interfaces
└── presentation/   # Páginas, widgets, BLoCs
```

## Dependencias principales

- **State management:** flutter_bloc
- **DI:** get_it + injectable
- **HTTP:** http
- **Storage local:** shared_preferences
- **Caché imágenes:** cached_network_image

### Dependencias bloqueadas — NO reintentar

**`flutter_secure_storage` se queda en la serie 10.x (`^10.1.0`).**

Comprobado el 2026-08-23: subir a **11.0.0 no compila** con el toolchain actual. El plugin
declara `compileSdk = 37` en su `android/build.gradle` y eso choca por partida doble:

1. Google ya **no publica la plataforma `android-37` a secas**. El repositorio solo ofrece
   `android-37.0`, `android-37.1` y las beta de `37.2`. AGP traduce el 37 entero al hash
   `android-37` y el build muere con *"Failed to find target with hash string 'android-37'"*.
2. Forzar `compileSdkMinor = 0` desde `android/build.gradle.kts` resuelve el hash pero destapa
   el bloqueo de fondo: **AGP 9.0.1 no soporta API 37**. El propio Gradle lo dice —
   *"Update this project's version of the Android Gradle plugin to one that supports 37"*.

Salir de ahí exigiría subir AGP a una versión que soporte API 37, otro salto mayor de toolchain
sobre el que ya está fijado (AGP 9.0.1 / Gradle 9.3.1 / KGP 2.3.20). No compensa: la 11.0.0 solo
quita APIs deprecadas que este proyecto **ya no usa** (`SecureStorage` está migrado a v10, sin
`encryptedSharedPreferences` ni `sharedPreferencesName`) y añade opciones biométricas que no se
usan aquí. Cero beneficio, riesgo de toolchain alto.

Reintentar solo cuando AGP estable soporte API 37 **y** el plugin declare la versión menor.

**2026-10-07: el bloqueo de toolchain ya no aplica.** La **11.2.0** declara
`compileSdk = flutter.compileSdkVersion`, no 37. Pero **sigue sin subirse**, y ahora por otro motivo:
la serie 11 reescribe el almacén en Android (claves con prefijo, *namespaces*, `checkUpgradeStatus`
que distingue «recuperación pendiente» de «pérdida de datos») y ahí viven la sesión, el `device_id`
y la preferencia del bloqueo biométrico. Una migración fallida cierra la sesión o duplica el aparato
en el backend, en silencio. Subirla es una tarea aparte, decidida por Carlos y probada actualizando
**encima** de una instalación con sesión en el Oppo y en el iPhone, nunca dentro de un release.

**`injectable_generator` ya está en 3.1.3** (el `pubspec.yaml` pide `^3.0.2`). Estuvo bloqueado en
3.0.2 porque el SDK fijaba `test_api` en 0.7.11; con Flutter 3.47.8 el lock pasó solo a 3.1.x, y el
2026-11-18, con Flutter 3.50.0, `build_runner` regenera el código de DI sin cambiar nada. Si vuelve a
chocar, no forzar con `dependency_overrides`.

**`flutter_local_notifications` se queda en 22.x.** Revisado el 2026-11-18: la **23.0.0** sube su
`compileSdk` a **37** y exige **AGP 9.1.1**. Ese mismo día el proyecto subió a AGP 9.3.1 (ver
abajo), así que el muro de toolchain puede haber caído, **pero no se ha comprobado**: compilar con
API 37 y probar los avisos en primer plano en Android es una tarea aparte, nunca dentro de un release.

**Toolchain de Android desde el 2026-11-18: AGP 9.3.1 / Gradle 9.5.0 / KGP 2.4.20.** Lo exige
Flutter 3.50.0 (AGP ≥ 9.1.1; con la 9.0.1 el build no arranca) y es la combinación de sus
plantillas. Verificado ese día: APK y AAB release compilan, `verificar_edge_to_edge_dex.sh` pasa en
los dos y los 1197 tests siguen en verde. Donde arriba se habla de «AGP 9.0.1» es el estado de
entonces.

**Flutter 3.50 depreca `package:flutter/material.dart`.** Desde el 2026-11-18 `flutter analyze` da
**avisos `info`** (147 el 2026-12-24), todos el mismo: *«'package:flutter/material.dart' is deprecated… Use
package:material_ui/material_ui.dart instead»* (111 en `lib/`, 36 en `test/`). **No rompe nada**:
compila, los 1197 tests pasan y `release.sh` analiza con `--no-fatal-infos`. Migrar supone añadir
`material_ui` como dependencia y cambiar ese import en todos los archivos: es una tarea aparte, que
decide Carlos y se prueba en Android y en el iPhone, nunca dentro de un release. Cuando se haga, es
también el momento de revisar `cached_network_image` 4 y `google_fonts` 9 (abajo), que se quedaron
atrás justamente por depender de `material_ui`.

**`equatable` se queda en 2.x y `cached_network_image` en 3.x.** Revisado el 2026-09-17, al
actualizar a Flutter 3.47.4. Ninguno de los dos saltos aporta nada a la app, y los dos cambian
cosas que los tests no ven:

- **`equatable` 3.0.0** quita `EquatableMixin` y el `toString` propio, y su changelog anuncia que
  la igualdad deja de comparar `runtimeType`. En un proyecto BLoC eso es peligroso **sin avisar**:
  dos estados o eventos distintos con las mismas `props` —hay 12 con `props => []`— pasarían a ser
  iguales, y `emit` descarta el estado que considera repetido.
- **`cached_network_image` 4.0.0** cambia `flutter/material.dart` por el paquete desacoplado
  `material_ui`. Mezclarlo con la app, que usa el Material del SDK, solo se valida en dispositivo.
- **`google_fonts` 9.0.0** (revisado el 2026-09-28, con Flutter 3.47.5) depende de `material_ui`
  por lo mismo que `cached_network_image` 4, y además no trae nada que la app use. Se queda en 8.x.

- **`flutter_widget_from_html_core` 0.18.0** (revisado el 2026-12-22) añade `material_ui`, el mismo
  desacople, y cambia la API de `WidgetFactory`, que aquí extiende `ContenidoHtml`. Se queda en 0.17.x.

- **`cupertino_icons` 2.0.0** (revisado el 2026-10-01) migra a `cupertino_ui` en lugar de
  `flutter/cupertino.dart`: el mismo desacople. La app no usa `CupertinoIcons` en `lib/`, así que no
  aporta nada. Se queda en 1.x.

Reconsiderar cuando haya un motivo de verdad, y probándolo en el Oppo y en el iPhone.

**`open_filex` subió a 5.0.0 el 2026-10-26.** Comparada contra la 4.7.0: el Dart, el Java de Android
y el `OpenFilePlugin.m` de iOS son **idénticos** (solo cambian los fines de línea). Lo único nuevo es el
empaquetado de iOS: trae `Package.swift`, así que en la Mac el plugin pasa de CocoaPods a **Swift
Package Manager**, como Firebase. Su mínimo de iOS sube a 13.0, por debajo del 15.0 del proyecto.
**Pendiente en la Mac:** tras `pod install`, compilar y abrir un ticket PDF en el iPhone.

**Aviso de Gradle «Built-in Kotlin» — no es del proyecto.** Desde Flutter 3.47.5 cada build de
Android avisa de que `firebase_core`, `in_app_review` y `pdfx` aplican el Kotlin Gradle Plugin y
que «futuras versiones de Flutter» dejarán de compilarlos. Hoy **solo es un aviso**: compila,
instala y los tres funcionan (comprobado en el Oppo el 2026-09-28, ticket con `pdfx` incluido). Lo
tienen que migrar sus autores; **en cada actualización de Flutter o de esos tres plugins, mirar si
ya salió la versión migrada**, antes de que Flutter lo convierta en error. **2026-10-26, Flutter
3.47.8:** el aviso sigue con los tres; `firebase_core` 5.x no menciona Built-in Kotlin y es un salto
mayor (Firebase BoM 35 / iOS SDK 13), así que no cuenta como «la versión migrada».
**2026-12-18, Flutter 3.50.3:** el aviso ya solo nombra a `firebase_core` e `in_app_review`; `pdfx`
2.11.1 ya no sale. **2026-12-23, 3.50.4:** igual.

## Reglas del código

- Busca la mejor manera de hacer tu trabajo sin consumir tantos tokens.
- Usa agentes y subagentes.
- Antes de implementar, asegúrate de planificar en modo plan y luego escribe.
- Todo en español (comentarios, commits, documentación)
- Widgets < 200 líneas
- No utilizar más de 3 niveles de anidación de widgets
- Los widgets deben ser finamente responsivos para Android e iOS
- Tests obligatorios para features nuevas
- Material Design 3
- Revisa que tengas todos los permisos necesarios tanto para iOS como para Android tanto de manera implícita como explícita
- Archivos bien comentados
- Guardar todo el progreso en ARJIPAGOS_PROGRESS.md — solo trabajo realizado dentro del proyecto arjipagos; nunca registrar cambios de otros proyectos (ArjiApp, backend, etc.)
- Guarda todo lo que ya esta aprobado y funcionando bien
- No borrar nada sin preguntar
- Asegúrate de que todos los widgets y pantallas estén bien optimizados para Android e iOS y en ambos temas, oscuros y claros
- Debes asegurarte de no romper nada y que se apegue estrictamente a las arquitecturas limpias y la inyección de dependencias
- Si tienes dudas, pregunta, antes de proceder
- Si tienes que crear un nuevo archivo, asegúrate de que esté bien comentado y que esté bien estructurado
- No Toast, no SnackBar — utiliza `AlertDialog` (con `showDialog`) para mostrar mensajes de éxito o error al usuario. Usar `dialogContext` del builder para `Navigator.pop` del dialog, y `context` externo solo para navegar fuera de la pantalla.
- Quita del git, todo aquello que no debe ir o que es peligroso que este en git. Me refiero al  
  remoto. Incluye la carpeta "otros".
- **En `otros/` va todo aquello que no debe subir al repo pero sí hay que conservar.** Es el
  almacén local: insumos en bruto, respaldos, material que ya no usa nadie, notas. Antes de
  borrar algo por no ensuciar el repositorio, moverlo ahí. Ver la sección "`otros/` — el
  almacén local".
- Revisa que no haya desperdicio de memoria o de espacio en disco. Sino que tengas un uso eficiente de los recursos. Y que no quede ningun tipo de basura. Por ejemplo, si vas a usar una variable, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar una función, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar una clase, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar un widget, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un evento, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un estado, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un repositorio, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un caso de uso, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un modelo, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar una entidad, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar una interfaz, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar un servicio, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar una utilidad, asegúrate de que la uses y no la dejes ahí sin usar. Si vas a usar un archivo de configuración, asegúrate de que lo uses y no lo dejes ahí sin usar. Si vas a usar un archivo de prueba, asegúrate de que lo uses y no lo dejes ahí sin usar.
- Todos los strings hardcodeados en el código que deberían estar en AppStrings
- Nunca mostrar una excepción cruda al usuario. En los `catch` de los Services usar
  `Error(mensajeErrorRed(e))` (de `lib/src/core/utils/network_error_mapper.dart`), **nunca**
  `Error(e.toString())`. El detalle técnico va a `AppLogger`, no al `AlertDialog`. Hay un test
  guardián (`test/unit/services/services_no_filtran_excepciones_test.dart`) que falla si
  reaparece la fuga. Motivo: el 2026-08-13 un `HandshakeException` por cadena TLS incompleta
  llegó literal a la pantalla de login.
- La selección de pagos (Estados de Cuenta y Carrito) se evalúa **siempre con el ámbito
  completo que define `ambitoDeSeleccion` (`lib/src/domain/utils/AmbitoDeSeleccion.dart`):
  ciclo, emisor fiscal, concepto (`pagoId`) y tipo de deuda (`deudaAnterior`)**. El orden
  ascendente al seleccionar, el arrastre al deseleccionar y el poder quitar del carrito se
  aplican dentro de cada ámbito por separado, y nada de fuera lo condiciona. Para acotar una
  lista está `idsDelMismoAmbitoQue`; no rehacer el filtro a mano en cada pantalla, que es como
  se acaba recortando la clave. **Cada vez que se ha recortado ha salido un fallo:** al mezclar
  ciclos, luego al mezclar emisores, y el 2026-09-08 al mezclar conceptos —IVANA no podía pagar
  su extensión de horario sin liquidar toda la colegiatura, porque los ids de ésta eran más
  bajos—. La estructura persistida sigue siendo `{cicloId: {alumnoId: [pagoId]}}` vía
  `SeleccionPagosStorage`: ciclo y alumno son las llaves del mapa, el ámbito es más estrecho.
  Test: `test/unit/seleccion_por_concepto_test.dart`.
- No te metas al backend a menos que el usuario te lo pida.
- **NUNCA hacer `commit`, `push` ni un release por iniciativa propia.** Se preparan los cambios,
  se verifican y se informa; el `git commit`, el `git push` y cualquier build de release solo se
  ejecutan cuando Carlos lo pide explícitamente en ese momento. Una autorización anterior no
  vale para la siguiente vez.
- Revisa minuciosamente que en iOS y Android no tenga fallos o errores, que todo funcione  
  perfectamente bien, y que se vea en todas los distintos tamaños de pantallas tando de iOS como  
  de Android
- Para GIT solo del proyecto actual ArjiPagos, y solo de los archivos que tengan cambios. No  
  incluyas archivos de log, ni de editor, ni de version de sistema operativo, ni nada por el estilo.
- No me refiero a los archivos que estan en el .gitignore, sino a los archivos que no son  
  necesarios para el funcionamiento del proyecto. Por ejemplo: .claude, .idea, .vscode, etc.  
  Estos archivos solo me deben servir a mi para trabajar en el proyecto.
- Tambien cuando tengas que ejecutar algun comando en la consola, asegurate de que se  
  ejecute correctamente y que no haya ningun error.
