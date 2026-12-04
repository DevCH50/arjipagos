import 'package:arjipagos/src/data/dataSource/local/AutenticadorBiometrico.dart';
import 'package:arjipagos/src/data/dataSource/local/BiometriaStorage.dart';
import 'package:arjipagos/src/data/dataSource/local/DispositivoStorage.dart';
import 'package:arjipagos/src/data/dataSource/local/LimpiezaLocalDeSesion.dart';
import 'package:arjipagos/src/data/dataSource/local/ResenaNativa.dart';
import 'package:arjipagos/src/data/dataSource/local/ResenaStorage.dart';
import 'package:arjipagos/src/data/dataSource/local/SecureStorage.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/data/dataSource/local/SharedPref.dart';
import 'package:arjipagos/src/data/dataSource/local/TicketArchivoStorage.dart';
import 'package:arjipagos/src/data/dataSource/local/VersionInstalada.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/BannerService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/EdoCtaPagadosService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/EdoCtaService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/OpenpayService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/FacturaService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/FcmService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/NotificacionService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/TicketService.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/VersionService.dart';
import 'package:arjipagos/src/data/repository/AuthRepositoryImpl.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/AuthService.dart';
import 'package:arjipagos/src/data/repository/BannerRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/BiometriaRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/EdoCtaPagadosRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/EdoCtaRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/FacturaRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/NotificacionRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/TicketRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/ResenaRepositoryImpl.dart';
import 'package:arjipagos/src/data/repository/VersionRepositoryImpl.dart';
import 'package:arjipagos/src/domain/repository/AuthRepository.dart';
import 'package:arjipagos/src/domain/repository/BannerRepository.dart';
import 'package:arjipagos/src/domain/repository/BiometriaRepository.dart';
import 'package:arjipagos/src/domain/repository/EdoCtaPagadosRepository.dart';
import 'package:arjipagos/src/domain/repository/EdoCtaRepository.dart';
import 'package:arjipagos/src/domain/repository/FacturaRepository.dart';
import 'package:arjipagos/src/domain/repository/TicketRepository.dart';
import 'package:arjipagos/src/domain/repository/ResenaRepository.dart';
import 'package:arjipagos/src/domain/repository/VersionRepository.dart';
import 'package:arjipagos/src/domain/repository/NotificacionRepository.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/domain/useCases/auth/RefrescarPerfilUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/CambiarContrasenaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/GetUserSessionUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/LoginUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/LogoutUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/RecuperarContrasenaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/auth/SaveUserSessionUseCase.dart';
import 'package:arjipagos/src/domain/useCases/banners/BannerUseCases.dart';
import 'package:arjipagos/src/domain/useCases/biometria/AutenticarBiometriaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/biometria/BiometriaUseCases.dart';
import 'package:arjipagos/src/domain/useCases/biometria/CambiarBloqueoBiometricoUseCase.dart';
import 'package:arjipagos/src/domain/useCases/biometria/ConsultarBiometriaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/banners/GetBannersUseCase.dart';
import 'package:arjipagos/src/domain/useCases/edocta/EdoCtaPagadosUseCases.dart';
import 'package:arjipagos/src/domain/useCases/edocta/EdoCtaUseCases.dart';
import 'package:arjipagos/src/domain/useCases/edocta/GetEstadosDeCuentaPagadosUseCase.dart';
import 'package:arjipagos/src/domain/useCases/edocta/GetEstadosDeCuentaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/facturas/FacturaUseCases.dart';
import 'package:arjipagos/src/domain/useCases/ticket/DescargarTicketUseCase.dart';
import 'package:arjipagos/src/domain/useCases/ticket/TicketUseCases.dart';
import 'package:arjipagos/src/domain/useCases/resena/AbrirFichaTiendaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/resena/RegistrarPagoExitosoUseCase.dart';
import 'package:arjipagos/src/domain/useCases/resena/ResenaUseCases.dart';
import 'package:arjipagos/src/domain/useCases/resena/SolicitarResenaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/version/VerificarActualizacionUseCase.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/domain/useCases/facturas/GetFacturasUseCase.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/GetCountNoLeidasUseCase.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/GetNotificacionesUseCase.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/MarcarLeidaUseCase.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/MarcarTodasLeidasUseCase.dart';
import 'package:arjipagos/src/domain/useCases/notificaciones/NotificacionUseCases.dart';
import 'package:injectable/injectable.dart';

@module
abstract class AppModule {
  /// Almacenamiento de preferencias no sensibles.
  @injectable
  SharedPref get sharedPref => SharedPref();

