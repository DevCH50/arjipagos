/// Strings de la aplicación ArjiPagos.
///
/// Centraliza todos los textos utilizados en la app para
/// facilitar el mantenimiento y futura internacionalización.
class AppStrings {
  AppStrings._();

  // ============================================================================
  // GENERAL
  // ============================================================================

  static const String appName = 'Arjí Pagos';
  static const String appDescription = 'Plataforma de Gestión de Pagos';

  // ============================================================================
  // SPLASH
  // ============================================================================

  static const String splashInitializing = 'Inicializando...';
  static const String splashConfiguring = 'Configurando...';
  static const String splashVerifyingSession = 'Verificando sesión...';
  static const String splashReady = 'Listo';
  static const String splashSesionEncontrada = 'Sesión encontrada';
  static const String splashBienvenido = 'Bienvenido';

  // ============================================================================
  // LOGIN
  // ============================================================================
  static const String loginUsername = 'Usuario';
  static const String loginPassword = 'Contraseña';
  static const String loginForgotPassword = '¿Olvidaste tu contraseña?';

  // ============================================================================
  // REGISTRO
  // ============================================================================

  // ============================================================================
  // GENERAL — ACCIONES COMUNES
  // ============================================================================

  static const String accept = 'Aceptar';
  static const String cancel = 'Cancelar';
  static const String confirm = 'Confirmar';
  static const String retry = 'Reintentar';
  static const String back = 'Volver';
  static const String send = 'Enviar';
  static const String error = 'Error';
  static const String info = 'Información';
  static const String understood = 'Entendido';
  static const String mostrarContrasena = 'Mostrar contraseña';
  static const String ocultarContrasena = 'Ocultar contraseña';
  static const String errorAlCargar = 'Error al cargar';

  // ============================================================================
  // HOME
  // ============================================================================
  static const String homeRefresh = 'Actualizar';

  // ============================================================================
  // MENÚ PRINCIPAL
  // ============================================================================

  static const String menuPrincipalTitle = 'Menú Principal';
  static const String menuCambiarContrasena = 'Cambiar Contraseña';
  static const String menuTocaCualquierCampo =
      'Toca cualquier campo para copiar';
  static const String menuMiCuenta = 'Mi cuenta';
  static const String menuSinAlumnos = 'Sin alumnos';
  static const String menuPagosPendientes = 'Pagos Pendientes';

  /// Pagos del emisor fiscal 2. Van por un contrato distinto de Adquira y a
  /// otra cuenta bancaria, por eso tienen pantalla y carrito propios.
  static const String menuOtrosPagos = 'Otros pagos';
  static const String menuPagosRealizados = 'Pagos Realizados';
  static const String menuFacturas = 'Facturas';

  /// Error al no poder abrir Google Play o la App Store desde Configuraciones.
  static const String resenaErrorAbrirTienda =
      'No se pudo abrir la tienda de aplicaciones. Inténtalo de nuevo más tarde.';
  static const String menuCerrando = 'Cerrando sesión...';

  // ============================================================================
  // DRAWER — DATOS DEL USUARIO
  // ============================================================================

  static const String drawerDatosPersonales = 'Datos personales';
  static const String drawerMiCuenta = 'Mi cuenta';

  // ============================================================================
  // CONFIGURACIONES
  // ============================================================================

  /// Título de la pantalla y de su entrada en el drawer.
  static const String configuracionesTitulo = 'Configuraciones';

  /// Opción que abre la ficha de la app en la tienda.
  static const String configuracionesCalificarApp = 'Calificar la app';
  static const String drawerFamilia = 'Familia';
  static const String drawerSinRegistrar = 'Sin registrar';

  // ============================================================================
  // LOGOUT
  // ============================================================================

  static const String logoutTitle = 'Cerrar Sesión';
  static const String logoutMessage = '¿Estás seguro que deseas cerrar sesión?';
  static const String logoutConfirm = 'Cerrar Sesión';

  // ============================================================================
  // ESTADOS DE CUENTA
  // ============================================================================

