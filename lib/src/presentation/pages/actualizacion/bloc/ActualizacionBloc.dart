import 'package:arjipagos/src/core/constants/app_durations.dart';
import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:arjipagos/src/data/dataSource/local/SharedPref.dart';
import 'package:arjipagos/src/domain/models/version/EstadoActualizacion.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionEvent.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionState.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// BLoC que decide si hay que obligar al usuario a actualizar la app.
///
/// Lo dispara `ActualizacionObserver` al primer frame y cada vez que la app
/// vuelve del segundo plano, y `LoginPage` al mostrarse. Esas revisiones son
/// las que atrapan el modo mantenimiento activado con la app ya abierta, o
/// tras cerrar sesión. El login, además, consulta por su cuenta antes de
/// entrar y publica aquí lo que encontró ([ActualizacionBloqueoDetectadoEvent]).
///
/// **Un fallo aquí nunca bloquea.** Si la consulta no llega, el veredicto es
/// [EstadoActualizacion.ninguna] y la app sigue como si nada: dejar fuera a un
/// usuario por un problema de red sería peor que permitirle usar una versión
/// vieja un rato más.
class ActualizacionBloc extends Bloc<ActualizacionEvent, ActualizacionState> {
  final VersionUseCases versionUseCases;
  final SharedPref sharedPref;

  /// Reloj inyectable: los tests necesitan mover el tiempo para comprobar el
  /// intervalo entre consultas sin esperar quince minutos reales.
  final DateTime Function() _ahora;

  /// Marca de tiempo (epoch en milisegundos) de la última consulta.
  static const String _claveUltimaRevision = 'ultima_revision_version';

  /// Marca de tiempo (epoch en milisegundos) del último aviso de versión
  /// sugerida que se mostró. Evita repetirlo en cada regreso a la app.
  static const String _claveUltimoAvisoSugerido = 'ultimo_aviso_sugerido';

  ActualizacionBloc(
    this.versionUseCases,
    this.sharedPref, {
    DateTime Function()? ahora,
  })  : _ahora = ahora ?? DateTime.now,
        super(ActualizacionState.initial()) {
    on<ActualizacionVerificarEvent>(_onVerificar);
    on<ActualizacionReintentarEvent>(_onReintentar);
    on<ActualizacionDialogoMostradoEvent>(_onDialogoMostrado);
    on<ActualizacionDialogoCerradoEvent>(_onDialogoCerrado);
    on<ActualizacionBloqueoDetectadoEvent>(_onBloqueoDetectado);
  }

  /// Comprueba la versión, respetando el intervalo mínimo entre consultas.
  Future<void> _onVerificar(
    ActualizacionVerificarEvent event,
    Emitter<ActualizacionState> emit,
  ) async {
    // Con el diálogo en pantalla no hay nada que recalcular: el usuario ya
    // está viendo el veredicto.
    if (state.dialogoAbierto) {
      return;
    }

    if (!event.forzar && !await _tocaRevisar()) {
      return;
    }

    await _consultar(emit);
  }

  /// Cierra el diálogo y vuelve a preguntar al servidor, en ese orden.
  ///
  /// Tiene que ser **un solo evento**. Mandar por separado un cierre y una
  /// comprobación es una carrera: `bloc` no garantiza el orden entre handlers
  /// de eventos distintos, así que la comprobación podía ejecutarse primero,
  /// encontrarse el diálogo todavía marcado como abierto y salirse sin
  /// consultar. Resultado: el aviso de mantenimiento desaparecía al pulsar
  /// "Reintentar" y no volvía nada. Visto en el Oppo el 2026-08-21.
  Future<void> _onReintentar(
    ActualizacionReintentarEvent event,
    Emitter<ActualizacionState> emit,
  ) async {
    emit(const ActualizacionState());

    await _consultar(emit);
  }