  /// Almacenamiento seguro para tokens y datos sensibles.
  @injectable
  SecureStorage get secureStorage => SecureStorage();

  /// Identificador estable de este teléfono, para el registro de FCM.
  ///
  /// Va en SecureStorage y NO en SharedPref por el mismo motivo que la
  /// preferencia biométrica: `logout()` hace `sharedPref.clear()`, y el id
  /// tiene que sobrevivir al cierre de sesión para que el siguiente login
  /// actualice la fila del dispositivo en vez de crear otra.
  @injectable
  DispositivoStorage get dispositivoStorage => DispositivoStorage(secureStorage);

  /// Almacenes de selección de pagos: **uno por emisor fiscal**.
  ///
  /// Es un singleton porque los BLoCs que lo usan también lo son y comparten
  /// instancia por emisor. Ver `RegistroEmisores`.
  @lazySingleton
  SeleccionPagosStoragePorEmisor get seleccionPagosStoragePorEmisor =>
      SeleccionPagosStoragePorEmisor(sharedPref);

  /// Listas de estados de cuenta: una instancia por emisor fiscal.
  ///
  /// `lazySingleton` porque estos BLoCs viven lo que la app —igual que cuando
  /// colgaban de `blocProviders`— y su estado tiene que sobrevivir a entrar y
  /// salir de la pantalla.
  @lazySingleton
  EdoCtaListBlocPorEmisor get edoCtaListBlocPorEmisor =>
      EdoCtaListBlocPorEmisor(edoCtaUseCases, seleccionPagosStoragePorEmisor);

  /// Cobro por OpenPay, el del emisor fiscal 2 ("Otros pagos").
  ///
  /// No guarda estado: solo pide al backend la URL del formulario de OpenPay
  /// para una referencia. Por eso lo comparten todos los carritos.
  @injectable
  OpenpayService get openpayService => OpenpayService(authUseCases);

  /// Carritos: una instancia por emisor fiscal.
  @lazySingleton
  CarritoBlocPorEmisor get carritoBlocPorEmisor => CarritoBlocPorEmisor(
        authUseCases,
        edoCtaUseCases,
        seleccionPagosStoragePorEmisor,
        openpayService,
      );

  @injectable
  AuthService get authService => AuthService();

  @injectable
  AuthRepository get authRepository =>
      AuthRepositoryImpl(authService, secureStorage, sharedPref);

  @injectable
  AuthUseCases get authUseCases => AuthUseCases(
    login: LoginUseCase(authRepository),
    saveUserSession: SaveUserSessionUseCase(authRepository),
    getUserSession: GetUserSessionUseCase(authRepository),
    logout: LogoutUseCase(authRepository),
    cambiarContrasena: CambiarContrasenaUseCase(authRepository),
    recuperarContrasena: RecuperarContrasenaUseCase(authRepository),
    refrescarPerfil: RefrescarPerfilUseCase(authRepository),
  );

  // ============================================================================
  // ESTADOS DE CUENTA (EDO CTA)
  // ============================================================================

  @injectable
  EdoCtaService get edoCtaService => EdoCtaService(authUseCases);

  @injectable
  EdoCtaRepository get edoCtaRepository => EdoCtaRepositoryImpl(edoCtaService);

  @injectable
  EdoCtaUseCases get edoCtaUseCases =>
      EdoCtaUseCases(getEstadosDeCuenta: GetEstadosDeCuentaUseCase(edoCtaRepository));

  // ============================================================================
  // PAGOS REALIZADOS (EDO CTA PAGADOS)
  // ============================================================================

  @injectable
  EdoCtaPagadosService get edoCtaPagadosService =>
      EdoCtaPagadosService(authUseCases);

  @injectable
  EdoCtaPagadosRepository get edoCtaPagadosRepository =>
      EdoCtaPagadosRepositoryImpl(edoCtaPagadosService);

  @injectable
  EdoCtaPagadosUseCases get edoCtaPagadosUseCases => EdoCtaPagadosUseCases(
        getEstadosDeCuentaPagados:
            GetEstadosDeCuentaPagadosUseCase(edoCtaPagadosRepository),
      );

  // ============================================================================
  // BANNERS INFORMATIVOS
  // ============================================================================

  @injectable
  BannerService get bannerService => BannerService(authUseCases);

  @injectable
  BannerRepository get bannerRepository => BannerRepositoryImpl(bannerService);

  @injectable
  BannerUseCases get bannerUseCases =>
      BannerUseCases(getBanners: GetBannersUseCase(bannerRepository));

  // ============================================================================
  // TICKET DE PAGO
  // ============================================================================

  @injectable
  TicketService get ticketService => TicketService(authUseCases);

