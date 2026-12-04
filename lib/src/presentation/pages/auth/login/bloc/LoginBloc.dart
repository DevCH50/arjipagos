import 'package:arjipagos/src/core/constants/app_durations.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginEvent.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginState.dart';
import 'package:arjipagos/src/presentation/utils/BlocForItem.dart';
import 'package:arjipagos/src/presentation/utils/GeneracionDeSesion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../domain/models/AuthResponse.dart';

/// BLoC que gestiona el estado de autenticación.
///
/// Maneja el login, validación de campos, persistencia de sesión
/// y verificación de sesiones activas.
///
/// Antes de enviar el login consulta el modo mantenimiento con
/// [VersionUseCases]: el servidor no lo revisa en `POST /login`, así que el
/// bloqueo es responsabilidad de la app.
class LoginBloc extends Bloc<LoginEvent, LoginState> with GeneracionDeSesion {
  AuthUseCases authUseCases;
  final VersionUseCases versionUseCases;

  LoginBloc(this.authUseCases, this.versionUseCases)
    : super(const LoginState()) {
    on<LoginInitialEvent>(_onLoginInitialEvent);
    on<EmailChanged>(_onEmailChanged);
    on<PasswordChanged>(_onPasswordChanged);
    on<LoginSubmitted>(_onLoginSubmitted);
    on<LoginFormReset>(_onLoginFormReset);
    on<LoginBloqueoAtendido>(_onBloqueoAtendido);
    on<CheckSession>(_onCheckSession);
    on<RecuperarContrasenaSubmitted>(_onRecuperarContrasenaSubmitted);
    on<RecuperarContrasenaReset>(_onRecuperarContrasenaReset);
    on<LoginLimpiarSesion>(_onLimpiarSesion);
  }

  final formKey = GlobalKey<FormState>();

  /// Maneja el evento inicial de login.
  /// Carga la sesión guardada si existe.
  Future<void> _onLoginInitialEvent(
    LoginInitialEvent event,
    Emitter<LoginState> emit,
  ) async {
    final int generacion = generacionDeSesion;
    final AuthResponse? authResponse = await authUseCases.getUserSession.run();
    // Si se cerró sesión mientras se leía, esta sesión es la del que se va: no
    // se carga. Pasa cuando el BLoC nace en el propio cierre de sesión
    // (`CierreDeSesion` lo lee y el `create` lanza este evento).
    if (esDeOtraSesion(generacion)) {
      return;
    }
    emit(state.copyWith(formKey: formKey));

    if (authResponse != null) {
      emit(state.copyWith(response: Success(authResponse), formKey: formKey));
    } else {
      emit(state.copyWith(response: null, formKey: formKey));
    }
  }

  /// Resetea el formulario de login.
  Future<void> _onLoginFormReset(
    LoginFormReset event,
    Emitter<LoginState> emit,
  ) async {
    state.formKey?.currentState?.reset();
  }

  /// Valida el campo de email/username en tiempo real.
  Future<void> _onEmailChanged(
    EmailChanged event,
    Emitter<LoginState> emit,
  ) async {
    emit(
      state.copyWith(
        email: BlocForItem(
          value: event.email.value,
          error: event.email.value.isNotEmpty
              ? null
              : 'Escribe el Nombre de Usuario',
        ),
        formKey: formKey,
      ),
    );
  }

  /// Valida el campo de password en tiempo real.
  /// Requiere mínimo 6 caracteres.
  Future<void> _onPasswordChanged(
    PasswordChanged event,
    Emitter<LoginState> emit,
  ) async {
    emit(
      state.copyWith(
        password: BlocForItem(
          value: event.password.value,
          error:
              event.password.value.isNotEmpty && event.password.value.length < 6
              ? 'Mínimo 6 caracteres'
              : null,
        ),
        formKey: formKey,
      ),
    );
  }

  /// Procesa el envío del formulario de login.
  /// Realiza la autenticación contra el servidor.
  Future<void> _onLoginSubmitted(
    LoginSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    emit(state.copyWith(response: Loading(), formKey: formKey));

    // Mantenimiento o versión obligatoria: no se llama al login. Si la
    // consulta falla o tarda más de 5 s, el caso de uso devuelve "sin cambios"
    // y se sigue como siempre: un servidor caído no debe dejar a nadie fuera.
    final resultado = await versionUseCases.verificarActualizacion.run(
      timeout: AppDurations.timeoutVersionLogin,
    );
    if (resultado.bloquea) {
      emit(
        state.copyWith(
          clearResponse: true,
          bloqueo: resultado,
          formKey: formKey,
        ),
      );
      return;
    }

    final Resource response = await authUseCases.login.run(
      state.email.value,
      state.password.value,
    );
    emit(state.copyWith(response: response, formKey: formKey));
  }

  /// El bloqueo ya se pasó al diálogo: se quita del estado.
  void _onBloqueoAtendido(
    LoginBloqueoAtendido event,
    Emitter<LoginState> emit,
  ) {
    emit(state.copyWith(clearBloqueo: true, formKey: formKey));
  }

  /// Verifica si existe una sesión activa.
  Future<void> _onCheckSession(
    CheckSession event,
    Emitter<LoginState> emit,
  ) async {
    final int generacion = generacionDeSesion;
    final AuthResponse? authResponse = await authUseCases.getUserSession.run();
    if (esDeOtraSesion(generacion)) {
      return;
    }
    emit(
      state.copyWith(
        response: authResponse != null ? Success(authResponse) : null,
        formKey: formKey,
      ),
    );
  }

  /// Procesa la solicitud de recuperación de contraseña.
  Future<void> _onRecuperarContrasenaSubmitted(
    RecuperarContrasenaSubmitted event,
    Emitter<LoginState> emit,
  ) async {
    emit(state.copyWith(recuperarResponse: Loading(), formKey: formKey));

    final Resource result = await authUseCases.recuperarContrasena.run(
      username: event.username,
      email: event.email,
      deviceName: event.deviceName,
    );

    emit(state.copyWith(recuperarResponse: result, formKey: formKey));
  }

  /// Limpia el estado de recuperación de contraseña.
  Future<void> _onRecuperarContrasenaReset(
    RecuperarContrasenaReset event,
    Emitter<LoginState> emit,
  ) async {
    emit(state.copyWith(clearRecuperarResponse: true, formKey: formKey));
  }

  /// Devuelve el login a su estado inicial al cerrar sesión.
  ///
  /// **Es de seguridad, no de limpieza.** Los validadores del formulario leen
  /// `state.email.error` y `state.password.error`, no el texto del campo, y
  /// `LoginSubmitted` manda `state.email.value` y `state.password.value`. Al
  /// volver al login los campos salen vacíos, pero sin este limpiado el estado
  /// conservaba el usuario y la contraseña del que se fue: pulsar «Iniciar
  /// Sesión» sin escribir nada **volvía a entrar en su cuenta**. También suelta
  /// la última `response`, que guardaba su `AuthResponse` con el token.
  void _onLimpiarSesion(LoginLimpiarSesion event, Emitter<LoginState> emit) {
    invalidarGeneracion();
    emit(LoginState(formKey: formKey));
  }
}
