import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:arjipagos/src/data/dataSource/local/LimpiezaLocalDeSesion.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/FcmService.dart';
import 'package:arjipagos/src/domain/models/AuthResponse.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginBloc.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginEvent.dart';
import 'package:arjipagos/src/presentation/pages/banners/bloc/BannerBloc.dart';
import 'package:arjipagos/src/presentation/pages/banners/bloc/BannerEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosEvent.dart';
import 'package:arjipagos/src/presentation/pages/facturas/bloc/FacturaBloc.dart';
import 'package:arjipagos/src/presentation/pages/facturas/bloc/FacturaEvent.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalBloc.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalEvent.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionEvent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Cierre de sesión completo: vacía los BLoCs de datos, da de baja el token de
/// FCM y limpia lo local.
///
/// Extraído de `UserDrawer` cuando el cerrojo biométrico necesitó exactamente
/// lo mismo para su "Entrar con mi contraseña". Duplicarlo habría dejado dos
/// copias que se separan a la primera de cambio, y la mitad olvidadiza sería la
/// del FCM: sin dar de baja el token, el teléfono **sigue recibiendo las
/// notificaciones del usuario anterior**.
///
/// **No navega.** Quien llama decide a dónde ir, porque el contexto válido para
/// navegar es distinto en cada caso. La ruta correcta siempre es `'login'` con
/// una variante `restorable*`, nunca montar otro `MyApp` (ver CLAUDE.md).
///
/// El [context] tiene que estar por debajo del `MultiBlocProvider` de `MyApp`,
/// que es donde viven los BLoCs de `blocProviders`. Los dos sitios que llaman
/// aquí lo cumplen: el drawer y `CerrojoBiometrico`, que va en el `builder` del
/// `MaterialApp`.
Future<void> cerrarSesionCompleta(BuildContext context) async {
  _cierresEnCurso++;
  try {
    await _cerrarSesion(context);
  } finally {
    _cierresEnCurso--;
  }
}

/// Cuántos cierres de sesión están corriendo ahora mismo (en la práctica 0 o 1).
int _cierresEnCurso = 0;

/// `true` mientras corre [cerrarSesionCompleta].
///
/// Lo consulta `SesionObserver` antes de reaccionar a un `401`: durante un
/// cierre la sesión sigue guardada hasta el `logout()` (la baja de FCM necesita
/// el token), y una petición rechazada en ese hueco lanzaría un segundo cierre
/// encima del primero.
bool get cierreDeSesionEnCurso => _cierresEnCurso > 0;

Future<void> _cerrarSesion(BuildContext context) async {
  final AuthUseCases authUseCases = locator<AuthUseCases>();
  final FcmService fcmService = locator<FcmService>();

  // Los BLoCs se vacían ANTES de cualquier `await`, por dos motivos. Uno, que
  // después del await el `context` puede ya no ser válido. Y dos, que así no
  // queda ni un fotograma con los datos del usuario que se va: la baja del
  // token de FCM es una llamada de red y puede tardar lo suyo.
  //
  // Las referencias se toman aquí, con el `context` todavía válido, porque se
  // vuelven a vaciar al final (ver abajo) y para entonces ya no se puede leer.
  final VoidCallback limpiarBlocs = _limpiadorDeBlocsDeSesion(context);
  limpiarBlocs();

  // La sesión se lee ANTES de limpiarla: el token de acceso tiene que seguir
  // siendo válido en el momento del DELETE de FCM, por eso se espera aquí.
  final AuthResponse? authResponse = await authUseCases.getUserSession.run();

  if (authResponse != null) {
    try {
      final String? fcmToken = await fcmService.obtenerToken();
      if (fcmToken != null) {
        await fcmService.eliminarToken(
          authToken: authResponse.accessToken,
          fcmToken: fcmToken,
        );
      }
    } catch (e) {
      // Que falle la baja del token no puede impedir el cierre de sesión: sería
      // dejar al usuario dentro por un problema de red. Se anota y se sigue.
      AppLogger.warning(
        'No se pudo dar de baja el token FCM al cerrar sesión: $e',
        tag: 'Auth',
      );
    }
  }

  await authUseCases.logout.run();

  // Segunda pasada, ya sin sesión guardada. Entre la primera y el logout hay
  // una llamada de red: una carga que empezara en ese hueco (la tirilla al
  // volver a la app, un push que refresca la lista) leía todavía la sesión del
  // que se va y anotaba ya la generación nueva, así que nada la descartaba.
  // Esta pasada la invalida. Es barata: cada BLoC emite su estado inicial.
  limpiarBlocs();

  // Lo que queda fuera de la sesión guardada: descargas, foto en caché y avisos
  // de la bandeja. Después del logout, para no retrasar la baja de FCM, que
  // necesita el token vivo. Nunca lanza: ver [LimpiezaLocalDeSesion].
  await locator<LimpiezaLocalDeSesion>().limpiar(
    urlFotoPerfil: authResponse?.user.pathImageProfile,
  );
}

