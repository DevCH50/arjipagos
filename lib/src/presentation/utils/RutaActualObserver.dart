import 'dart:async';

import 'package:flutter/material.dart';

/// Observa qué ruta está arriba en el `Navigator` raíz.
///
/// ## Para qué
///
/// El cerrojo biométrico necesita saber si el usuario está a media pasarela de
/// pago, para **no bloquear encima de una transacción en curso**. El caso real
/// es este: el banco manda un código por SMS, el usuario sale a la app de
/// mensajes a copiarlo, tarda más de la cuenta y vuelve. Si el cerrojo salta
/// ahí, se queda sin poder terminar de pagar.
///
/// ## Por qué así y no tocando `PagoWebViewPage`
///
/// La alternativa era que la propia página levantara una bandera en su
/// `initState` y la bajara en el `dispose`. Se descartó: `PagoWebViewPage` es
/// el flujo de dinero, el más delicado de la app, y **no se toca para añadirle
/// una responsabilidad que no es suya**. Un observador es aditivo, vive fuera
/// de esa pantalla y no puede romperla.
///
/// ## El pago en la pila
///
/// El diálogo de mantenimiento tampoco debe salir encima del pago, pero ahí no
/// basta con mirar la ruta de arriba: los diálogos que abre el WebView
/// ("¿cancelar el pago?", la consulta de estado de OpenPay) son rutas sin
/// nombre y la taparían. [pagoEnPila] dice si `pago_webview` sigue en algún
/// lugar de la pila, y avisa cuando cambia.
///
/// Se registra en `navigatorObservers` del `MaterialApp`.
class RutaActualObserver extends NavigatorObserver {
  /// Nombre de la ruta visible, o `null` si no se sabe.
  ///
  /// Las rutas sin nombre —los `MaterialPageRoute` que se empujan a mano, como
  /// el de Recuperar Contraseña— dejan esto en `null`. Es correcto: lo único
  /// que se consulta es si estamos en el WebView de pago, y esa sí es una ruta
  /// con nombre.
  String? get rutaActual => _rutaActual;
  String? _rutaActual;

  /// Ruta de la pasarela de pago, la única que suspende el cerrojo.
  static const String rutaPagoWebView = 'pago_webview';

  /// Si hay un pago en curso en pantalla.
  bool get hayPagoEnCurso => _rutaActual == rutaPagoWebView;

  /// `true` mientras `pago_webview` está en la pila, aunque tenga un diálogo
  /// encima. Lo escucha `ActualizacionObserver` para esperar a que termine.
  final ValueNotifier<bool> pagoEnPila = ValueNotifier<bool>(false);

  /// Cuántas rutas `pago_webview` hay en la pila. En la práctica 0 o 1.
  int _pagosEnPila = 0;

  /// Vuelve cuando `pago_webview` ya no está en la pila, o cuando se completa
  /// [cancelado] (quien espera se desmontó).
  ///
  /// Devuelve `true` si hubo que esperar y `false` si no había pago en curso.
  Future<bool> esperarFinDelPago({required Future<void> cancelado}) async {
    if (!pagoEnPila.value) {
      return false;
    }

    final Completer<void> fin = Completer<void>();
    void alCambiar() {
      if (!pagoEnPila.value && !fin.isCompleted) {
        fin.complete();
      }
    }

    pagoEnPila.addListener(alCambiar);
    try {
      await Future.any<void>([fin.future, cancelado]);
    } finally {
      pagoEnPila.removeListener(alCambiar);
    }
    return true;
  }

  /// Suma o resta una ruta de pago si [route] lo es, y publica el cambio.
  void _contarPago(Route<dynamic>? route, int delta) {
    if (route?.settings.name != rutaPagoWebView) {
      return;
    }
    _pagosEnPila += delta;
    // Nunca negativo, aunque llegara una baja sin su alta (una ruta restaurada
    // por Android antes de registrar el observador, por ejemplo).
    if (_pagosEnPila < 0) {
      _pagosEnPila = 0;
    }
    pagoEnPila.value = _pagosEnPila > 0;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _rutaActual = route.settings.name;
    _contarPago(route, 1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    // Al cerrar una ruta, la visible pasa a ser la de debajo.
    _rutaActual = previousRoute?.settings.name;
    _contarPago(route, -1);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _rutaActual = newRoute?.settings.name;
    _contarPago(oldRoute, -1);
    _contarPago(newRoute, 1);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _contarPago(route, -1);

    // `didRemove` se dispara una vez por cada ruta que retira un
    // `pushAndRemoveUntil`, incluidas las que ya no estaban arriba. Actualizar
    // siempre dejaría el nombre apuntando a una ruta enterrada; solo interesa
    // cuando la retirada es la que se estaba viendo.
    if (_rutaActual == route.settings.name) {
      _rutaActual = previousRoute?.settings.name;
    }
  }
}

/// Instancia única, compartida entre el `MaterialApp` y el cerrojo.
final RutaActualObserver rutaActualObserver = RutaActualObserver();
