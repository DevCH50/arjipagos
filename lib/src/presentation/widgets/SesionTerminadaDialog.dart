import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:flutter/material.dart';

/// Aviso de que el servidor dio por terminada la sesión (token revocado).
///
/// Lo abre `SesionObserver` **ya en el login**, después del cierre de sesión
/// completo: el tutor lee por qué está ahí y entra de nuevo. Un solo botón,
/// porque no hay nada que decidir.
class SesionTerminadaDialog extends StatelessWidget {
  const SesionTerminadaDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: Icon(
        Icons.lock_outline,
        color: Theme.of(context).colorScheme.primary,
        size: 48,
      ),
      title: const Text(AppStrings.sesionTerminadaTitulo),
      content: const Text(AppStrings.sesionTerminadaMensaje),
      actions: [
        FilledButton(
          // El contexto del propio diálogo: es el que sabe cerrarlo.
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.accept),
        ),
      ],
    );
  }
}