  static const String edoCtaTitle = 'Estados de Cuenta';
  static const String edoCtaLoading = 'Cargando estados de cuenta...';
  static const String edoCtaSinPagosPendientes = 'Sin pagos pendientes';
  static const String edoCtaSinPagosEnLinea =
      'Sin pagos disponibles para pago en línea';
  static const String edoCtaContinuar = 'Continuar';
  static const String edoCtaVence = 'Vence:';
  static const String edoCtaPagoNum = 'Pago #';
  static const String edoCtaVencido = 'Vencido';
  static const String edoCtaPendiente = 'Pendiente';
  /// Motivo de un cargo «Solo caja». Texto acordado con el backend.
  static const String edoCtaPagoEnEscuela =
      'Este pago se realiza en la escuela.';
  // El «de este concepto» no es un adorno: la regla se aplica por separado en
  // cada concepto, así que un mensaje que hable de "los pagos anteriores" a
  // secas manda al usuario a buscar renglones que no tienen nada que ver.
  static const String edoCtaInfoDialogMsg =
      'Debes seleccionar primero los pagos anteriores de este concepto para '
      'poder seleccionar este.';
  static const String edoCtaOrdenPagosMsg =
      'Debe seleccionar los pagos de cada concepto en orden '
      '(del más antiguo al más reciente)';
  static const String edoCtaLimpiarSeleccion = 'Limpiar selección';
  static const String edoCtaReferenciaLimiteAlcanzado =
      'No es posible agregar más pagos a esta transacción.\n\n'
      'El límite de la pasarela de pago ha sido alcanzado. '
      'Realiza el pago con los pagos seleccionados y '
      'después agrega los restantes.';

  // ============================================================================
  // CARRITO
  // ============================================================================

  static const String carritoTitle = 'Carrito';
  static const String carritoLoading = 'Cargando carrito...';
  static const String carritoVaciarTitle = 'Vaciar carrito';
  static const String carritoVaciarConfirm =
      '¿Estás seguro de que deseas vaciar el carrito?';
  static const String carritoVaciar = 'Vaciar';
  static const String carritoEmpty = 'Selecciona pagos desde Estados de Cuenta';
  static const String carritoSinPagos = 'No hay pagos seleccionados';
  static const String carritoPagar = 'Pagar';
  static const String carritoProcesando = 'Procesando...';
  static const String carritoQuitar = 'Quitar';
  static const String carritoQuitarOrden =
      'Debe quitar primero los pagos más recientes de este concepto';

  // Avisos de la revisión que se hace antes de abrir Adquira.
  static const String carritoCargosCambiaronTitle = 'Tus pagos cambiaron';
  static const String carritoCargosCambiaron =
      'Algunos pagos cambiaron y ya no se pueden hacer desde la app. '
      'Actualizamos tu estado de cuenta.';
  static const String carritoImporteCambioTitle = 'El importe cambió';
  static const String carritoImporteCambio =
      'El total de tus pagos se actualizó. Revísalo antes de continuar.';
  static const String carritoTotalAnterior = 'Total anterior:';
  static const String carritoTotalNuevo = 'Total nuevo:';
  static const String carritoContinuarPago = 'Continuar';
  static const String carritoSinVerificarTitle = 'No se abrió el pago';
  static const String carritoSinVerificar =
      'No pudimos revisar tu estado de cuenta antes de cobrar. No se realizó '
      'ningún cargo.';
  static const String carritoReferenciaExcede =
      'La referencia de pago excede el límite permitido por la pasarela.\n\n'
      'Regresa a Estados de Cuenta y reduce la cantidad de pagos seleccionados.';

  // ============================================================================
  // PAGO WEBVIEW
  // ============================================================================

