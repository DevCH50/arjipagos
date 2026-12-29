import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/pages/carrito/tras_fallo_cobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/aviso_previo_dialog.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/carrito_alumno_card.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/carrito_empty_widget.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/carrito_loading_widget.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/widgets/error_widget.dart';
import 'package:arjipagos/src/presentation/pages/pago_webview/pago_webview_args.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Cuerpo principal del carrito.
class CarritoBody extends StatelessWidget {
  const CarritoBody({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<CarritoBloc, CarritoState>(
          // Solo cuando aparece. Si cambia con el diálogo abierto, es el propio
          // diálogo quien se actualiza: abrir otro lo pondría encima.
          listenWhen: (antes, ahora) =>
              ahora.avisoPrevio != null && antes.avisoPrevio == null,
          listener: (context, state) => mostrarAvisoPrevioCobro(
            context,
            aviso: state.avisoPrevio!,
            emisorFiscalId: state.emisorFiscalActivo,
          ),
        ),
        // Una vez por error, no por cada estado que lo siga llevando puesto.
        BlocListener<CarritoBloc, CarritoState>(
          listenWhen: (antes, ahora) =>
              (ahora.errorMessage ?? '').isNotEmpty &&
              ahora.errorMessage != antes.errorMessage,
          listener: _mostrarDialogoError,
        ),
        // Una vez por cobro. `pagoData` sigue puesto mientras el WebView está
        // abierto: sin esta condición, cualquier otro estado —una relectura de
        // los cargos, por ejemplo— abriría un SEGUNDO formulario de cobro.
        BlocListener<CarritoBloc, CarritoState>(
          listenWhen: (antes, ahora) =>
              ahora.pagoData != null &&
              !identical(ahora.pagoData, antes.pagoData),
          listener: _abrirPago,
        ),
      ],
      child: _buildContenido(),
    );
  }

  Widget _buildContenido() {
    return BlocBuilder<CarritoBloc, CarritoState>(
      builder: (context, state) {
        if (state.isLoading) {
          return const CarritoLoadingWidget();
        }

        if (state.itemsCarrito.isEmpty) {
          // Sin cargos del servidor no se sabe qué hay en el carrito: decir
          // «Carrito vacío» sería mentir a quien sí seleccionó pagos.
          if (state.errorDeCarga != null) {
            return EdoCtaErrorWidget(
              message: state.errorDeCarga!,
              onRetry: () =>
                  context.read<CarritoBloc>().add(const CarritoInitialEvent()),
            );
          }
          return const CarritoEmptyWidget();
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: state.itemsCarrito.length,
          itemBuilder: (context, index) {
            // Con un cobro preparándose no se quita nada; la lista sí se
            // puede desplazar.
            return AbsorbPointer(
              absorbing: state.isProcesandoPago,
              child: CarritoAlumnoCard(item: state.itemsCarrito[index]),
            );
          },
        );
      },
    );
  }

  /// Abre el WebView con el cobro que acaba de prepararse.
  void _abrirPago(BuildContext context, CarritoState state) {
    // Ruta NO restaurable a propósito: reabrir sola una sesión de pago con
    // la URL, los parámetros y el token de antes del reciclado es peligroso.
    // Si Android recicla el proceso durante el pago, el usuario vuelve al
    // carrito y decide él si reintenta.
    Navigator.pushNamed(
      context,
      'pago_webview',
      arguments: PagoWebViewArgs(
        url: state.pagoData!['url'] as String,
        params: Map<String, String>.from(state.pagoData!['params']),
        token: state.pagoData!['token'] as String,
        // Para que el WebView avise al carrito correcto y vuelva a la
        // pantalla correcta al terminar.
        emisorFiscalId: state.emisorFiscalActivo,
        // Solo lo trae OpenPay; en Adquira no existe y queda en null.
        orderId: state.pagoData!['orderId'] as String?,
      ),
    );
  }

  void _mostrarDialogoError(BuildContext context, CarritoState state) {
    showDialog(
      context: context,
      // Solo se sale con «Aceptar»: de ese botón cuelga ir al login (401) o
      // recargar los cargos (422). Tocando fuera, o con el botón atrás, el
      // carrito se quedaba con cargos que ya no se pueden cobrar.
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: _buildDialogoError(context, ctx, state),
      ),
    );
  }

  Widget _buildDialogoError(
    BuildContext context,
    BuildContext ctx,
    CarritoState state,
  ) {
    return AlertDialog(
      icon: Icon(
        Icons.error_outline,
        color: Theme.of(ctx).colorScheme.error,
        size: 48,
      ),
      title: const Text(AppStrings.error),
      content: Text(state.errorMessage!),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(ctx);
            // Se descarta al cerrarlo, no al mostrarlo: mientras el error
            // siga en el estado, cualquier cambio posterior del carrito
            // volvería a sacar este mismo aviso.
            context.read<CarritoBloc>().add(const CarritoLimpiarErrorEvent());
            // Si el cobro de OpenPay no se pudo crear, puede tocar ir al
            // login (401) o recargar los cargos (422).
            actuarTrasFalloCobro(
              context,
              motivo: state.motivoFallo,
              emisorFiscalId: state.emisorFiscalActivo,
            );
          },
          child: const Text(AppStrings.accept),
        ),
      ],
    );
  }
}
