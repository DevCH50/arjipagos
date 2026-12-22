import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:flutter/material.dart';

/// Línea que explica, dentro del renglón, por qué un cargo «Solo caja» lleva
/// candado.
///
/// Va siempre a la vista y no solo al tocar: el candado también lo usan los
/// pagos que esperan a los anteriores, y sin texto el tutor creería que basta
/// con pagar el mes previo.
class AvisoPagoEnEscuela extends StatelessWidget {
  const AvisoPagoEnEscuela({super.key, required this.sobreVencido});

  /// `true` si el renglón va tintado de vencido: cambia el color del texto para
  /// conservar el contraste en los dos temas.
  final bool sobreVencido;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Text(
      AppStrings.edoCtaPagoEnEscuela,
      style: theme.textTheme.bodySmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: sobreVencido
            ? theme.colorScheme.onErrorContainer
            : theme.colorScheme.onSurface,
      ),
    );
  }
}