  static const String pagoWebViewTitle = 'Realizar Pago';
  static const String pagoLoading = 'Cargando página de pago...';
  static const String pagoExitosoTitle = 'Pago exitoso';
  static const String pagoExitosoMsg =
      'Tu pago ha sido procesado correctamente.';
  static const String pagoErrorTitle = 'Error en el pago';
  static const String pagoCancelarTitle = 'Cancelar pago';
  static const String pagoCancelarMsg =
      '¿Estás seguro de que deseas cancelar el pago?';
  static const String pagoContinuar = 'Continuar pago';
  static const String pagoNoProcesado = 'El pago no pudo ser procesado';
  static const String pagoProcesadoCorrectamente =
      'Pago procesado correctamente';
  static const String pagoRealizadoConExito = 'Pago realizado con éxito';

  // --- OpenPay ("Otros pagos", emisor fiscal 2) -------------------------------
  // Solo se usan cuando el cobro NO llega a empezar. En cuanto el formulario de
  // OpenPay se abre, lo que se le enseña al usuario es el `message` que manda el
  // backend en el retorno, que distingue casos que desde aquí no se ven —sobre
  // todo «pagaste pero no identificamos los cargos», donde el dinero sí salió y
  // decir «rechazado» empujaría a pagar dos veces—.

  /// Fallo al crear el cobro sin que el backend explique por qué.
  static const String openpayNoSePudoIniciar =
      'No pudimos iniciar el pago con tarjeta. Vuelve a intentarlo en unos '
      'minutos; no se te ha cobrado nada.';

  /// No hay cargos que cobrar. En la práctica no debería verse: el botón de
  /// pagar ya exige carrito con renglones.
  static const String openpaySinReferencia =
      'No hay cargos seleccionados para pagar.';

  /// `crear-cargo` respondió 401. Al aceptar se vuelve al login.
  static const String openpaySesionExpirada =
      'Tu sesión expiró. Vuelve a entrar para pagar; no se te ha cobrado nada.';

  // Al cerrar el WebView de OpenPay sin que llegara el retorno, la app pregunta
  // al backend en qué quedó el cobro. Ver `AvisoCierreCobro`. Los mensajes
  // solo se usan cuando el backend no manda el suyo.

  /// Mientras se consulta el estado del cobro.
  static const String openpayVerificando = 'Confirmando tu pago...';

  static const String openpayRechazadoTitle = 'Pago rechazado';
  static const String openpayRechazadoMsg =
      'El banco no autorizó el pago. Tus pagos siguen en el carrito.';

  static const String openpayNoCompletadoTitle = 'No se completó el pago';
  /// No invita a pagar otra vez sin más: un `pendiente` puede ser un cobro que
  /// OpenPay aún está terminando.
  static const String openpayNoCompletadoMsg =
      'Si ya pagaste, se verá reflejado en unos minutos. Si no, tus pagos '
      'siguen en el carrito.';

  /// Puede que sí se cobrara: lo importante es que no pague dos veces.
  // Adquira rechaza con código 5 una referencia que ya se usó: lo más probable
  // es que ese pago ya se cobrara y el aviso no llegara.
  static const String adquiraReferenciaUsadaTitle =
      'Tu pago pudo haberse cobrado';
  static const String adquiraReferenciaUsadaMsg =
      'Es posible que tu pago ya se haya cobrado. No vuelvas a pagar; '
      'comunícate con el colegio.';

  static const String openpaySinConfirmarTitle = 'No pudimos confirmar tu pago';
  static const String openpaySinConfirmarMsg =
      'NO vuelvas a pagar. Revisa tu estado de cuenta en unos minutos: si los '
      'cargos siguen pendientes, podrás pagarlos entonces.';

  // ============================================================================
  // NOTIFICACIONES
  // ============================================================================

  static const String notificacionesTitle = 'Notificaciones';
  static const String notificacionesMarcarLeidas = 'Marcar todas leídas';
  static const String notificacionesSinNotif = 'Sin notificaciones';
  static const String notificacionesAquiApareceran =
      'Cuando tengas notificaciones aparecerán aquí';

  // Canal de notificaciones Android — nombre y descripción visibles en Ajustes del sistema
  static const String fcmChannelNombre = 'Arjipagos';
  static const String fcmChannelDescripcion =
      'Notificaciones de pagos y estados de cuenta';

