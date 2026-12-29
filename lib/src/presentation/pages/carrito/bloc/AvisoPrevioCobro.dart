import 'package:equatable/equatable.dart';

/// Por qué la revisión previa al cobro no dejó abrir la pasarela.
enum MotivoAvisoPrevio {
  /// Algún cargo ya no llega o quedó en «Solo caja»: se sacó del carrito.
  cargosCambiaron,

  /// Los cargos siguen ahí, pero suman otra cantidad.
  importeCambio,

  /// Lo mismo, pero el cambio llegó con el carrito abierto y nadie estaba
  /// pagando: solo se informa, sin ofrecer «Continuar» con un cobro.
  importeActualizado,

  /// No se pudo consultar al servidor: sin red, tiempo agotado, error.
  sinVerificar,
}

/// Aviso de la revisión que hace el carrito **antes de abrir Adquira**.
///
/// La app manda al tutor directo a Adquira, sin pasar por nuestro servidor: con
/// una lista vieja cobraría de verdad un cargo que el cajero acaba de bloquear
/// o de cobrar. Por eso se vuelve a pedir, y si algo no cuadra se avisa con
/// esto en vez de abrir la pasarela (encargo del 2026-12-19).
///
/// No reutiliza `errorMessage` porque cada motivo lleva sus propios botones.
class AvisoPrevioCobro extends Equatable {
  const AvisoPrevioCobro(
    this.motivo, {
    this.totalAnterior = 0,
    this.totalNuevo = 0,
    this.detalle = '',
  });

  final MotivoAvisoPrevio motivo;

  /// Totales antes y después. Solo con [MotivoAvisoPrevio.importeCambio] e
  /// [MotivoAvisoPrevio.importeActualizado].
  final double totalAnterior;
  final double totalNuevo;

  /// Mensaje legible del fallo. Solo con [MotivoAvisoPrevio.sinVerificar].
  final String detalle;

  @override
  List<Object?> get props => [motivo, totalAnterior, totalNuevo, detalle];
}
