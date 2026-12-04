import 'package:arjipagos/src/presentation/utils/BlocForItem.dart';
import 'package:equatable/equatable.dart';

abstract class LoginEvent extends Equatable {
  const LoginEvent();
  @override
  List<Object?> get props => [];
}

class LoginInitialEvent extends LoginEvent {
  const LoginInitialEvent();
}

class LoginFormReset extends LoginEvent {
  const LoginFormReset();
}

/// El bloqueo detectado al pulsar "Entrar" ya se mostró: se limpia del estado
/// para que el siguiente intento vuelva a consultar desde cero.
class LoginBloqueoAtendido extends LoginEvent {
  const LoginBloqueoAtendido();
}

class EmailChanged extends LoginEvent {
  final BlocForItem email;
  const EmailChanged({required this.email});
  @override
  List<Object?> get props => [email];
}

class PasswordChanged extends LoginEvent {
  final BlocForItem password;
  const PasswordChanged({required this.password});
  @override
  List<Object?> get props => [password];
}

class LoginSubmitted extends LoginEvent {
  const LoginSubmitted();
}


class CheckSession extends LoginEvent {
  const CheckSession();
}

class Logout extends LoginEvent {
  const Logout();
}

/// Solicita el restablecimiento de contraseña desde la pantalla de login.
class RecuperarContrasenaSubmitted extends LoginEvent {
  final String username;
  final String email;
  final String deviceName;

  const RecuperarContrasenaSubmitted({
    required this.username,
    required this.email,
    required this.deviceName,
  });

  @override
  List<Object?> get props => [username, email, deviceName];
}

/// Limpia el estado de la recuperación de contraseña.
class RecuperarContrasenaReset extends LoginEvent {
  const RecuperarContrasenaReset();
}

/// Cierre de sesión: olvida el usuario y la contraseña tecleados y la última
/// respuesta del login. Lo manda `cerrarSesionCompleta`.
class LoginLimpiarSesion extends LoginEvent {
  const LoginLimpiarSesion();
}