  // ============================================================================
  // CAMBIAR CONTRASEÑA
  // ============================================================================

  static const String cambiarContrasenaTitle = 'Cambiar Contraseña';
  static const String cambiarContrasenaActual = 'Contraseña actual';
  static const String cambiarContrasenaNueva = 'Nueva contraseña';
  static const String cambiarContrasenaConfirmar = 'Confirmar nueva contraseña';
  static const String cambiarContrasenaActualizada = 'Contraseña actualizada';
  static const String cambiarContrasenaDescripcion =
      'Ingresa tu contraseña actual y la nueva contraseña que deseas establecer.';
  static const String cambiarContrasenaExitosoMsg =
      'Tu contraseña ha sido actualizada correctamente.';
  static const String cambiarContrasenaCamposMsg =
      'Por favor, completa todos los campos correctamente.';

  // Validaciones inline
  static const String cambiarContrasenaIngresaActual =
      'Ingresa tu contraseña actual';
  static const String cambiarContrasenaIngresaNueva =
      'Ingresa la nueva contraseña';
  static const String cambiarContrasenaConfirmaError =
      'Confirma la nueva contraseña';
  static const String cambiarContrasenaNoCoinciden =
      'Las contraseñas no coinciden';

  // ============================================================================
  // REGISTRO
  // ============================================================================

  // ============================================================================
  // VALIDACIONES COMUNES
  // ============================================================================

  static const String validacionCamposIncompletos = 'Campos incompletos';

  // ============================================================================
  // ERRORES
  // ============================================================================

  static const String errorNoSession = 'No hay sesión activa';
  static const String errorSesionInvalida = 'Sesión no válida';
  static const String errorNoUserId =
      'No se encontró el ID de usuario en la sesión';
  static const String errorNoToken = 'No se encontró el token de autenticación';
  static const String errorConnection = 'Sin conexión, intente más tarde';
  static const String errorUnexpected = 'Error inesperado';
  static const String errorInvalidCredentials = 'Credenciales incorrectas';
  static const String errorTimeout =
      'La solicitud tardó demasiado. Intenta de nuevo.';
  static const String errorServidorNoDisponible =
      'El servidor no está disponible en este momento. Por favor intenta más tarde.';
  static const String errorUnauthorized =
      'No autorizado. Inicia sesión de nuevo.';

  /// El servidor revocó el token (contraseña cambiada o cuenta dada de baja).
  /// Lo muestra `SesionObserver` ya en el login.
  static const String sesionTerminadaTitulo = 'Tu sesión terminó';
  static const String sesionTerminadaMensaje =
      'Por seguridad cerramos tu sesión en este teléfono. Si cambiaste tu '
      'contraseña, entra con la nueva.';

  /// Fallo de TLS: certificado inválido o cadena incompleta en el servidor.
  /// El usuario no puede hacer nada al respecto; es un problema de servidor.
  static const String errorConexionSegura =
      'No se pudo establecer una conexión segura con el servidor. Intenta más tarde.';

  /// El servidor respondió algo que no se pudo interpretar (JSON malformado).
  static const String errorRespuestaInvalida =
      'El servidor devolvió una respuesta inválida. Intenta más tarde.';

  /// Error HTTP con código de estado (5xx, o respuesta no-JSON).
  static String errorServidorHttp(int codigo) =>
      'Error del servidor ($codigo). Intenta más tarde.';
  static const String errorTokenFcmInvalido = 'Token FCM inválido';
  static const String errorDatosEliminarToken =
      'Datos inválidos para eliminar token';

  // ============================================================================
  // ALUMNO
  // ============================================================================
  static const String alumnoGroup = 'Grupo';
  static const String alumnoGroupLabel = 'Grupo:';
  // Forma en minúscula para usarse dentro de oraciones
  static const String alumnoSingular = 'alumno';
  static const String alumnoPlural = 'alumnos';

  // ============================================================================
  // HOME — ERRORES
  // ============================================================================

  // ============================================================================
  // RECUPERAR CONTRASEÑA
  // ============================================================================

