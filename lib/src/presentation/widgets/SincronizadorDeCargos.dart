import 'dart:async';
import 'dart:math';

import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/core/constants/app_durations.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosEvent.dart';
import 'package:arjipagos/src/presentation/utils/RutaActualObserver.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Mantiene los cargos al día con lo que haga el colegio: bloquear, cancelar,
/// reactivar, cobrar en caja o cambiar un importe.
///
/// No recibe datos, solo decide **cuándo** releer. Hay tres motivos:
///
/// 1. **Señal del servidor**: push silencioso con `campania: "estado_cuenta"` y
///    `accion: "refrescar"`. Solo llega aquí con la app abierta.
/// 2. **Volver del segundo plano**: cubre las señales que llegaron mientras
///    tanto y las que el teléfono no entregó.
/// 3. **Salir del pago**: lo que se aplazó durante el cobro.
///
/// **Nunca durante el pago.** Con `pago_webview` en la pila no se toca nada.
///
/// No protege el dinero: un push puede no llegar. De eso se ocupan la revisión
/// previa del carrito y el servidor. Ver `PLAN_TIEMPO_REAL_CARGOS.md`.
///
/// Va en el `builder` del `MaterialApp`, como `SesionObserver`, y no pinta nada.
class SincronizadorDeCargos extends StatefulWidget {
  final Widget child;

  /// Push con la app abierta. Por defecto el de Firebase; los tests, el suyo.
  final Stream<RemoteMessage>? mensajes;

  /// Por defecto el del `locator`; los tests ponen un mock.
  final AuthUseCases? authUseCases;

  const SincronizadorDeCargos({
    super.key,
    required this.child,
    this.mensajes,
    this.authUseCases,
  });

  @override
  State<SincronizadorDeCargos> createState() => _SincronizadorDeCargosState();
}

class _SincronizadorDeCargosState extends State<SincronizadorDeCargos>
    with WidgetsBindingObserver {
  static const String _campania = 'estado_cuenta';
  static const String _accion = 'refrescar';

  late final StreamSubscription<RemoteMessage> _mensajes;

  Timer? _temporizador;

  /// Si [_temporizador] es una espera larga pedida por el servidor. Una señal
  /// normal la adelanta; al revés, no.
  bool _esperaLarga = false;

  /// Última relectura. Arranca ahora porque las pantallas cargan al abrirse.
  DateTime _ultima = DateTime.now();

  /// La app estuvo de verdad en segundo plano, no solo tapada por un diálogo.
  bool _estuvoFuera = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mensajes = (widget.mensajes ?? FirebaseMessaging.onMessage).listen(
      _alLlegar,
    );
    rutaActualObserver.pagoEnPila.addListener(_alCambiarPago);
  }

  @override
  void dispose() {
    _temporizador?.cancel();
    _mensajes.cancel();
    rutaActualObserver.pagoEnPila.removeListener(_alCambiarPago);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    super.didChangeAppLifecycleState(estado);
    if (estado == AppLifecycleState.paused) {
      _estuvoFuera = true;
    } else if (estado == AppLifecycleState.resumed && _estuvoFuera) {
      _estuvoFuera = false;
      final Duration falta =
          AppDurations.intervaloSincronizarCargos -
          DateTime.now().difference(_ultima);
      _programar(
        falta > AppDurations.agruparSenalesCargos
            ? falta
            : AppDurations.agruparSenalesCargos,
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// Atiende un push, si es la señal de los cargos.
  void _alLlegar(RemoteMessage mensaje) {
    if (mensaje.data['campania']?.toString() != _campania ||
        mensaje.data['accion']?.toString() != _accion) {
      return;
    }
    final int dispersion = min(
      int.tryParse(mensaje.data['dispersion_s']?.toString() ?? '') ?? 0,
      AppDurations.maxDispersionCargosSegundos,
    );
    if (dispersion > 0) {
      _programar(
        Duration(milliseconds: Random().nextInt(dispersion * 1000 + 1)),
        larga: true,
      );
    } else {
      _programar(AppDurations.agruparSenalesCargos);
    }
  }

  /// Al salir del pago se relee siempre: durante el cobro no se atendió nada.
  void _alCambiarPago() {
    if (!rutaActualObserver.pagoEnPila.value) {
      _programar(AppDurations.agruparSenalesCargos);
    }
  }

  /// Relee dentro de [espera]. Las señales que caen mientras tanto se juntan en
  /// esa misma lectura.
  void _programar(Duration espera, {bool larga = false}) {
    if (_temporizador?.isActive ?? false) {
      if (larga || !_esperaLarga) {
        return;
      }
      _temporizador!.cancel();
    }
    _esperaLarga = larga;
    _temporizador = Timer(espera, _sincronizar);
  }

  Future<void> _sincronizar() async {
    if (rutaActualObserver.pagoEnPila.value) {
      // Lo recoge [_alCambiarPago] cuando el pago salga de la pila.
      return;
    }
    _ultima = DateTime.now();

    // Sin sesión no hay nada que releer, y `context.read` crearía el BLoC de
    // pagos realizados antes de tiempo (los de la raíz son perezosos).
    final AuthUseCases auth = widget.authUseCases ?? locator<AuthUseCases>();
    if (await auth.getUserSession.run() == null ||
        !mounted ||
        rutaActualObserver.pagoEnPila.value) {
      return;
    }

    // Todos los emisores: la señal es de la familia. Cada BLoC pide lo suyo, y
    // el que no tenga nada cargado no hace nada.
    for (final EdoCtaListBloc lista
        in locator<EdoCtaListBlocPorEmisor>().todos) {
      lista.add(const EdoCtaListSincronizarEvent());
    }
    for (final CarritoBloc carrito in locator<CarritoBlocPorEmisor>().todos) {
      carrito.add(const CarritoSincronizarEvent());
    }
    context.read<EdoCtaPagadosBloc>().add(
      const EdoCtaPagadosSincronizarEvent(),
    );
  }
}
