import 'dart:async';

import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:arjipagos/src/core/utils/network_error_mapper.dart';
import 'package:arjipagos/src/core/utils/html_utils.dart';
import 'package:arjipagos/src/data/dataSource/local/BadgeIconoApp.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/FcmService.dart';
import 'package:arjipagos/src/domain/models/notificacion/notificacion.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/NotificacionUseCases.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart' as utils;
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionEvent.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionState.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/utils/GeneracionDeSesion.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// BLoC que gestiona el estado de la pantalla de notificaciones.
///
/// Responsabilidades:
/// - Carga paginada de notificaciones desde el servidor.
/// - Seguimiento del conteo de notificaciones no leídas (badge).
/// - Marcar una o todas las notificaciones como leídas (optimistic update local).
/// - Insertar notificaciones recibidas en foreground sin recargar la lista.
/// - Suscribirse a [FirebaseMessaging.onMessage] para capturar mensajes en
///   primer plano y activar el indicador visual de nueva notificación.
///
/// Depende de [NotificacionUseCases] para acceder a la capa de dominio.
class NotificacionBloc extends Bloc<NotificacionEvent, NotificacionState>
    with GeneracionDeSesion {
  /// Casos de uso del dominio para la gestión de notificaciones.
  final NotificacionUseCases notificacionUseCases;

  /// Suscripción al stream de mensajes FCM en foreground.
  StreamSubscription<RemoteMessage>? _fcmForegroundSub;

  /// Suscripción al stream de notificaciones tocadas desde background.
  StreamSubscription<RemoteMessage>? _fcmBackgroundTapSub;

  /// Cómo se traslada el conteo de no leídas al globo del icono.
  ///
  /// Por defecto es [BadgeIconoApp.fijar]. Se inyecta en las pruebas porque el
  /// original habla por un `MethodChannel` que solo existe en iOS.
  final Future<void> Function(int) _sincronizarBadge;

  NotificacionBloc(
    this.notificacionUseCases, {
    // Parámetros opcionales para facilitar el testing sin Firebase real.
    Stream<RemoteMessage>? fcmForegroundStream,
    Stream<RemoteMessage>? fcmBackgroundTapStream,
    Future<RemoteMessage?> Function()? getInitialMessage,
    Future<void> Function(int)? sincronizarBadge,
  })  : _sincronizarBadge = sincronizarBadge ?? BadgeIconoApp.fijar,
        super(const NotificacionState()) {
    on<NotificacionInicialEvent>(_onNotificacionInicialEvent);
    on<CargarMasNotificacionesEvent>(_onCargarMasNotificaciones);
    on<MarcarLeidaEvent>(_onMarcarLeida);
    on<MarcarTodasLeidasEvent>(_onMarcarTodasLeidas);
    on<ActualizarContadorEvent>(_onActualizarContador);
    on<NotificacionForegroundRecibidaEvent>(_onNotificacionForegroundRecibida);
    on<ResetNuevaNotificacionEvent>(_onResetNuevaNotificacion);
    on<NotificacionAbiertaDesdeBackgroundEvent>(_onNotificacionAbiertaDesdeBackground);
    on<ResetDebeNavegarEvent>(_onResetDebeNavegar);
    on<NotificacionLimpiarSesionEvent>(_onLimpiarSesion);

    // Caso 1: app en primer plano → FCM entrega el mensaje directamente.
    _fcmForegroundSub =
        (fcmForegroundStream ?? FirebaseMessaging.onMessage)
            .listen(_onFcmForegroundMessage);

    // Caso 2: app en background → usuario toca la notificación del sistema.
    _fcmBackgroundTapSub =
        (fcmBackgroundTapStream ?? FirebaseMessaging.onMessageOpenedApp)
            .listen((message) {
      if (_llevaASuPropiaPantalla(message)) {
        add(const NotificacionAbiertaDesdeBackgroundEvent());
      }
    });

    // Caso 3: app terminada → la notificación la lanzó; leer el mensaje inicial.
    (getInitialMessage ?? FirebaseMessaging.instance.getInitialMessage)()
        .then((message) {
      if (message != null && _llevaASuPropiaPantalla(message)) {
        add(const NotificacionAbiertaDesdeBackgroundEvent());
      }
    });
  }

  /// Mantiene el globo del icono de iOS igual al conteo de no leídas.
  ///
  /// Va aquí, y no en cada `emit`, **a propósito**: `noLeidas` se toca desde
  /// siete sitios distintos —carga inicial, marcar una, marcar todas, refrescar
  /// el contador, push en primer plano, apertura desde background— y repartir la
  /// llamada por todos ellos garantiza que el próximo que se añada se olvide.
  /// `onChange` los cubre todos con un solo punto.
  ///
  /// Se compara antes de llamar porque la mayoría de los cambios de estado
  /// —`isLoading`, `hayNueva`, la paginación— no tocan el conteo, y no hay que
  /// molestar al canal nativo por ellos.
  @override
  void onChange(Change<NotificacionState> cambio) {
    super.onChange(cambio);

    if (cambio.currentState.noLeidas != cambio.nextState.noLeidas) {
      // Sin `await`: el globo del icono es un adorno, y `onChange` es síncrono.
      // `BadgeIconoApp.fijar` nunca lanza, así que no hay futuro que vigilar.
      _sincronizarBadge(cambio.nextState.noLeidas);
    }
  }

  @override
  Future<void> close() {
    _fcmForegroundSub?.cancel();
    _fcmBackgroundTapSub?.cancel();
    return super.close();
  }

  // ---------------------------------------------------------------------------
  // Handler privado de FCM foreground
  // ---------------------------------------------------------------------------

  /// ¿El toque de esta notificación debe llevar a la pantalla de Notificaciones?
  ///
  /// **No**, si el push es de pago exitoso (`campania: "pago"`). Ese lleva a
  /// Pagos Realizados, y lo atiende `EdoCtaPagadosBloc`. Sin este filtro este
  /// BLoC se traga *cualquier* toque y el usuario acaba en la pantalla
  /// equivocada — era el primer cambio que pedía `PLAN_PUSH_PAGO_EXITOSO.md`.
  ///
  /// El filtro es **solo para el toque**. En primer plano la notificación sí se
  /// inserta en la lista y enciende el punto rojo, venga de donde venga: eso no
  /// navega a ningún sitio, y el push de pago también tiene que quedar
  /// registrado en Notificaciones.
  bool _llevaASuPropiaPantalla(RemoteMessage message) {
    return message.data['campania']?.toString() !=
        EdoCtaPagadosBloc.campaniaPago;
  }

  /// Convierte un [RemoteMessage] de FCM en un [NotificacionForegroundRecibidaEvent]
  /// y lo despacha al BLoC para actualizar la UI sin llamada de red.
  void _onFcmForegroundMessage(RemoteMessage message) {
    AppLogger.info(
      'FCM foreground — notification.title: "${message.notification?.title}" | '
      'notification.body: "${message.notification?.body}"',
      tag: 'FCM',
    );
    AppLogger.info(
      'FCM foreground — data: ${message.data}',
      tag: 'FCM',
    );

    // Los campos `data` tienen PRIORIDAD sobre `notification`.
    // El backend puede enviar un título genérico en notification.title y el
    // contenido real en data.title / data.message (que puede contener HTML).
    final dataTitle = message.data['title']?.toString() ?? '';
    final dataBodyRaw = message.data['message']?.toString() ??
        message.data['body']?.toString() ?? '';
    // El HTML se guarda entero, igual que llega del historial: el renglón ya lo
    // limpia al pintarlo, y el detalle lo necesita para enseñar la imagen y el
    // formato. `stripHtml` aquí solo dice si hay algo que leer.
    final bool hayCuerpo =
        stripHtml(dataBodyRaw).isNotEmpty || contieneImagen(dataBodyRaw);

    final systemTitle = message.notification?.title ?? '';
    final systemBody = message.notification?.body ?? '';

    // Si el backend usa el nombre de la app como título genérico, ignorarlo.
    final titulo = (dataTitle.isNotEmpty && dataTitle != 'ArjiPagos')
        ? dataTitle
        : (systemTitle.isNotEmpty && systemTitle != 'ArjiPagos')
            ? systemTitle
            : 'ArjiPagos';

    // Identificador real de la fila `usermobile_message` que el backend creó
    // para este aviso. Lo manda en `data.usermessage_id` —como texto, que es lo
    // único que FCM transporta— en TODOS los envíos visibles, incluidos los de
    // prueba: `enviarAlUsuario()` es el único camino que escribe historial.
    //
    // Hasta el 2026-08-27 aquí se ponía `id: 0` y se tiraba el identificador.
    // Consecuencia: al abrir la notificación, el detalle pedía marcar como
    // leída la número 0, el servidor la rechazaba y el usuario recibía un
    // diálogo de error mientras el contador se quedaba clavado. Le pasaba a
    // cualquier aviso que llegara con la app abierta.
    final idMensaje =
        int.tryParse(message.data['usermessage_id']?.toString() ?? '') ?? 0;

    final notificacion = Notificacion(
      id: idMensaje,
      titulo: titulo,
      mensaje: hayCuerpo ? dataBodyRaw : systemBody,
      campania: message.data['campania']?.toString() ?? '',
      fecha: DateTime.now(),
      isRead: false,
    );

    // Un push silencioso (`refrescar_banners`, el del perfil, el de los cargos)
    // es una orden para la app, no un aviso: metería un renglón «ArjiPagos» en
    // blanco y subiría el contador. No se mira [titulo], que nunca está vacío.
    final bool esAviso =
        idMensaje > 0 ||
        hayCuerpo ||
        textoVisibleDelPush(message).hayContenido;
    if (!esAviso) {
      return;
    }

    add(NotificacionForegroundRecibidaEvent(notificacion: notificacion));
  }

  // ---------------------------------------------------------------------------
  // Handlers de eventos
  // ---------------------------------------------------------------------------

  /// Carga la primera página de notificaciones y el conteo de no leídas en paralelo.
  ///
  /// Ambas peticiones se lanzan simultáneamente con [Future.wait] para reducir
  /// la latencia percibida. Si cualquiera de las dos falla, se emite el error.
  Future<void> _onNotificacionInicialEvent(
    NotificacionInicialEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    // Indicar carga inicial, limpiar errores anteriores y resetear paginación.
    emit(state.copyWith(
      isLoading: true,
      notificaciones: const [],
      paginaActual: 1,
      hayMas: true,
      clearError: true,
    ));

    try {
      // Ejecutar ambas peticiones en paralelo.
      final resultados = await Future.wait([
        notificacionUseCases.getNotificaciones.run(page: 1),
        notificacionUseCases.getCountNoLeidas.run(),
      ]);

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      final resultadoLista = resultados[0] as utils.Resource<List<Notificacion>>;
      final resultadoConteo = resultados[1] as utils.Resource<int>;

      // Procesar resultado de la lista.
      if (resultadoLista is utils.Error<List<Notificacion>>) {
        emit(state.copyWith(
          isLoading: false,
          errorMessage: resultadoLista.msg,
        ));
        return;
      }

      // Procesar resultado del conteo (error no bloquea la lista).
      final int conteoNoLeidas;
      if (resultadoConteo is utils.Success<int>) {
        conteoNoLeidas = resultadoConteo.data;
      } else {
        // Si falla el conteo, conservar el valor actual para no degradar la UI.
        conteoNoLeidas = state.noLeidas;
      }

      final lista = (resultadoLista as utils.Success<List<Notificacion>>).data;

      emit(state.copyWith(
        notificaciones: lista,
        noLeidas: conteoNoLeidas,
        // El usuario abrió la pantalla de notificaciones → apagar el indicador.
        hayNueva: false,
        isLoading: false,
        // Si la primera página devuelve menos registros de lo esperado o vacía,
        // asumimos que no hay más páginas.
        hayMas: lista.isNotEmpty,
        paginaActual: 1,
        clearError: true,
      ));
    } catch (e) {
      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error('Error inesperado al cargar notificaciones: $e',
          tag: 'Notificacion');
      emit(state.copyWith(
        isLoading: false,
        errorMessage: mensajeErrorRed(e),
      ));
    }
  }

  /// Carga la siguiente página y agrega los resultados a la lista existente.
  ///
  /// No hace nada si ya se está cargando más o si no hay más páginas disponibles.
  Future<void> _onCargarMasNotificaciones(
    CargarMasNotificacionesEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    // Evitar peticiones redundantes.
    if (state.isCargandoMas || !state.hayMas) {
      return;
    }

    emit(state.copyWith(isCargandoMas: true, clearError: true));

    try {
      final siguientePagina = state.paginaActual + 1;
      final resultado = await notificacionUseCases.getNotificaciones.run(
        page: siguientePagina,
      );

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      if (resultado is utils.Success<List<Notificacion>>) {
        final nuevas = resultado.data;
        emit(state.copyWith(
          // Agregar las nuevas notificaciones al final de la lista actual.
          notificaciones: List<Notificacion>.from(state.notificaciones)
            ..addAll(nuevas),
          isCargandoMas: false,
          // Si la respuesta llegó vacía, no hay más páginas.
          hayMas: nuevas.isNotEmpty,
          paginaActual: nuevas.isNotEmpty ? siguientePagina : state.paginaActual,
        ));
      } else if (resultado is utils.Error<List<Notificacion>>) {
        emit(state.copyWith(
          isCargandoMas: false,
          errorMessage: resultado.msg,
        ));
      } else {
        emit(state.copyWith(isCargandoMas: false));
      }
    } catch (e) {
      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error('Error inesperado al cargar más notificaciones: $e',
          tag: 'Notificacion');
      emit(state.copyWith(
        isCargandoMas: false,
        errorMessage: mensajeErrorRed(e),
      ));
    }
  }

  /// Marca una notificación individual como leída.
  ///
  /// Primero llama al servidor y, si tiene éxito, actualiza el item en la lista
  /// local y decrementa el contador de no leídas (optimistic update tras confirmación).
  Future<void> _onMarcarLeida(
    MarcarLeidaEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    // Sin identificador válido no hay nada que marcar, ni aquí ni en el
    // servidor. Se sale en silencio: la notificación se reconcilia en la
    // siguiente carga de la lista.
    //
    // Solo debería ocurrir si un push llegara sin `usermessage_id`, es decir si
    // alguien mandara un aviso visible sin pasar por `enviarAlUsuario()` —el
    // único camino del backend que escribe historial—. Se contempla porque el
    // precio de no hacerlo es alto: `POST /notificaciones/0/leer` devuelve
    // error y el usuario se comía un `AlertDialog` por abrir una notificación.
    // Ese era el fallo que se arrastraba cuando aquí llegaba siempre un 0.
    //
    // Tampoco se marca en local: sin identificador no hay manera de distinguir
    // una notificación de otra, y emparejar por `id == 0` marcaría de golpe
    // todas las que estuvieran en ese caso.
    if (event.id <= 0) {
      AppLogger.warning(
        'Notificación sin usermessage_id: no se puede marcar como leída',
        tag: 'Notificacion',
      );
      return;
    }

    try {
      final resultado = await notificacionUseCases.marcarLeida.run(event.id);

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      if (resultado is utils.Success<bool> && resultado.data) {
        // Actualizar el item localmente sin recargar la lista completa.
        final listaActualizada = state.notificaciones.map((n) {
          if (n.id == event.id && !n.isRead) {
            return n.copyWith(isRead: true);
          }
          return n;
        }).toList();

        // Solo decrementar el contador si la notificación no estaba ya leída.
        final eraNoLeida = state.notificaciones
            .any((n) => n.id == event.id && !n.isRead);
        final nuevoConteo = eraNoLeida
            ? (state.noLeidas - 1).clamp(0, state.noLeidas)
            : state.noLeidas;

        emit(state.copyWith(
          notificaciones: listaActualizada,
          noLeidas: nuevoConteo,
          clearError: true,
        ));
      } else if (resultado is utils.Error<bool>) {
        emit(state.copyWith(errorMessage: resultado.msg));
      }
    } catch (e) {
      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error('Error inesperado al marcar notificación como leída: $e',
          tag: 'Notificacion');
      emit(state.copyWith(
        errorMessage: mensajeErrorRed(e),
      ));
    }
  }

  /// Marca todas las notificaciones del usuario como leídas.
  ///
  /// Si el servidor confirma la operación, actualiza toda la lista local
  /// poniendo [isRead] en true y resetea el contador de no leídas a cero.
  Future<void> _onMarcarTodasLeidas(
    MarcarTodasLeidasEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    try {
      final resultado = await notificacionUseCases.marcarTodasLeidas.run();

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      if (resultado is utils.Success<bool> && resultado.data) {
        // Marcar todas las notificaciones de la lista local como leídas.
        final listaActualizada = state.notificaciones
            .map((n) => n.copyWith(isRead: true))
            .toList();

        emit(state.copyWith(
          notificaciones: listaActualizada,
          noLeidas: 0,
          clearError: true,
        ));
      } else if (resultado is utils.Error<bool>) {
        emit(state.copyWith(errorMessage: resultado.msg));
      }
    } catch (e) {
      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error(
          'Error inesperado al marcar todas las notificaciones como leídas: $e',
          tag: 'Notificacion');
      emit(state.copyWith(
        errorMessage: mensajeErrorRed(e),
      ));
    }
  }

  /// Recarga únicamente el conteo de notificaciones no leídas.
  ///
  /// No modifica la lista de notificaciones. Útil para refrescar el badge
  /// al volver a la pantalla o al recibir un evento externo.
  Future<void> _onActualizarContador(
    ActualizarContadorEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    try {
      final resultado = await notificacionUseCases.getCountNoLeidas.run();

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      if (resultado is utils.Success<int>) {
        emit(state.copyWith(noLeidas: resultado.data, clearError: true));
      } else if (resultado is utils.Error<int>) {
        emit(state.copyWith(errorMessage: resultado.msg));
      }
    } catch (e) {
      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error(
          'Error inesperado al actualizar el contador de notificaciones: $e',
          tag: 'Notificacion');
      emit(state.copyWith(
        errorMessage: mensajeErrorRed(e),
      ));
    }
  }

  /// Inserta una notificación recibida en foreground al inicio de la lista.
  ///
  /// No realiza ninguna llamada de red. La notificación se agrega directamente
  /// al principio de la lista en memoria, se incrementa el contador de no leídas
  /// y se activa [hayNueva] para mostrar el punto rojo pulsante en el AppBar.
  void _onNotificacionForegroundRecibida(
    NotificacionForegroundRecibidaEvent event,
    Emitter<NotificacionState> emit,
  ) {
    // Insertar la nueva notificación al inicio para que aparezca en primer lugar.
    final listaActualizada = [
      event.notificacion,
      ...state.notificaciones,
    ];

    emit(state.copyWith(
      notificaciones: listaActualizada,
      noLeidas: state.noLeidas + 1,
      // Activar el indicador visual de "nueva notificación" en el AppBar.
      hayNueva: true,
    ));
  }

  /// Apaga el indicador de nueva notificación.
  ///
  /// Se dispara cuando el usuario toca la campana en el AppBar,
  /// indicando que ya vio la alerta visual.
  void _onResetNuevaNotificacion(
    ResetNuevaNotificacionEvent event,
    Emitter<NotificacionState> emit,
  ) {
    emit(state.copyWith(hayNueva: false));
  }

  /// Apaga la señal de navegación automática.
  ///
  /// Se dispara desde [MenuPrincipalPage] justo después de haber navegado
  /// a [NotificacionesPage], para evitar re-navegaciones en reconstrucciones.
  void _onResetDebeNavegar(
    ResetDebeNavegarEvent event,
    Emitter<NotificacionState> emit,
  ) {
    emit(state.copyWith(debeNavegar: false));
  }

  /// Maneja la apertura de la app desde una notificación en background o terminada.
  ///
  /// Activa [hayNueva] (punto rojo pulsante) y [debeNavegar] (señal para que
  /// [MenuPrincipalPage] navegue automáticamente a [NotificacionesPage]).
  /// Luego refresca el contador real desde el servidor.
  Future<void> _onNotificacionAbiertaDesdeBackground(
    NotificacionAbiertaDesdeBackgroundEvent event,
    Emitter<NotificacionState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    // Activar el punto rojo pulsante y la señal de navegación automática.
    emit(state.copyWith(hayNueva: true, debeNavegar: true));

    // Refrescar el contador real desde el servidor.
    try {
      final resultado = await notificacionUseCases.getCountNoLeidas.run();

      if (emit.isDone || esDeOtraSesion(generacion)) {
        return;
      }

      if (resultado is utils.Success<int>) {
        emit(state.copyWith(noLeidas: resultado.data, clearError: true));
      }
    } catch (e) {
      // No bloquear el flujo si falla el conteo; el badge se corregirá
      // la próxima vez que el usuario abra la pantalla de notificaciones.
      AppLogger.warning(
        'No se pudo refrescar el contador tras abrir desde background: $e',
        tag: 'FCM',
      );
    }
  }

  /// Devuelve el BLoC a su estado inicial al cerrar sesión.
  ///
  /// Estado entero y no un `copyWith`, que nunca vacía la lista: si no, los
  /// avisos del usuario que se va seguirían en memoria. Al pasar `noLeidas` a
  /// cero, [onChange] apaga también el globo del icono de la app.
  void _onLimpiarSesion(
    NotificacionLimpiarSesionEvent event,
    Emitter<NotificacionState> emit,
  ) {
    invalidarGeneracion();
    emit(const NotificacionState());
  }
}