  static const String recuperarContrasenaTitle = 'Recuperar contraseña';
  static const String recuperarContrasenaCorreoEnviado = 'Correo enviado';
  static const String recuperarContrasenaInstrucciones =
      'Ingresa tu usuario y correo registrado. Te enviaremos instrucciones para restablecer tu contraseña.';
  static const String recuperarContrasenaRevisa =
      'Revisa tu bandeja de entrada';
  static const String recuperarContrasenaMensajeEnviado =
      'Hemos enviado las instrucciones para recuperar tu contraseña al correo proporcionado.';
  static const String recuperarContrasenaCorreoLabel = 'Correo electrónico';
  static const String recuperarContrasenaIngresaCorreo =
      'Ingresa tu correo electrónico';
  static const String recuperarContrasenaCorreoInvalido =
      'Ingresa un correo válido';
  static const String recuperarContrasenaIngresaUsuario =
      'Ingresa tu nombre de usuario';

  // ============================================================================
  // LOGIN — EXTRAS
  // ============================================================================

  static const String loginIngresar = 'Ingresar';
  static const String loginIniciarSesion = 'Iniciar Sesión';
  static const String loginCamposIncompletosMsg =
      'Por favor, completa todos los campos para continuar.';

  /// Aviso para quien no tiene cuenta: las cuentas las da el colegio.
  static const String loginSinCuentaTitulo = '¿No tienes una cuenta?';
  static const String loginSinCuentaMensaje =
      'Ponte en contacto con tu colegio para que te proporcionen tu cuenta.';

  // ============================================================================
  // REGISTRO — EXTRAS
  // ============================================================================

  // ============================================================================
  // CARRITO — EXTRAS
  // ============================================================================

  static const String carritoVacio = 'Carrito vacío';

  // ============================================================================
  // PAGOS — PLURALIZACIÓN
  // ============================================================================

  static const String pagoSingular = 'pago';
  static const String pagoPlural = 'pagos';

  // El participio concuerda con el sustantivo: "1 pago seleccionado" frente a
  // "2 pagos seleccionados". Antes era una constante fija en plural y con un
  // solo pago salía "1 pago seleccionados".
  static const String seleccionadoSingular = 'seleccionado';
  static const String seleccionadoPlural = 'seleccionados';

  // ============================================================================
  // GENERAL — EXTRAS
  // ============================================================================

  static const String noTienesCuentaAtencion = '¡Atención!';

  // ============================================================================
  // ALUMNO — ETIQUETAS DE DETALLE
  // ============================================================================

  // ============================================================================
  // ESTADOS DE CUENTA — EMPTY
  // ============================================================================

  static const String edoCtaSinEstadosCuenta =
      'No tienes estados de cuenta por pagar';

  /// Tooltip del botón de recargar del AppBar de Estados de Cuenta.
  static const String edoCtaActualizar = 'Actualizar';

  // ============================================================================
  // PAGOS REALIZADOS
  // ============================================================================

  static const String edoCtaPagadosTitle = 'Pagos Realizados';
  static const String edoCtaPagadosLoading = 'Cargando pagos realizados...';
  static const String edoCtaPagadosSinPagos = 'Sin pagos realizados';
  static const String edoCtaPagadosSinPagosDetalle =
      'Todavía no hay pagos registrados para tus alumnos';
  static const String edoCtaPagadosSinPagosAlumno =
      'Este alumno no tiene pagos realizados';
  static const String edoCtaPagado = 'Pagado';
  static const String edoCtaPagadosFechaPago = 'Pagado el:';
  static const String edoCtaPagadosFolio = 'Folio:';
  static const String edoCtaPagadosVerTicket = 'Ver ticket';
  static const String edoCtaPagadosActualizar = 'Actualizar';

  // ============================================================================
  // BANNERS INFORMATIVOS
  // ============================================================================

  static const String bannersSeccion = 'Avisos';
  static const String bannersVerAviso = 'Ver aviso';
  /// Extracto de un aviso que solo trae una imagen, sin texto.
  static const String notificacionSoloImagen = 'Toca para ver la imagen';
  static const String bannersImagenNoDisponible = 'Imagen no disponible';
  static const String bannersImagenCargando = 'Cargando imagen';
  static const String bannersNuevo = 'Nuevo';

