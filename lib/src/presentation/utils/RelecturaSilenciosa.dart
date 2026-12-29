import 'dart:async';

import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/utils/GeneracionDeSesion.dart';

/// Vuelve a pedir los cargos **sin que se note**, para los BLoC que los enseñan.
///
/// La usan `EdoCtaListBloc`, `EdoCtaPagadosBloc` y `CarritoBloc` cuando el
/// colegio cambia algo (ver `SincronizadorDeCargos`). Aquí viven las reglas
/// comunes, que son de orden entre peticiones:
///
/// - **Una lectura a la vez.** Si llega otra señal mientras se lee —o mientras
///   la pantalla carga—, esa lectura pudo salir antes del cambio: se repite
///   **una** vez al terminar.
/// - **Gana la carga visible.** Si el usuario recarga mientras tanto, la
///   respuesta silenciosa se tira: es más vieja.
/// - **Un fallo no se enseña.** La lista sigue montada debajo del carrito y del
///   WebView; un diálogo de error saldría encima del pago.
/// - Tras cerrar sesión no se pinta nada: ver [GeneracionDeSesion].
mixin RelecturaSilenciosa on GeneracionDeSesion {
  /// Cargas visibles en marcha. Puede haber más de una a la vez.
  int _cargasVisibles = 0;

  /// Sube con cada carga visible: delata las respuestas silenciosas viejas.
  int _ordenDeCarga = 0;

  bool _releyendo = false;
  bool _repetir = false;

  /// Vuelve a encolar el evento de sincronizar del BLoC.
  void repetirRelectura();

  /// La llama la carga normal al empezar, antes de su primer `await`.
  void empezarCargaVisible() {
    _cargasVisibles++;
    _ordenDeCarga++;
  }

  /// La llama la carga normal al terminar, haya ido bien o mal, salvo que se
  /// cerrara la sesión mientras tanto.
  void terminarCargaVisible() {
    _cargasVisibles--;
    _repetirSiHaceFalta();
  }

  /// La llama el limpiado de sesión, después de `invalidarGeneracion()`.
  void reiniciarRelectura() {
    _cargasVisibles = 0;
    _releyendo = false;
    _repetir = false;
  }

  /// Pide los cargos y se los pasa a [alRecibir], si siguen haciendo falta.
  ///
  /// Con [hayDatos] en `false` no hace nada: la pantalla nunca cargó y lo hará
  /// ella al abrirse.
  Future<void> releer({
    required bool hayDatos,
    required Future<Resource<EstadosDeCuentaResponse>> Function() pedir,
    required FutureOr<void> Function(EstadosDeCuentaResponse data) alRecibir,
  }) async {
    if (_releyendo || _cargasVisibles > 0) {
      _repetir = true;
      return;
    }
    if (!hayDatos) {
      return;
    }

    final int generacion = generacionDeSesion;
    final int orden = _ordenDeCarga;
    _releyendo = true;
    try {
      final Resource<EstadosDeCuentaResponse> resultado = await pedir();
      if (esDeOtraSesion(generacion) || orden != _ordenDeCarga) {
        return;
      }
      if (resultado is Success<EstadosDeCuentaResponse>) {
        await alRecibir(resultado.data);
      } else {
        AppLogger.warning(
          'No se pudieron releer los cargos: se queda lo que había',
          tag: 'Sincronizar',
        );
      }
    } catch (e) {
      AppLogger.warning('Fallo al releer los cargos: $e', tag: 'Sincronizar');
    } finally {
      if (!esDeOtraSesion(generacion)) {
        _releyendo = false;
        _repetirSiHaceFalta();
      }
    }
  }

  void _repetirSiHaceFalta() {
    if (_repetir && !_releyendo && _cargasVisibles == 0) {
      _repetir = false;
      repetirRelectura();
    }
  }
}
