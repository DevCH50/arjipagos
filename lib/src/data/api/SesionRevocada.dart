import 'dart:async';

import 'package:arjipagos/src/core/utils/app_logger.dart';

/// Aviso de que el servidor ya no acepta el token de la sesión.
///
/// **Desde el 2026-12-04 el servidor revoca tokens**: al cambiar la contraseña
/// de un tutor (desde la web o desde otro teléfono) y al darlo de baja
/// (`UserObserver` en ArjiApp). A partir de ahí, cada petición con ese token
/// recibe el `401` de Sanctum. Antes de esto la app enseñaba «Error al cargar»
/// con Reintentar en cada pantalla y el tutor se quedaba atascado dentro de una
/// sesión que ya no existía.
///
/// Los servicios llaman a [revisar] con cada respuesta de una petición que lleva
/// `Bearer`; si es un `401`, se publica **el token con que se hizo** en
/// [tokensRevocados]. Quien decide qué hacer es `SesionObserver`: comprueba que
/// ese token sea el de la sesión guardada —una respuesta tardía de una sesión
/// anterior no echa a nadie— y cierra la sesión completa con un aviso.
///
/// **Por qué un `401` basta.** En este backend el `401` solo lo emite el
/// middleware `auth:sanctum` («Unauthenticated.»): ningún controlador lo usa
/// para otra cosa. Un `403` (pedir datos ajenos) **no** es una sesión revocada.
///
/// **Quién no avisa, a propósito** (lo vigila
/// `test/unit/sesion_revocada_servicios_test.dart`):
/// - `OpenpayService`: el cobro ya trata su `401` (cierre de sesión con su propio
///   diálogo, ver `actuarTrasFalloCobro`); avisar aquí sacaría dos diálogos.
/// - `FcmService.eliminarToken`: se llama **durante** el cierre de sesión, con
///   la sesión aún guardada; avisar lanzaría un segundo cierre encima del primero.
///
/// Es una instancia global, como `rutaActualObserver`, porque los servicios se
/// construyen sin dependencias y el aviso tiene que llegar a un widget que vive
/// en el `builder` del `MaterialApp`.
class SesionRevocada {
  /// Broadcast: puede no haber nadie escuchando (en los tests de servicios) y
  /// entonces el aviso simplemente se pierde, que es lo correcto.
  final StreamController<String> _tokens = StreamController<String>.broadcast();

  /// Tokens que el servidor rechazó con `401`.
  Stream<String> get tokensRevocados => _tokens.stream;

  /// Publica [token] si [codigoHttp] es `401`. Cualquier otro código, o un token
  /// vacío, no hace nada.
  void revisar(int codigoHttp, String? token) {
    if (codigoHttp != 401 || token == null || token.isEmpty) {
      return;
    }
    AppLogger.warning(
      'El servidor rechazó el token de la sesión (401)',
      tag: 'Auth',
    );
    _tokens.add(token);
  }
}

/// La instancia que usan los servicios y `SesionObserver`.
final SesionRevocada sesionRevocada = SesionRevocada();
