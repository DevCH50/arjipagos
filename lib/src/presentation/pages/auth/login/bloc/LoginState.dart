// import 'package:arjipagos/src/domain/models/AuthResponse.dart';
import 'package:arjipagos/src/domain/models/version/EstadoActualizacion.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/utils/BlocForItem.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

class LoginState extends Equatable {
  final BlocForItem email;
  final BlocForItem password;
  final GlobalKey<FormState>? formKey;
  final Resource? response;

  /// Estado de la solicitud de recuperación de contraseña.
  /// null = sin solicitud, Loading = cargando, Success/Error = resultado.
  final Resource? recuperarResponse;

  /// Mantenimiento o versión obligatoria detectados al pulsar "Entrar".
  ///
  /// Mientras no sea nulo, `LoginResponse` lo pasa al `ActualizacionBloc` para
  /// que salga el diálogo de bloqueo, y el login no se llega a enviar.
  final ResultadoActualizacion? bloqueo;

  const LoginState({
    this.email = const BlocForItem(error: 'Ingresa el Username'),
    this.password = const BlocForItem(error: 'Ingresa la Contraseña'),
    this.formKey,
    this.response,
    this.recuperarResponse,
    this.bloqueo,
  });

  LoginState copyWith({
    BlocForItem? email,
    BlocForItem? password,
    GlobalKey<FormState>? formKey,
    Resource? response,
    Resource? recuperarResponse,
    bool clearRecuperarResponse = false,
    bool clearResponse = false,
    ResultadoActualizacion? bloqueo,
    bool clearBloqueo = false,
  }) {
    return LoginState(
      email: email ?? this.email,
      password: password ?? this.password,
      formKey: formKey ?? this.formKey,
      // `clearResponse` existe porque con `??` no hay forma de volver a nulo.
      response: clearResponse ? null : response ?? this.response,
      recuperarResponse: clearRecuperarResponse
          ? null
          : recuperarResponse ?? this.recuperarResponse,
      bloqueo: clearBloqueo ? null : bloqueo ?? this.bloqueo,
    );
  }

  @override
  List<Object?> get props => [
        email,
        password,
        formKey,
        response,
        recuperarResponse,
        bloqueo?.estado,
        bloqueo?.mensaje,
      ];
}

// class LoginInitial extends LoginState {}
