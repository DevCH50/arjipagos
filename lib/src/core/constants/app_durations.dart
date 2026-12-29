/// Duraciones de la aplicación ArjiPagos.
///
/// Centraliza todos los tiempos de espera, animaciones y delays
/// para mantener consistencia en la app.
class AppDurations {
  AppDurations._();

  // ============================================================================
  // TIMEOUTS DE RED
  // ============================================================================

  /// Timeout para peticiones HTTP (30 segundos)
  static const Duration httpTimeout = Duration(seconds: 30);

  /// Espera entre consultas del estado de un cobro de OpenPay que sale
  /// `pendiente` al cerrar el WebView.
  ///
  /// Justo después de pagar, OpenPay puede tardar un momento en marcar el
  /// cargo como completado. El backend sugería esperar 3 y 6 s; se quedó en
  /// 3 y 3 (decisión de Carlos, 2026-09-28): quien cierra sin haber pagado
  /// espera unos 9 s, contando lo que tarda cada consulta (~1 s en el Oppo).
  static const Duration esperaReintentoEstadoOpenpay = Duration(seconds: 3);

  /// Timeout de cada consulta de `GET /openpay/estado` (20 segundos).
  ///
  /// Más corto que [httpTimeout] porque el tutor la espera delante de una
  /// capa, recién cerrado el pago, y una consulta colgada se reintenta. Visto
  /// en el Oppo el 2026-09-29: con la red volviendo, una consulta agotó los
  /// 30 s y la espera pasó de medio minuto. Con 20 s, el peor caso —tres
  /// consultas colgadas y dos esperas— se queda en unos 66 s.
  static const Duration timeoutEstadoOpenpay = Duration(seconds: 20);

  // ============================================================================
  // SPLASH SCREEN
  // ============================================================================

  // ============================================================================
  // ANIMACIONES
  // ============================================================================

  // ============================================================================
  // UI FEEDBACK
  // ============================================================================

  // ============================================================================
  // ACTUALIZACIÓN DE LA APP
  // ============================================================================

  /// Tiempo mínimo entre dos consultas de versión al backend.
  ///
  /// La revisión se dispara al arrancar, al llegar al login y cada vez que la
  /// app vuelve del segundo plano. Es corto porque de esa consulta depende el
  /// **modo mantenimiento**: quien tenía la app abierta cuando se activó tiene
  /// que verlo en cuanto vuelva. Sin ningún intervalo, cada parpadeo de primer
  /// plano —el diálogo de huella, el selector de archivos— sería una petición.
  static const Duration intervaloRevisionMantenimiento = Duration(seconds: 30);

  /// Tiempo mínimo entre dos consultas del perfil (`GET /api/v1/me`) al volver
  /// del segundo plano. El mismo que el del mantenimiento, por lo mismo: que
  /// los parpadeos de primer plano no sean una petición cada uno.
  static const Duration intervaloRevisionPerfil = Duration(seconds: 30);

  /// Tiempo mínimo entre dos relecturas de los cargos al volver del segundo
  /// plano. Si se vuelve antes, no se pierde: se hace al cumplirse.
  static const Duration intervaloSincronizarCargos = Duration(seconds: 10);

  /// Margen para juntar en una sola relectura varias señales seguidas del
  /// servidor (quien cancela seis cargos manda más de una).
  static const Duration agruparSenalesCargos = Duration(milliseconds: 400);

  /// Tope de la espera al azar que puede pedir el servidor (`dispersion_s`)
  /// cuando un cambio toca a todo el colegio.
  static const int maxDispersionCargosSegundos = 120;

  /// Pausa tras navegar al login antes de abrir el aviso de sesión terminada:
  /// el `removeUntil` de esa navegación se llevaría un diálogo abierto a la vez.
  static const Duration esperaTrasNavegacion = Duration(milliseconds: 300);

  /// Tiempo mínimo entre dos avisos de actualización **sugerida**.
  ///
  /// Con consultas cada 30 s, el aviso que se descarta con "Ahora no" volvería
  /// a salir casi en cada regreso a la app. Solo aplica a la sugerida: la
  /// obligatoria y el mantenimiento se muestran siempre.
  static const Duration intervaloAvisoSugerido = Duration(minutes: 15);

  /// Espera máxima de la consulta de versión al pulsar "Entrar".
  ///
  /// El usuario está mirando el botón: si el servidor no contesta en este
  /// tiempo, se sigue con el login como si no hubiera mantenimiento.
  static const Duration timeoutVersionLogin = Duration(seconds: 5);
}
