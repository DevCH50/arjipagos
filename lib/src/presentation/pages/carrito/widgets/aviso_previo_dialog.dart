import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/core/utils/formato_monto.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Enseña el [aviso] de la revisión previa al cobro y hace lo que elija el
/// tutor.
///
/// «Continuar» y «Reintentar» vuelven a lanzar el pago **entero**, con su
/// revisión: entre que se lee el diálogo y se pulsa, la lista puede haber
/// cambiado otra vez.
///
/// Con «Tus pagos cambiaron» se refresca además la lista del emisor. Con
/// `EdoCtaListInitialEvent` y no con `Refresh`, que borraría la selección que
/// sigue siendo válida.
///
/// Si el colegio cambia algo más con el diálogo abierto, el diálogo pasa a
/// enseñar el aviso nuevo.
Future<void> mostrarAvisoPrevioCobro(
  BuildContext context, {
  required AvisoPrevioCobro aviso,
  required int emisorFiscalId,
}) async {
  final CarritoBloc carrito = context.read<CarritoBloc>();

  if (aviso.motivo == MotivoAvisoPrevio.cargosCambiaron) {
    locator<EdoCtaListBlocPorEmisor>()
        .de(emisorFiscalId)
        .add(const EdoCtaListInitialEvent());
  }

  final bool? pagar = await showDialog<bool>(
    context: context,
    builder: (_) => BlocBuilder<CarritoBloc, CarritoState>(
      bloc: carrito,
      // Mientras se cierra, el aviso ya es nulo: se queda el último.
      buildWhen: (_, ahora) => ahora.avisoPrevio != null,
      builder: (_, estado) =>
          AvisoPrevioDialog(aviso: estado.avisoPrevio ?? aviso),
    ),
  );
  // El carrito vive en el registro y nunca se cierra: vale aunque se haya
  // salido de la pantalla.
  carrito.add(const CarritoAvisoAtendidoEvent());
  if (pagar == true && context.mounted) {
    carrito.add(const CarritoPagarEvent());
  }
}

/// Diálogo de la revisión previa. Devuelve `true` si hay que volver a pagar.
class AvisoPrevioDialog extends StatelessWidget {
  const AvisoPrevioDialog({super.key, required this.aviso});

  final AvisoPrevioCobro aviso;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colores = Theme.of(context).colorScheme;
    final bool fallo = aviso.motivo == MotivoAvisoPrevio.sinVerificar;

    return AlertDialog(
      // Con letra grande el texto puede no caber en pantallas bajas.
      scrollable: true,
      icon: Icon(
        fallo ? Icons.error_outline : Icons.info_outline,
        color: fallo ? colores.error : colores.primary,
        size: 48,
      ),
      title: Text(_titulo),
      content: Text(_mensaje),
      actions: _acciones(context),
    );
  }

  String get _titulo => switch (aviso.motivo) {
    MotivoAvisoPrevio.cargosCambiaron => AppStrings.carritoCargosCambiaronTitle,
    MotivoAvisoPrevio.importeCambio ||
    MotivoAvisoPrevio.importeActualizado =>
      AppStrings.carritoImporteCambioTitle,
    MotivoAvisoPrevio.sinVerificar => AppStrings.carritoSinVerificarTitle,
  };

  String get _mensaje => switch (aviso.motivo) {
    MotivoAvisoPrevio.cargosCambiaron => AppStrings.carritoCargosCambiaron,
    MotivoAvisoPrevio.importeCambio ||
    MotivoAvisoPrevio.importeActualizado =>
      '${AppStrings.carritoImporteCambio}\n\n'
          '${AppStrings.carritoTotalAnterior} '
          '${formatearMonto(aviso.totalAnterior)}\n'
          '${AppStrings.carritoTotalNuevo} '
          '${formatearMonto(aviso.totalNuevo)}',
    MotivoAvisoPrevio.sinVerificar =>
      aviso.detalle.isEmpty
          ? AppStrings.carritoSinVerificar
          : '${AppStrings.carritoSinVerificar}\n\n${aviso.detalle}',
  };

  List<Widget> _acciones(BuildContext context) {
    if (aviso.motivo == MotivoAvisoPrevio.cargosCambiaron ||
        aviso.motivo == MotivoAvisoPrevio.importeActualizado) {
      return [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(AppStrings.understood),
        ),
      ];
    }
    return [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text(AppStrings.cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(
          aviso.motivo == MotivoAvisoPrevio.importeCambio
              ? AppStrings.carritoContinuarPago
              : AppStrings.retry,
        ),
      ),
    ];
  }
}