  // ============================================================================
  // DECORACIÓN ESTACIONAL
  // ============================================================================

  /// Cómo anuncia un lector de pantalla el adorno de cada temporada.
  ///
  /// Estas cadenas **no se ven**: son la etiqueta `Semantics` del motivo. Van
  /// redactadas como «adorno de…» a propósito, para que quien navegue con
  /// TalkBack o VoiceOver entienda que es decoración y no información que se
  /// esté perdiendo.
  static const String decoracionPatria = 'Adorno del mes patrio';
  static const String decoracionMuertos = 'Adorno del día de muertos';
  static const String decoracionNavidad = 'Adorno navideño';
  static const String decoracionAmistad = 'Adorno del día del amor y la amistad';
  static const String decoracionPrimavera = 'Adorno de primavera';
  static const String decoracionNinez = 'Adorno del día del niño';
  static const String decoracionMadres = 'Adorno del día de las madres';

  // ============================================================================
  // TICKET DE PAGO
  // ============================================================================

  static const String ticketTitle = 'Ticket de pago';
  static const String ticketErrorCarga = 'No se pudo cargar el ticket';
  static const String ticketNoDisponible =
      'Este pago no tiene un ticket disponible';
  static const String ticketSesionExpirada =
      'Tu sesión expiró. Vuelve a iniciar sesión para ver el ticket';
  static const String ticketDescargando = 'Descargando el ticket...';
  static const String ticketListo = 'Ticket listo';
  static const String ticketAbrir = 'Abrir ticket';
  static const String ticketCompartir = 'Compartir';
  static const String ticketErrorAbrir =
      'No se pudo abrir el ticket en este dispositivo';
  static const String ticketAbrirEnOtraApp = 'Abrir en otra app';
  static const String ticketPreparando = 'Preparando el ticket...';
  static const String ticketErrorVisor =
      'No se pudo mostrar el ticket aquí. Puedes compartirlo o abrirlo con otra app';

  /// Etiqueta del indicador de página del visor: "Página 2 de 3".
  ///
  /// Es función y no constante porque el texto lleva los dos números; así el
  /// literal sigue viviendo solo en esta clase.
  static String ticketPaginaDe(int actual, int total) =>
      'Página $actual de $total';

  // ============================================================================
  // AVISO DE PRIVACIDAD / VERSIÓN
  // ============================================================================

  static const String drawerAvisoPrivacidad = 'Aviso de Privacidad';
  static const String drawerVersionAndroid = 'Android';
  static const String drawerVersionIos = 'iOS';
  static const String avisoDePrivacidadActualizar = 'Actualizar';
  static const String avisoDePrivacidadErrorCarga =
      'No se pudo cargar el Aviso de Privacidad';
  static const String avisoDePrivacidadReintentar = 'Reintentar';

  // ============================================================================
  // FACTURAS
  // ============================================================================

  static const String facturasTitle = 'Facturas';
  static const String facturasLoading = 'Cargando facturas...';
  static const String facturasSinFacturas = 'No tienes facturas disponibles';
  static const String facturasFolio = 'Folio:';
  static const String facturasFecha = 'Fecha:';
  static const String facturasFechaTimbrado = 'Timbrado:';
  static const String facturasReferencia = 'Referencia:';
  static const String facturasTotal = 'Total:';
  static const String facturasCompartir = 'Compartir factura';
  static const String facturasErrorCompartir =
      'No se pudo descargar el archivo para compartir';
  static const String facturasZipSinDatos =
      'Esta factura no tiene archivo adjunto';

  // ============================================================================
  // ACTUALIZACIÓN DE LA APP
  // ============================================================================

  static const String actualizacionTituloObligatoria =
      'Actualización necesaria';
  static const String actualizacionTituloSugerida = 'Hay una versión nueva';
  static const String actualizacionTituloMantenimiento = 'En mantenimiento';