  /// Pregunta al servidor y publica el veredicto.
  ///
  /// Un fallo aquí no se le enseña al usuario: se queda en el log y la app
  /// sigue funcionando con normalidad.
  Future<void> _consultar(Emitter<ActualizacionState> emit) async {
    try {
      await _guardarMarcaDeRevision();

      var resultado = await versionUseCases.verificarActualizacion.run();

      // La sugerida se puede descartar con "Ahora no": no se vuelve a ofrecer
      // hasta que pase su propio intervalo, aunque se consulte más a menudo.
      if (resultado.estado == EstadoActualizacion.sugerida &&
          !await _pasoIntervalo(
            _claveUltimoAvisoSugerido,
            AppDurations.intervaloAvisoSugerido,
          )) {
        resultado = ResultadoActualizacion.sinCambios;
      }

      if (isClosed) {
        return;
      }

      emit(state.copyWith(resultado: resultado));
    } catch (e) {
      AppLogger.error('Error verificando la actualización: $e', tag: 'Version');
    }
  }

  /// La pantalla ya mostró el diálogo.
  ///
  /// Si es un aviso sugerido, se anota la hora para no repetirlo antes de
  /// [AppDurations.intervaloAvisoSugerido].
  Future<void> _onDialogoMostrado(
    ActualizacionDialogoMostradoEvent event,
    Emitter<ActualizacionState> emit,
  ) async {
    emit(state.copyWith(dialogoAbierto: true));

    if (state.resultado.estado == EstadoActualizacion.sugerida) {
      await _guardarMarca(_claveUltimoAvisoSugerido);
    }
  }

  /// Publica un bloqueo que ya consultó el login.
  ///
  /// Con el diálogo en pantalla no se hace nada: el usuario ya está bloqueado.
  void _onBloqueoDetectado(
    ActualizacionBloqueoDetectadoEvent event,
    Emitter<ActualizacionState> emit,
  ) {
    if (state.dialogoAbierto || !event.resultado.bloquea) {
      return;
    }
    emit(ActualizacionState(resultado: event.resultado));
  }

  /// El usuario cerró un aviso descartable: se vuelve al estado neutro para no
  /// reabrirlo en la siguiente reconstrucción.
  void _onDialogoCerrado(
    ActualizacionDialogoCerradoEvent event,
    Emitter<ActualizacionState> emit,
  ) {
    emit(const ActualizacionState());
  }

  /// `true` si ya pasó el intervalo mínimo desde la última consulta.
  Future<bool> _tocaRevisar() => _pasoIntervalo(
        _claveUltimaRevision,
        AppDurations.intervaloRevisionMantenimiento,
      );

  /// `true` si desde la marca guardada en [clave] pasó al menos [intervalo].
  ///
  /// Si la preferencia no se puede leer se devuelve `true`: ante la duda, se
  /// prefiere consultar (o avisar) de más antes que dejar de hacerlo.
  Future<bool> _pasoIntervalo(String clave, Duration intervalo) async {
    try {
      final dynamic guardado = await sharedPref.read(clave);

      if (guardado is! int) {
        return true;
      }

      final transcurrido = _ahora().millisecondsSinceEpoch - guardado;

      // Un valor futuro solo puede venir de que el usuario movió el reloj del
      // dispositivo; se trata como si nunca se hubiera revisado.
      if (transcurrido < 0) {
        return true;
      }

      return transcurrido >= intervalo.inMilliseconds;
    } catch (e) {
      AppLogger.warning(
        'No se pudo leer la marca $clave: $e',
        tag: 'Version',
      );
      return true;
    }
  }

  /// Anota que se acaba de consultar.
  ///
  /// Se guarda **antes** de saber el resultado, y también cuando la consulta
  /// falla: si el servidor está caído, no tiene sentido reintentar en cada
  /// regreso del segundo plano.
  Future<void> _guardarMarcaDeRevision() => _guardarMarca(_claveUltimaRevision);

  /// Guarda la hora actual en [clave]. Un fallo solo se anota en el log.
  Future<void> _guardarMarca(String clave) async {
    try {
      await sharedPref.save(clave, _ahora().millisecondsSinceEpoch);
    } catch (e) {
      AppLogger.warning(
        'No se pudo guardar la marca $clave: $e',
        tag: 'Version',
      );
    }
  }
}