  @injectable
  TicketArchivoStorage get ticketArchivoStorage => TicketArchivoStorage();

  /// Lo que `cerrarSesionCompleta` borra del teléfono fuera de la sesión:
  /// descargas, foto de perfil en caché y avisos de la bandeja.
  @injectable
  LimpiezaLocalDeSesion get limpiezaLocalDeSesion => LimpiezaLocalDeSesion();

  @injectable
  TicketRepository get ticketRepository =>
      TicketRepositoryImpl(ticketService, ticketArchivoStorage);

  @injectable
  TicketUseCases get ticketUseCases => TicketUseCases(
        descargarTicket: DescargarTicketUseCase(ticketRepository),
      );

  // ============================================================================
  // NOTIFICACIONES
  // ============================================================================

  @injectable
  FcmService get fcmService => FcmService();

  @injectable
  NotificacionService get notificacionService =>
      NotificacionService(authUseCases);

  @injectable
  NotificacionRepository get notificacionRepository =>
      NotificacionRepositoryImpl(notificacionService);

  @injectable
  NotificacionUseCases get notificacionUseCases => NotificacionUseCases(
        getNotificaciones: GetNotificacionesUseCase(notificacionRepository),
        getCountNoLeidas: GetCountNoLeidasUseCase(notificacionRepository),
        marcarLeida: MarcarLeidaUseCase(notificacionRepository),
        marcarTodasLeidas: MarcarTodasLeidasUseCase(notificacionRepository),
      );

  // ============================================================================
  // FACTURAS
  // ============================================================================

  @injectable
  FacturaService get facturaService => FacturaService(authUseCases);

  @injectable
  FacturaRepository get facturaRepository =>
      FacturaRepositoryImpl(facturaService);

  @injectable
  FacturaUseCases get facturaUseCases =>
      FacturaUseCases(getFacturas: GetFacturasUseCase(facturaRepository));

  // ============================================================================
  // VERSIÓN DE LA APP (ACTUALIZACIÓN FORZADA)
  // ============================================================================

  @injectable
  VersionService get versionService => VersionService();

  @injectable
  VersionRepository get versionRepository =>
      VersionRepositoryImpl(versionService);

  /// El lector de la versión instalada se inyecta como función para que el
  /// caso de uso se pueda probar sin el canal nativo de `package_info_plus`.
  @injectable
  VersionUseCases get versionUseCases => VersionUseCases(
        verificarActualizacion: VerificarActualizacionUseCase(
          versionRepository,
          leerVersionInstalada: leerVersionInstalada,
        ),
      );

  // ============================================================================
  // INVITACIÓN A CALIFICAR LA APP
  // ============================================================================

  /// Contadores de la política de invitaciones (pagos, fechas, tope anual).
  @injectable
  ResenaStorage get resenaStorage => ResenaStorage(sharedPref);

  /// Canal nativo de `in_app_review`, aislado para poder mockearlo en tests.
  @injectable
  ResenaNativa get resenaNativa => ResenaNativa();

  @injectable
  ResenaRepository get resenaRepository =>
      ResenaRepositoryImpl(resenaStorage, resenaNativa);

  @injectable
  ResenaUseCases get resenaUseCases => ResenaUseCases(
        registrarPagoExitoso: RegistrarPagoExitosoUseCase(resenaRepository),
        solicitarResena: SolicitarResenaUseCase(resenaRepository),
        abrirFichaTienda: AbrirFichaTiendaUseCase(resenaRepository),
      );

  // ============================================================================
  // BLOQUEO BIOMÉTRICO (Face ID / Touch ID / huella)
  // ============================================================================

  /// Canal nativo de `local_auth`, aislado para poder mockearlo en tests.
  @injectable
  AutenticadorBiometrico get autenticadorBiometrico => AutenticadorBiometrico();

  /// La preferencia va en SecureStorage y NO en SharedPref: `logout()` hace
  /// `sharedPref.clear()` y la borraría en cada cierre de sesión.
  @injectable
  BiometriaStorage get biometriaStorage => BiometriaStorage(secureStorage);

  @injectable
  BiometriaRepository get biometriaRepository =>
      BiometriaRepositoryImpl(autenticadorBiometrico, biometriaStorage);

  @injectable
  BiometriaUseCases get biometriaUseCases => BiometriaUseCases(
        consultar: ConsultarBiometriaUseCase(biometriaRepository),
        autenticar: AutenticarBiometriaUseCase(biometriaRepository),
        cambiarBloqueo: CambiarBloqueoBiometricoUseCase(biometriaRepository),
      );
}