/// Devuelve a su estado inicial los BLoCs de datos que viven en la raíz.
///
/// **Hace falta porque los BLoCs de `blocProviders` sobreviven al cierre de
/// sesión**: cuelgan de `MyApp`, que solo se instancia una vez en el `runApp`.
/// Sin esto, lo del usuario anterior sigue en memoria y se queda en pantalla
/// mientras el siguiente login recarga —o para siempre, si esa recarga falla,
/// porque los `copyWith` de estos estados nunca vacían un campo—. Fue el fallo
/// de la familia que no cambiaba al entrar con otro usuario.
///
/// Desde el 2026-12-04 están **todos** los que guardan algo del usuario,
/// también los que se recargan solos al abrir su pantalla (carrito, avisos,
/// banners): mientras tanto seguían en memoria, y el contador de avisos del
/// anterior se veía en el menú del siguiente. Y el del login, que conservaba
/// usuario y contraseña (ver `LoginBloc._onLimpiarSesion`). Cada limpiado
/// invalida además las cargas que estén en vuelo: ver `GeneracionDeSesion`.
///
/// **Si se añade un BLoC de datos a `blocProviders`, hay que vaciarlo aquí
/// también.**
///
/// Lee los BLoCs en el momento de llamarla (con el `context` válido) y
/// devuelve la función que los vacía, que se puede llamar más de una vez sin
/// volver a tocar el `context`.
VoidCallback _limpiadorDeBlocsDeSesion(BuildContext context) {
  final MenuPrincipalBloc menu = context.read<MenuPrincipalBloc>();
  final EdoCtaPagadosBloc pagados = context.read<EdoCtaPagadosBloc>();
  final FacturaBloc facturas = context.read<FacturaBloc>();
  final NotificacionBloc avisos = context.read<NotificacionBloc>();
  final BannerBloc banners = context.read<BannerBloc>();
  final LoginBloc login = context.read<LoginBloc>();
  // Todos los emisores: la sesión es de la app, no de un contrato. Van por el
  // registro y no por `context.read` porque hay una instancia por emisor.
  final List<EdoCtaListBloc> listas = locator<EdoCtaListBlocPorEmisor>().todos
      .toList();
  final List<CarritoBloc> carritos = locator<CarritoBlocPorEmisor>().todos
      .toList();

  return () {
    for (final BlocBase<Object?> bloc in [
      menu,
      pagados,
      facturas,
      avisos,
      banners,
      login,
      ...listas,
      ...carritos,
    ]) {
      if (bloc.isClosed) {
        // Los de la raíz no se cierran mientras corre la app, pero añadir a
        // un BLoC cerrado lanza, y un cierre de sesión no puede fallar por eso.
        return;
      }
    }
    menu.add(const MenuPrincipalLimpiarSesion());
    for (final EdoCtaListBloc bloc in listas) {
      bloc.add(const EdoCtaListLimpiarSesionEvent());
    }
    pagados.add(const EdoCtaPagadosLimpiarSesionEvent());
    facturas.add(const FacturaLimpiarSesionEvent());
    for (final CarritoBloc bloc in carritos) {
      bloc.add(const CarritoLimpiarSesionEvent());
    }
    avisos.add(const NotificacionLimpiarSesionEvent());
    banners.add(const BannerLimpiarSesionEvent());
    login.add(const LoginLimpiarSesion());
  };
}