  /// Mensajes de respaldo: solo se usan si el backend no manda el suyo.
  static const String actualizacionMensajeObligatoria =
      'Esta versión de ArjiPagos ya no está disponible. Actualiza para seguir '
      'consultando tus estados de cuenta y realizando pagos.';
  static const String actualizacionMensajeSugerida =
      'Ya puedes actualizar ArjiPagos con las últimas mejoras.';
  static const String actualizacionMensajeMantenimiento =
      'Estamos realizando trabajos de mantenimiento. Vuelve a intentarlo en '
      'unos minutos.';

  static const String actualizacionBotonActualizar = 'Actualizar';
  static const String actualizacionBotonAhoraNo = 'Ahora no';
  static const String actualizacionBotonReintentar = 'Reintentar';

  static const String actualizacionErrorAbrirTienda =
      'No se pudo abrir la tienda de aplicaciones. Búscanos como ArjiPagos.';

  // ============================================================================
  // BLOQUEO BIOMÉTRICO (Face ID / Touch ID / huella)
  // ============================================================================

  /// Nombres del método de desbloqueo. "Face ID" y "Touch ID" son marcas de
  /// Apple y solo se usan en iOS; en Android se nombra el gesto, no la marca.
  static const String biometriaFaceId = 'Face ID';
  static const String biometriaTouchId = 'Touch ID';
  static const String biometriaRostro = 'reconocimiento facial';
  static const String biometriaHuella = 'huella digital';
  static const String biometriaGenerica = 'desbloqueo biométrico';
  static const String biometriaCredencial = 'código del dispositivo';

  /// Textos del diálogo nativo del sistema.
  static const String biometriaTituloNativo = 'Desbloquear Arjí Pagos';
  static const String biometriaMotivoDesbloqueo =
      'Confirma tu identidad para ver tus pagos';
  static const String biometriaCancelar = 'Cancelar';

  /// Pantalla del cerrojo.
  static const String biometriaAppBloqueada = 'Arjí Pagos está bloqueada';
  static const String biometriaDesbloquear = 'Desbloquear';
  static const String biometriaUsarContrasena = 'Entrar con mi contraseña';

  /// Interruptor del drawer.
  static const String biometriaTituloAjuste = 'Bloqueo al abrir la app';
  static const String biometriaSubtituloActivado =
      'Se pide tu identidad al volver a la aplicación';
  static const String biometriaSubtituloDesactivado =
      'La aplicación se abre sin pedir nada';
  /// Vale para los dos casos en que no se ofrece: aparato sin ningún bloqueo, y
  /// Android < 11 con solo PIN (ver `ReglaBiometriaAndroid`). En ambos, dar de
  /// alta la huella o el rostro lo resuelve: para registrarlos, el sistema
  /// exige además un código.
  static const String biometriaNoDisponibleEnAparato =
      'No disponible: activa la huella o el rostro en los ajustes de tu teléfono';

  /// Avisos de fallo. Ninguno muestra el detalle técnico: eso va a AppLogger.
  static const String biometriaErrorTitulo = 'No se pudo desbloquear';
  static const String biometriaBloqueoTemporal =
      'Demasiados intentos. Espera unos segundos y vuelve a intentarlo.';
  static const String biometriaBloqueoPermanente =
      'El sensor quedó bloqueado. Desbloquea tu dispositivo con tu código y '
      'vuelve a intentarlo.';
  static const String biometriaErrorGenerico =
      'No fue posible confirmar tu identidad. Puedes entrar con tu contraseña.';

  /// Se apaga solo cuando el aparato deja de admitir biometría, para no dejar
  /// al usuario encerrado fuera de su propia aplicación.
  static const String biometriaDesactivadoSoloTitulo = 'Bloqueo desactivado';
  static const String biometriaDesactivadoSoloMensaje =
      'Ya no hay huella, rostro ni código configurados en este dispositivo, '
      'así que se desactivó el bloqueo. Puedes volver a activarlo desde el '
      'menú cuando lo configures.';
}
