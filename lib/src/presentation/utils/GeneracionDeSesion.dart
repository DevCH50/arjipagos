/// Generación de sesión: descarta las respuestas que llegan tarde a un BLoC
/// que ya se vació al cerrar sesión.
///
/// **El problema.** Los BLoCs de datos viven en la raíz y sobreviven al cierre
/// de sesión; `cerrarSesionCompleta` los devuelve a su estado inicial. Pero los
/// manejadores de `flutter_bloc` corren **a la vez** (no hay transformer), así
/// que una carga que estaba esperando al servidor sigue viva después del
/// limpiado. Cuando por fin vuelve, hace `emit(state.copyWith(familia: …))`
/// sobre el estado ya vacío y **vuelve a pintar los datos del usuario que se
/// fue**. Los `copyWith` de estos estados nunca vacían un campo, así que ese
/// dato viejo se queda hasta la siguiente recarga, o para siempre si falla.
///
/// **La solución.** Un contador por BLoC. El limpiado lo incrementa
/// ([invalidarGeneracion]); cada carga anota el valor al empezar y, después de
/// cada `await`, pregunta [esDeOtraSesion] antes de emitir. Si cambió, se calla.
///
/// Cuesta una comparación de enteros por respuesta: no añade peticiones, ni
/// esperas, ni memoria que crezca. No sustituye a emitir el estado inicial
/// entero en el limpiado; lo complementa.
mixin GeneracionDeSesion {
  int _generacion = 0;

  /// Valor actual. Una carga lo anota al empezar, antes de su primer `await`.
  int get generacionDeSesion => _generacion;

  /// Lo llama el manejador del limpiado de sesión, antes de emitir el estado
  /// inicial. Desde ese momento, toda carga anterior queda descartada.
  void invalidarGeneracion() => _generacion++;

  /// `true` si la carga que anotó [generacion] empezó con otra sesión y su
  /// respuesta ya no debe pintarse.
  bool esDeOtraSesion(int generacion) => generacion != _generacion;
}
