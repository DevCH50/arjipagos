import 'dart:async';

import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/core/constants/app_durations.dart';
import 'package:arjipagos/src/data/api/SesionRevocada.dart';
import 'package:arjipagos/src/domain/models/AuthResponse.dart';
import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/presentation/pages/biometria/bloc/BiometriaBloc.dart';
import 'package:arjipagos/src/presentation/pages/biometria/bloc/BiometriaEvent.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalBloc.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalEvent.dart';
import 'package:arjipagos/src/presentation/utils/AppNavigatorKey.dart';
import 'package:arjipagos/src/presentation/utils/CierreDeSesion.dart';
import 'package:arjipagos/src/presentation/utils/RutaActualObserver.dart';
import 'package:arjipagos/src/presentation/widgets/SesionTerminadaDialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Deja que el **servidor** mande sobre la sesión del teléfono. Dos tareas:
///
/// 1. **Sesión revocada → al login.** Escucha [SesionRevocada]: si el servidor
///    rechaza con `401` el token de la sesión guardada (contraseña cambiada,
///    cuenta dada de baja), hace el cierre de sesión completo, va al login y
///    explica por qué con [SesionTerminadaDialog]. Nunca encima del pago: si
///    `pago_webview` está en la pila, espera a que salga.
/// 2. **Perfil al día.** Al arrancar y al volver del segundo plano (como mucho
///    cada [AppDurations.intervaloRevisionPerfil]) pide `/me`, reescribe el
///    usuario guardado y se lo pasa al menú. Así un apellido o un correo
///    corregidos en la web llegan sin cerrar sesión. Sin sesión no consulta, y
///    un fallo de red no cambia nada.
///
/// Va en el `builder` del `MaterialApp`, por dentro del cerrojo biométrico,
/// igual que `ActualizacionObserver`; por eso usa [appNavigatorKey] para
/// navegar y abrir el diálogo.
class SesionObserver extends StatefulWidget {
  final Widget child;

  /// Origen de los `401`. Por defecto el global; los tests ponen el suyo.
  final Stream<String>? tokensRevocados;

  /// Por defecto, los del `locator`; los tests ponen mocks.
  final AuthUseCases? authUseCases;

  /// Por defecto [cerrarSesionCompleta]; los tests cuentan las llamadas.
  final Future<void> Function(BuildContext context) cerrarSesion;

  const SesionObserver({
    super.key,
    required this.child,
    this.tokensRevocados,
    this.authUseCases,
    this.cerrarSesion = cerrarSesionCompleta,
  });

  @override
  State<SesionObserver> createState() => _SesionObserverState();
}

class _SesionObserverState extends State<SesionObserver>
    with WidgetsBindingObserver {
  late final AuthUseCases _auth = widget.authUseCases ?? locator<AuthUseCases>();
  late final StreamSubscription<String> _revocaciones;

  /// Se completa al desmontarse, para soltar la espera del fin del pago.
  final Completer<void> _desmontado = Completer<void>();

  /// Cuándo se pidió `/me` por última vez.
  DateTime? _ultimaConsultaPerfil;

  /// Mientras se atiende un `401`: los que lleguen a la vez (varias pantallas
  /// cargando con el mismo token) no lanzan otro cierre.
  bool _atendiendoRevocacion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _revocaciones = (widget.tokensRevocados ?? sesionRevocada.tokensRevocados)
        .listen(_alRevocarseToken);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _refrescarPerfil(forzar: true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _revocaciones.cancel();
    _desmontado.complete();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    super.didChangeAppLifecycleState(estado);
    if (estado == AppLifecycleState.resumed) {
      _refrescarPerfil();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// Pide `/me` si toca y pasa el perfil nuevo al menú.
  Future<void> _refrescarPerfil({bool forzar = false}) async {
    final DateTime ahora = DateTime.now();
    final DateTime? ultima = _ultimaConsultaPerfil;
    if (!forzar &&
        ultima != null &&
        ahora.difference(ultima) < AppDurations.intervaloRevisionPerfil) {
      return;
    }
    _ultimaConsultaPerfil = ahora;

    final User? perfil = await _auth.refrescarPerfil.run();
    if (perfil == null || !mounted) {
      return;
    }
    context.read<MenuPrincipalBloc>().add(MenuPrincipalPerfilActualizado(perfil));
  }

  /// El servidor rechazó [token]. Solo se actúa si es el de la sesión guardada:
  /// una respuesta tardía de una sesión anterior no echa al que entró después.
  Future<void> _alRevocarseToken(String token) async {
    if (_atendiendoRevocacion ||
        cierreDeSesionEnCurso ||
        !await _esLaSesionActual(token)) {
      return;
    }
    _atendiendoRevocacion = true;
    try {
      // Nunca encima del pago: el tutor puede estar ya en el banco.
      await rutaActualObserver.esperarFinDelPago(cancelado: _desmontado.future);
      // Tras la espera, la sesión pudo cerrarse por otro camino.
      if (!mounted ||
          cierreDeSesionEnCurso ||
          !await _esLaSesionActual(token)) {
        return;
      }
      await _sacarAlLogin();
    } finally {
      _atendiendoRevocacion = false;
    }
  }

  Future<bool> _esLaSesionActual(String token) async {
    final AuthResponse? sesion = await _auth.getUserSession.run();
    return sesion != null && sesion.accessToken == token;
  }

  /// Cierre de sesión completo, login y aviso. Mismo orden que el «Entrar con
  /// mi contraseña» del cerrojo: se navega antes de levantarlo.
  Future<void> _sacarAlLogin() async {
    final NavigatorState? navigator = appNavigatorKey.currentState;
    if (navigator == null) {
      return;
    }
    await widget.cerrarSesion(navigator.context);
    navigator.restorablePushNamedAndRemoveUntil('login', (route) => false);

    if (!mounted) {
      return;
    }
    // Si el cerrojo estaba puesto, ya no hay sesión que proteger.
    context.read<BiometriaBloc>().add(const BiometriaSesionAbandonada());

    // Que termine la barrida de la pila, o se llevaría el diálogo.
    await Future<void>.delayed(AppDurations.esperaTrasNavegacion);
    final BuildContext? contexto = appNavigatorKey.currentContext;
    if (contexto == null || !contexto.mounted) {
      return;
    }
    await showDialog<void>(
      context: contexto,
      barrierDismissible: false,
      builder: (_) => const SesionTerminadaDialog(),
    );
  }
}
