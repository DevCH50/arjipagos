import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:arjipagos/src/core/utils/network_error_mapper.dart';
import 'package:arjipagos/src/data/api/configuracion_adquira.dart';
import 'package:arjipagos/src/data/api/endpoints.dart';
import 'package:arjipagos/src/data/api/pasarela_pago.dart';
import 'package:arjipagos/src/data/dataSource/local/SeleccionPagosStorage.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/OpenpayService.dart';
import 'package:arjipagos/src/domain/models/Alumno.dart';
import 'package:arjipagos/src/domain/models/AuthResponse.dart';
import 'package:arjipagos/src/domain/models/ErrorCobroOpenpay.dart';
import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/models/OpenpayCheckout.dart';
import 'package:arjipagos/src/domain/models/PagoRequest.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/domain/useCases/edocta/EdoCtaUseCases.dart';
import 'package:arjipagos/src/domain/utils/DepurarSeleccion.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/utils/GeneracionDeSesion.dart';
import 'package:arjipagos/src/presentation/utils/RelecturaSilenciosa.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// BLoC para manejar el carrito de compras.
///
/// Carga los pagos seleccionados desde el storage y permite
/// quitar items, limpiar el carrito y procesar el pago.
class CarritoBloc extends Bloc<CarritoEvent, CarritoState>
    with GeneracionDeSesion, RelecturaSilenciosa {
  final SeleccionPagosStorage _seleccionStorage;
  final AuthUseCases _authUseCases;
  final EdoCtaUseCases _edoCtaUseCases;

  /// Emisor fiscal de este carrito.
  ///
  /// Parte de su identidad, no un estado que cambie: hay un carrito por emisor
  /// y ninguno sabe que existen los demás.
  final int emisorFiscalId;

  /// Cobro por OpenPay. Solo lo usan los emisores con
  /// [PasarelaPago.openpay]; para los de Adquira nunca se llama.
  final OpenpayService _openpayService;

  /// Cobro en curso. Sube al empezar uno y al abandonarlo, y así la respuesta
  /// de un cobro que ya no espera nadie se reconoce y se descarta.
  int _cobroEnCurso = 0;

  /// Si la pantalla del carrito está abierta. Este BLoC le sobrevive, y releer
  /// sin ella gastaría el aviso cuando no hay nadie para verlo.
  bool _abierto = false;

  CarritoBloc({
    required SeleccionPagosStorage seleccionStorage,
    required AuthUseCases authUseCases,
    required EdoCtaUseCases edoCtaUseCases,
    required this.emisorFiscalId,
    OpenpayService? openpayService,
  }) : _seleccionStorage = seleccionStorage,
       _authUseCases = authUseCases,
       _edoCtaUseCases = edoCtaUseCases,
       // Opcional para que los tests puedan meter un doble sin montar el
       // registro entero. Construirlo no hace nada: solo guarda el
       // `authUseCases` que ya recibimos, y la petición sale en `_onPagar`.
       _openpayService = openpayService ?? OpenpayService(authUseCases),
       super(CarritoState(emisorFiscalActivo: emisorFiscalId)) {
    on<CarritoInitialEvent>(_onInitial);
    on<CarritoSincronizarEvent>(_onSincronizar);
    on<CarritoAvisoAtendidoEvent>(_onAvisoAtendido);
    on<CarritoQuitarPagoEvent>(_onQuitarPago);
    on<CarritoLimpiarEvent>(_onLimpiar);
    on<CarritoPagarEvent>(_onPagar);
    on<CarritoPagoExitosoEvent>(_onPagoExitoso);
    on<CarritoPagoFallidoEvent>(_onPagoFallido);
    on<CarritoCancelarPagoEvent>(_onCancelarPago);
    on<CarritoAbandonarCobroEvent>(_onAbandonarCobro);
    on<CarritoLimpiarErrorEvent>(_onLimpiarError);
    on<CarritoLimpiarSesionEvent>(_onLimpiarSesion);
  }

  /// Descarta el error que el usuario ya vio. Ver [CarritoLimpiarErrorEvent].
  void _onLimpiarError(
    CarritoLimpiarErrorEvent event,
    Emitter<CarritoState> emit,
  ) {
    if (state.errorMessage != null) {
      emit(state.copyWith(clearError: true));
    }
  }

  /// Deja sin efecto el cobro que se estuviera preparando.
  /// Ver [CarritoAbandonarCobroEvent].
  void _onAbandonarCobro(
    CarritoAbandonarCobroEvent event,
    Emitter<CarritoState> emit,
  ) {
    _cobroEnCurso++;
    _abierto = false;
    emit(
      state.copyWith(
        isProcesandoPago: false,
        clearPagoData: true,
        clearError: true,
      ),
    );
  }

  /// Maneja el evento inicial: carga los pagos seleccionados del storage.
  Future<void> _onInitial(
    CarritoInitialEvent event,
    Emitter<CarritoState> emit,
  ) async {
    // Ver [GeneracionDeSesion]: si se cierra sesión mientras espera, se calla.
    final int generacion = generacionDeSesion;
    _abierto = true;
    empezarCargaVisible();
    emit(
      state.copyWith(
        isLoading: true,
        clearError: true,
        clearErrorDeCarga: true,
      ),
    );

    try {
      // Cargar pagos seleccionados del storage
      final pagosSeleccionados = await _seleccionStorage.cargar();
      if (esDeOtraSesion(generacion)) {
        return;
      }

      if (pagosSeleccionados.isEmpty) {
        emit(
          state.copyWith(isLoading: false, pagosSeleccionados: {}, alumnos: []),
        );
        return;
      }

      // Obtener datos de alumnos desde el servidor, acotados al emisor de este
      // carrito: un carrito nunca mezcla emisores, porque sería una sola
      // transacción hacia dos cuentas bancarias distintas.
      final result = await _edoCtaUseCases.getEstadosDeCuenta.run(
        emisorFiscalId: emisorFiscalId,
      );
      if (esDeOtraSesion(generacion)) {
        return;
      }

      if (result is Success) {
        final List<Alumno> alumnos = (result as Success).data.alumnos;

        // Lo guardado puede llevar cargos que ya se pagaron o que quedaron en
        // «Solo caja»: salen del carrito, también en disco, y se avisa.
        final vigentes = _depurar(pagosSeleccionados, alumnos);
        final bool salioAlguno =
            contarSeleccion(vigentes) != contarSeleccion(pagosSeleccionados);
        if (salioAlguno) {
          await _seleccionStorage.guardar(vigentes);
          if (esDeOtraSesion(generacion)) {
            return;
          }
        }

        final estadoCargado = state.copyWith(
          isLoading: false,
          alumnos: alumnos,
          pagosSeleccionados: vigentes,
          avisoPrevio: salioAlguno
              ? const AvisoPrevioCobro(MotivoAvisoPrevio.cargosCambiaron)
              : null,
        );
        emit(estadoCargado);

        // Validación defensiva: si los pagos guardados en storage forman una
        // referencia que ya excede el límite, avisar al usuario para que la reduzca.
        if (!estadoCargado.referenciaValida) {
          AppLogger.warning(
            'Referencia excede límite al cargar carrito — "${estadoCargado.referenciaPago}" '
            '(${estadoCargado.longitudReferencia}/${estadoCargado.maxLongitudReferencia} chars)',
            tag: 'Carrito',
          );
          emit(
            estadoCargado.copyWith(
              errorMessage: AppStrings.carritoReferenciaExcede,
            ),
          );
        }
      } else {
        final mensaje = (result as Error).msg;
        emit(
          state.copyWith(
            isLoading: false,
            errorMessage: mensaje,
            errorDeCarga: mensaje,
          ),
        );
      }
    } catch (e) {
      if (esDeOtraSesion(generacion)) {
        return;
      }
      AppLogger.error(
        'Error inesperado cargando el carrito',
        error: e,
        tag: 'Carrito',
      );
      final mensaje = mensajeErrorRed(e);
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: mensaje,
          errorDeCarga: mensaje,
        ),
      );
    } finally {
      if (!esDeOtraSesion(generacion)) {
        terminarCargaVisible();
      }
    }
  }

  /// [depurarSeleccion] con la regla de orden de este emisor.
  Map<int, Map<int, List<int>>> _depurar(
    Map<int, Map<int, List<int>>> seleccion,
    List<Alumno> alumnos,
  ) => depurarSeleccion(
    seleccion,
    alumnos,
    exigeOrdenAscendente: ConfiguracionAdquira.para(
      emisorFiscalId,
    ).politica.exigeOrdenAscendente,
  );

  /// `true` si ahora mismo se pueden cambiar los cargos por debajo del tutor:
  /// carrito abierto, sin cobro en marcha y sin un error a medio leer.
  bool get _sePuedeActualizar =>
      _abierto &&
      !state.isProcesandoPago &&
      state.pagoData == null &&
      state.errorMessage == null;

  /// Relee los cargos con el carrito abierto. Ver [CarritoSincronizarEvent].
  ///
  /// Con un cobro en marcha no hace nada, ni al pedir ni al recibir: la revisión
  /// previa ya lee la lista, y al salir del pago el sincronizador vuelve a avisar.
  Future<void> _onSincronizar(
    CarritoSincronizarEvent event,
    Emitter<CarritoState> emit,
  ) => releer(
    hayDatos: _sePuedeActualizar && state.cantidadPagos > 0,
    pedir: () =>
        _edoCtaUseCases.getEstadosDeCuenta.run(emisorFiscalId: emisorFiscalId),
    alRecibir: (data) async {
      if (_sePuedeActualizar) {
        await _aplicarCambios(data.alumnos, emit);
      }
    },
  );

  /// Pone los [alumnos] recién leídos, saca del carrito lo que ya no se pueda
  /// pagar y avisa si salió algo o si cambió el total.
  Future<void> _aplicarCambios(
    List<Alumno> alumnos,
    Emitter<CarritoState> emit,
  ) async {
    final CarritoState antes = state;
    final vigentes = _depurar(antes.pagosSeleccionados, alumnos);
    final CarritoState nuevo = antes.copyWith(
      alumnos: alumnos,
      pagosSeleccionados: vigentes,
    );

    final bool salioAlguno =
        contarSeleccion(vigentes) !=
            contarSeleccion(antes.pagosSeleccionados) ||
        nuevo.cantidadPagos != antes.cantidadPagos;
    AvisoPrevioCobro? aviso;
    if (salioAlguno) {
      aviso = const AvisoPrevioCobro(MotivoAvisoPrevio.cargosCambiaron);
    } else if (_enCentavos(antes.totalAPagar) !=
        _enCentavos(nuevo.totalAPagar)) {
      aviso = AvisoPrevioCobro(
        MotivoAvisoPrevio.importeActualizado,
        totalAnterior: antes.totalAPagar,
        totalNuevo: nuevo.totalAPagar,
      );
    }

    // Si ya hay un aviso en pantalla, este lo sustituye en el mismo diálogo, que
    // si no se quedaría con el total viejo. Salvo que aquel diga que salieron
    // cargos: es lo más importante y un cambio de importe no lo tapa.
    final bool seConserva =
        !salioAlguno &&
        antes.avisoPrevio?.motivo == MotivoAvisoPrevio.cargosCambiaron;
    emit(seConserva ? nuevo : nuevo.copyWith(avisoPrevio: aviso));
    if (salioAlguno) {
      await _seleccionStorage.guardar(vigentes);
    }
  }

  /// Para comparar importes: dos sumas de `double` iguales pueden diferir en el
  /// último decimal.
  int _enCentavos(double importe) => (importe * 100).round();

  @override
  void repetirRelectura() {
    if (!isClosed) {
      add(const CarritoSincronizarEvent());
    }
  }

  /// El diálogo del aviso se cerró. Ver [CarritoAvisoAtendidoEvent].
  void _onAvisoAtendido(
    CarritoAvisoAtendidoEvent event,
    Emitter<CarritoState> emit,
  ) {
    if (state.avisoPrevio != null) {
      emit(state.copyWith(clearAvisoPrevio: true));
    }
  }

  /// Maneja el evento de quitar un pago del carrito.
  ///
  /// Solo toca el ciclo al que pertenece el pago: la selección del resto de
  /// ciclos queda intacta.
  Future<void> _onQuitarPago(
    CarritoQuitarPagoEvent event,
    Emitter<CarritoState> emit,
  ) async {
    // Con un cobro preparándose el carrito no se toca: se cobraría algo
    // distinto de lo que se ve.
    if (state.isProcesandoPago) {
      return;
    }

    final cicloId = _cicloDelPago(event.alumnoId, event.pagoId);
    if (cicloId == null) {
      return;
    }

    final nuevosPagos = <int, Map<int, List<int>>>{};
    state.pagosSeleccionados.forEach((ciclo, alumnos) {
      nuevosPagos[ciclo] = Map<int, List<int>>.from(alumnos);
    });

    final alumnosDelCiclo = nuevosPagos[cicloId];
    if (alumnosDelCiclo != null &&
        alumnosDelCiclo.containsKey(event.alumnoId)) {
      final pagosAlumno = List<int>.from(alumnosDelCiclo[event.alumnoId]!);
      pagosAlumno.remove(event.pagoId);

      if (pagosAlumno.isEmpty) {
        alumnosDelCiclo.remove(event.alumnoId);
      } else {
        alumnosDelCiclo[event.alumnoId] = pagosAlumno;
      }

      if (alumnosDelCiclo.isEmpty) {
        nuevosPagos.remove(cicloId);
      }
    }

    emit(state.copyWith(pagosSeleccionados: nuevosPagos));
    await _seleccionStorage.guardar(nuevosPagos);
  }

  /// Busca el ciclo al que pertenece un pago dentro de los alumnos cargados.
  ///
  /// Devuelve `null` si el pago no está en los datos actuales, en cuyo caso no
  /// hay nada que quitar.
  int? _cicloDelPago(int alumnoId, int pagoId) {
    for (final alumno in state.alumnos ?? const []) {
      if (alumno.alumnoId != alumnoId) {
        continue;
      }
      for (final pago in alumno.estadoDeCuenta) {
        if (pago.id == pagoId) {
          return pago.cicloId;
        }
      }
    }
    return null;
  }

  /// Maneja el evento de limpiar el carrito.
  Future<void> _onLimpiar(
    CarritoLimpiarEvent event,
    Emitter<CarritoState> emit,
  ) async {
    if (state.isProcesandoPago) {
      return;
    }
    emit(state.copyWith(pagosSeleccionados: {}));
    await _seleccionStorage.guardar({});
  }

  /// Maneja el evento de iniciar el pago.
  Future<void> _onPagar(
    CarritoPagarEvent event,
    Emitter<CarritoState> emit,
  ) async {
    // El botón ya se deshabilita; esto cubre dos toques en el mismo fotograma.
    if (state.isProcesandoPago) {
      return;
    }
    if (state.cantidadPagos == 0) {
      emit(state.copyWith(errorMessage: AppStrings.carritoSinPagos));
      return;
    }

    // Validar que la referencia no exceda el límite de Adquira México.
    // Esto protege contra datos cargados desde versiones anteriores de la app
    // y como segunda barrera ante la validación en EdoCta.
    if (!state.referenciaValida) {
      AppLogger.warning(
        'Referencia excede límite al intentar pagar — "${state.referenciaPago}" '
        '(${state.longitudReferencia}/${state.maxLongitudReferencia} chars)',
        tag: 'Carrito',
      );
      emit(state.copyWith(errorMessage: AppStrings.carritoReferenciaExcede));
      return;
    }

    // Ver [CarritoAbandonarCobroEvent] y [GeneracionDeSesion].
    final int cobro = ++_cobroEnCurso;
    final int generacion = generacionDeSesion;
    bool yaNoSeEspera() => cobro != _cobroEnCurso || esDeOtraSesion(generacion);

    emit(state.copyWith(isProcesandoPago: true, clearError: true));

    try {
      // Obtener datos de autenticación
      final authResponse = await _authUseCases.getUserSession.run();
      if (yaNoSeEspera()) {
        return;
      }

      if (authResponse == null) {
        emit(
          state.copyWith(
            isProcesandoPago: false,
            errorMessage: AppStrings.errorSesionInvalida,
          ),
        );
        return;
      }

      // Cada carrito cobra por el contrato de su emisor fiscal. El importe, la
      // referencia y los renglones que se ven ya vienen acotados a él.
      final ConfiguracionAdquira configuracion = ConfiguracionAdquira.para(
        emisorFiscalId,
      );

      if (!ConfiguracionAdquira.conoce(emisorFiscalId)) {
        AppLogger.warning(
          'Emisor fiscal $emisorFiscalId desconocido en esta versión: se cobra '
          'con ${configuracion.descripcion}',
          tag: 'Carrito',
        );
      }

      // Cada pasarela consigue la URL del WebView a su manera. A partir de que
      // esa URL existe, la pantalla de pago es idéntica para las dos.
      switch (configuracion.pasarela) {
        case PasarelaPago.adquira:
          final alumnos = await _revisarAntesDeCobrar(emit, yaNoSeEspera);
          if (alumnos != null) {
            _cobrarPorAdquira(configuracion, authResponse, alumnos, emit);
          }
        case PasarelaPago.openpay:
          // Sin revisión previa: `crear-cargo` ya valida en el servidor.
          await _cobrarPorOpenpay(
            configuracion,
            authResponse,
            emit,
            yaNoSeEspera,
          );
      }
    } catch (e) {
      if (yaNoSeEspera()) {
        return;
      }
      AppLogger.error('Error al iniciar el pago', error: e, tag: 'Carrito');
      emit(
        state.copyWith(
          isProcesandoPago: false,
          errorMessage: mensajeErrorRed(e),
        ),
      );
    }
  }

  /// Vuelve a pedir el estado de cuenta y comprueba que **todo** lo elegido se
  /// pueda pagar todavía y cueste lo mismo.
  ///
  /// Adquira cobra sin preguntarle a nuestro servidor, así que este es el único
  /// sitio donde se puede frenar un cargo que el cajero bloqueó o cobró mientras
  /// la lista estaba abierta.
  ///
  /// Devuelve los alumnos recién recibidos si se puede cobrar. Si no, devuelve
  /// `null` y ya dejó en el estado el aviso que toca —o nada, si nadie espera—.
  Future<List<Alumno>?> _revisarAntesDeCobrar(
    Emitter<CarritoState> emit,
    bool Function() yaNoSeEspera,
  ) async {
    final result = await _edoCtaUseCases.getEstadosDeCuenta.run(
      emisorFiscalId: emisorFiscalId,
    );
    if (yaNoSeEspera()) {
      return null;
    }

    if (result is! Success<EstadosDeCuentaResponse>) {
      AppLogger.warning(
        'No se pudo revisar la lista: no se abre Adquira',
        tag: 'Carrito',
      );
      emit(
        state.copyWith(
          isProcesandoPago: false,
          avisoPrevio: AvisoPrevioCobro(
            MotivoAvisoPrevio.sinVerificar,
            detalle: result is Error<EstadosDeCuentaResponse> ? result.msg : '',
          ),
        ),
      );
      return null;
    }

    final List<Alumno> alumnos = result.data.alumnos;
    final vigentes = _depurar(state.pagosSeleccionados, alumnos);
    final revisado = state.copyWith(
      alumnos: alumnos,
      pagosSeleccionados: vigentes,
    );

    // Se compara también lo que el carrito cobraría de verdad: un cargo que
    // cambió de emisor sigue en la selección, pero ya no entra en este cobro.
    if (contarSeleccion(vigentes) !=
            contarSeleccion(state.pagosSeleccionados) ||
        revisado.cantidadPagos != state.cantidadPagos) {
      AppLogger.warning(
        'Hay cargos que ya no se pueden pagar: no se abre Adquira',
        tag: 'Carrito',
      );
      await _seleccionStorage.guardar(vigentes);
      if (yaNoSeEspera()) {
        return null;
      }
      emit(
        revisado.copyWith(
          isProcesandoPago: false,
          avisoPrevio: const AvisoPrevioCobro(
            MotivoAvisoPrevio.cargosCambiaron,
          ),
        ),
      );
      return null;
    }

    final double anterior = state.totalAPagar;
    final double nuevo = revisado.totalAPagar;
    if (_enCentavos(anterior) != _enCentavos(nuevo)) {
      emit(
        revisado.copyWith(
          isProcesandoPago: false,
          avisoPrevio: AvisoPrevioCobro(
            MotivoAvisoPrevio.importeCambio,
            totalAnterior: anterior,
            totalNuevo: nuevo,
          ),
        ),
      );
      return null;
    }

    return alumnos;
  }

  /// Cobro por Adquira.
  ///
  /// La app arma el formulario con los parámetros del contrato y el WebView le
  /// hace un POST al endpoint del comercio. Lo usa el emisor fiscal 1 ("Pagos
  /// Pendientes"). Los importes salen de [alumnos], lo que acaba de devolver
  /// [_revisarAntesDeCobrar].
  void _cobrarPorAdquira(
    ConfiguracionAdquira configuracion,
    AuthResponse authResponse,
    List<Alumno> alumnos,
    Emitter<CarritoState> emit,
  ) {
    if (configuracion.esProvisional) {
      AppLogger.warning(
        'CONFIGURACIÓN PROVISIONAL — ${configuracion.descripcion} está usando '
        'los datos de otro contrato (idexpress ${configuracion.idExpress}): '
        'el cobro entra en la cuenta bancaria equivocada',
        tag: 'Carrito',
      );
    }

    final CarritoState revisado = state.copyWith(alumnos: alumnos);
    final pagoRequest = PagoRequest(
      token: authResponse.accessToken,
      userId: authResponse.user.id,
      importe: revisado.totalAPagar,
      urlRetorno: Endpoints.pagoUrlRetorno,
      referencia: revisado.referenciaPago,
      emisorFiscalId: emisorFiscalId,
      idExpress: configuracion.idExpress,
      financiamiento: configuracion.financiamiento,
      moneda: configuracion.moneda,
      tipo: configuracion.tipo,
      tipoPago: configuracion.tipoPago,
      plazos: configuracion.plazos,
      mediosPago: configuracion.mediosPago,
    );

    AppLogger.debug(
      'Pago — ref: ${pagoRequest.referencia} | importe: ${pagoRequest.importe} '
      '| userId: ${pagoRequest.userId} | ${configuracion.descripcion}',
      tag: 'Carrito',
    );

    emit(
      revisado.copyWith(
        isProcesandoPago: false,
        pagoData: {
          'url': configuracion.endpoint,
          'params': pagoRequest.toMap(),
          'token': pagoRequest.token,
        },
      ),
    );
  }

  /// Cobro por OpenPay — «Otros pagos», emisor fiscal 2.
  ///
  /// Le pide al backend la URL del formulario alojado de OpenPay y la deja en
  /// `pagoData` para que el WebView la abra. Tres diferencias con Adquira, y
  /// las tres son deliberadas:
  ///
  /// 1. **Hay una petición HTTP antes de navegar.** Con Adquira la URL es
  ///    constante y se conoce sin preguntar; aquí el cobro se crea en OpenPay
  ///    y hasta que no responde no hay a dónde ir. Por eso esto puede fallar
  ///    antes de que el usuario vea nada, y el error se enseña en el carrito.
  /// 2. **`params` va vacío.** Es la señal de que el WebView debe cargar con
  ///    un GET: la URL de OpenPay ya lleva dentro el identificador del cobro y
  ///    no hay formulario que enviar.
  /// 3. **No se manda el importe.** El backend lo calcula de los cargos que
  ///    nombra la referencia. `state.totalAPagar` solo se registra en el log
  ///    para poder contrastarlo; si no coincidieran, manda el del servidor.
  Future<void> _cobrarPorOpenpay(
    ConfiguracionAdquira configuracion,
    AuthResponse authResponse,
    Emitter<CarritoState> emit,
    bool Function() yaNoSeEspera,
  ) async {
    final String referencia = state.referenciaPago;

    AppLogger.debug(
      'Cobro por OpenPay — ref: $referencia | total en pantalla: '
      '${state.totalAPagar} | userId: ${authResponse.user.id} | '
      '${configuracion.descripcion}',
      tag: 'Carrito',
    );

    final resultado = await _openpayService.crearCargo(referencia);

    // El evento pudo cerrarse mientras esperábamos —el usuario salió del
    // carrito, o se cerró la sesión—. Emitir aquí reventaría.
    if (emit.isDone || yaNoSeEspera()) {
      AppLogger.warning(
        'El carrito se cerró antes de recibir la URL de OpenPay — '
        'ref $referencia',
        tag: 'Carrito',
      );
      return;
    }

    if (resultado is! Success<OpenpayCheckout>) {
      final String mensaje = resultado is Error<OpenpayCheckout>
          ? resultado.msg
          : AppStrings.openpayNoSePudoIniciar;

      emit(
        state.copyWith(
          isProcesandoPago: false,
          errorMessage: mensaje,
          // El carrito decide qué hacer al cerrar el diálogo: login (401),
          // recargar los cargos (422) o nada.
          motivoFallo: resultado is ErrorCobroOpenpay
              ? resultado.motivo
              : MotivoFalloCobro.otro,
        ),
      );
      return;
    }

    final OpenpayCheckout checkout = resultado.data;

    emit(
      state.copyWith(
        isProcesandoPago: false,
        pagoData: {
          'url': checkout.url,
          // Vacío = cargar con GET. Ver `PagoWebViewPage._cargarPagina`.
          'params': const <String, String>{},
          // Viaja para no cambiar la forma de `pagoData`, pero el WebView NO
          // se lo manda a OpenPay: sería filtrarle la sesión del tutor a un
          // tercero. Ver `PagoWebViewPage._cargarPagina`.
          'token': authResponse.accessToken,
          // Para preguntar en qué quedó el cobro si el tutor cierra el
          // WebView sin que llegue el retorno. Ver `PagoWebViewArgs.orderId`.
          'orderId': checkout.orderId,
        },
      ),
    );
  }

  /// Maneja el evento de pago exitoso.
  Future<void> _onPagoExitoso(
    CarritoPagoExitosoEvent event,
    Emitter<CarritoState> emit,
  ) async {
    // Limpiar el carrito del storage
    await _seleccionStorage.guardar({});

    emit(
      state.copyWith(
        pagosSeleccionados: {},
        pagoExitoso: true,
        mensajeExito: AppStrings.pagoRealizadoConExito,
        clearPagoData: true,
      ),
    );
  }

  /// Maneja el evento de pago fallido.
  void _onPagoFallido(
    CarritoPagoFallidoEvent event,
    Emitter<CarritoState> emit,
  ) {
    emit(state.copyWith(errorMessage: event.mensaje, clearPagoData: true));
  }

  /// Maneja el evento de cancelar pago (limpiar estado de URL).
  void _onCancelarPago(
    CarritoCancelarPagoEvent event,
    Emitter<CarritoState> emit,
  ) {
    emit(state.copyWith(clearPagoData: true, clearError: true));
  }

  /// Devuelve el carrito a su estado inicial al cerrar sesión, conservando su
  /// emisor. Estado nuevo y no `copyWith`, que nunca vacía `alumnos`.
  ///
  /// Con el estado inicial no hay `errorMessage` ni `pagoData`, así que el
  /// listener de la pantalla no abre diálogos ni navega si sigue montada.
  void _onLimpiarSesion(
    CarritoLimpiarSesionEvent event,
    Emitter<CarritoState> emit,
  ) {
    invalidarGeneracion();
    reiniciarRelectura();
    _abierto = false;
    emit(CarritoState(emisorFiscalActivo: emisorFiscalId));
  }
}
