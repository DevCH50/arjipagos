/// Tests unitarios para LoginBloc.
library;

import 'package:arjipagos/src/core/constants/app_durations.dart';
import 'package:arjipagos/src/domain/models/version/EstadoActualizacion.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginBloc.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginEvent.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginState.dart';
import 'package:arjipagos/src/presentation/utils/BlocForItem.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

void main() {
  // Registrar fallback values para mocktail
  setUpAll(() {
    registerFallbackValue(TestAuthResponse.valid);
  });

  late LoginBloc loginBloc;
  late MockLoginUseCase mockLoginUseCase;
  late MockSaveUserSessionUseCase mockSaveUserSessionUseCase;
  late MockGetUserSessionUseCase mockGetUserSessionUseCase;
  late MockLogoutUseCase mockLogoutUseCase;
  late MockRecuperarContrasenaUseCase mockRecuperarContrasenaUseCase;
  late AuthUseCases authUseCases;
  late MockVerificarActualizacionUseCase mockVerificar;

  /// Hace que la consulta de mantenimiento previa al login devuelva [r].
  void consultaDevuelve(ResultadoActualizacion r) {
    when(() => mockVerificar.run(timeout: any(named: 'timeout')))
        .thenAnswer((_) async => r);
  }

  setUp(() {
    mockLoginUseCase = MockLoginUseCase();
    mockSaveUserSessionUseCase = MockSaveUserSessionUseCase();
    mockGetUserSessionUseCase = MockGetUserSessionUseCase();
    mockLogoutUseCase = MockLogoutUseCase();
    mockRecuperarContrasenaUseCase = MockRecuperarContrasenaUseCase();

    authUseCases = AuthUseCases(
      login: mockLoginUseCase,
      saveUserSession: mockSaveUserSessionUseCase,
      getUserSession: mockGetUserSessionUseCase,
      logout: mockLogoutUseCase,
      cambiarContrasena: MockCambiarContrasenaUseCase(),
      recuperarContrasena: mockRecuperarContrasenaUseCase,
      refrescarPerfil: MockRefrescarPerfilUseCase(),
    );

    mockVerificar = MockVerificarActualizacionUseCase();
    // Por defecto no hay mantenimiento: el login sigue como siempre.
    consultaDevuelve(ResultadoActualizacion.sinCambios);

    loginBloc = LoginBloc(
      authUseCases,
      VersionUseCases(verificarActualizacion: mockVerificar),
    );
  });

  tearDown(() {
    loginBloc.close();
  });

  group('LoginBloc', () {
    test('estado inicial debe tener errores de validación', () {
      // Assert
      expect(loginBloc.state.email.error, equals('Ingresa el Username'));
      expect(loginBloc.state.password.error, equals('Ingresa la Contraseña'));
      expect(loginBloc.state.response, isNull);
    });

    group('EmailChanged', () {
      blocTest<LoginBloc, LoginState>(
        'debe actualizar el email y limpiar error cuando no está vacío',
        build: () => loginBloc,
        act: (bloc) => bloc.add(
          const EmailChanged(email: BlocForItem(value: 'usuario@test.com')),
        ),
        expect: () => [
          isA<LoginState>()
              .having((s) => s.email.value, 'email', 'usuario@test.com')
              .having((s) => s.email.error, 'error', isNull),
        ],
      );

      blocTest<LoginBloc, LoginState>(
        'debe mostrar error cuando el email está vacío',
        build: () => loginBloc,
        act: (bloc) =>
            bloc.add(const EmailChanged(email: BlocForItem(value: ''))),
        expect: () => [
          isA<LoginState>()
              .having((s) => s.email.value, 'email', '')
              .having(
                (s) => s.email.error,
                'error',
                'Escribe el Nombre de Usuario',
              ),
        ],
      );
    });

    group('PasswordChanged', () {
      blocTest<LoginBloc, LoginState>(
        'debe actualizar el password sin error cuando tiene 6+ caracteres',
        build: () => loginBloc,
        act: (bloc) => bloc.add(
          const PasswordChanged(password: BlocForItem(value: 'password123')),
        ),
        expect: () => [
          isA<LoginState>()
              .having((s) => s.password.value, 'password', 'password123')
              .having((s) => s.password.error, 'error', isNull),
        ],
      );

      blocTest<LoginBloc, LoginState>(
        'debe mostrar error cuando el password tiene menos de 6 caracteres',
        build: () => loginBloc,
        act: (bloc) => bloc.add(
          const PasswordChanged(password: BlocForItem(value: '12345')),
        ),
        expect: () => [
          isA<LoginState>()
              .having((s) => s.password.value, 'password', '12345')
              .having((s) => s.password.error, 'error', 'Mínimo 6 caracteres'),
        ],
      );

      blocTest<LoginBloc, LoginState>(
        'no debe mostrar error cuando el password está vacío',
        build: () => loginBloc,
        act: (bloc) =>
            bloc.add(const PasswordChanged(password: BlocForItem(value: ''))),
        expect: () => [
          isA<LoginState>()
              .having((s) => s.password.value, 'password', '')
              .having((s) => s.password.error, 'error', isNull),
        ],
      );
    });

    group('LoginSubmitted', () {
      blocTest<LoginBloc, LoginState>(
        'debe emitir Loading y luego Success cuando el login es exitoso',
        setUp: () {
          when(
            () => mockLoginUseCase.run(any(), any()),
          ).thenAnswer((_) async => Success(TestAuthResponse.valid));
        },
        build: () => loginBloc,
        seed: () => const LoginState(
          email: BlocForItem(value: 'usuario'),
          password: BlocForItem(value: 'password123'),
        ),
        act: (bloc) => bloc.add(const LoginSubmitted()),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.response,
            'response',
            isA<Loading>(),
          ),
          isA<LoginState>().having(
            (s) => s.response,
            'response',
            isA<Success>(),
          ),
        ],
        verify: (_) {
          verify(
            () => mockLoginUseCase.run('usuario', 'password123'),
          ).called(1);
        },
      );

      blocTest<LoginBloc, LoginState>(
        'debe emitir Loading y luego Error cuando el login falla',
        setUp: () {
          when(
            () => mockLoginUseCase.run(any(), any()),
          ).thenAnswer((_) async => Error('Credenciales incorrectas'));
        },
        build: () => loginBloc,
        seed: () => const LoginState(
          email: BlocForItem(value: 'usuario'),
          password: BlocForItem(value: 'password123'),
        ),
        act: (bloc) => bloc.add(const LoginSubmitted()),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.response,
            'response',
            isA<Loading>(),
          ),
          isA<LoginState>().having((s) => s.response, 'response', isA<Error>()),
        ],
      );
    });

    group('Mantenimiento antes de entrar', () {
      const conCredenciales = LoginState(
        email: BlocForItem(value: 'usuario'),
        password: BlocForItem(value: 'password123'),
      );

      for (final estado in [
        EstadoActualizacion.mantenimiento,
        EstadoActualizacion.obligatoria,
      ]) {
        blocTest<LoginBloc, LoginState>(
          'con ${estado.name} NO llama al login y publica el bloqueo',
          setUp: () => consultaDevuelve(
            ResultadoActualizacion(estado: estado, mensaje: 'aviso'),
          ),
          build: () => loginBloc,
          seed: () => conCredenciales,
          act: (bloc) => bloc.add(const LoginSubmitted()),
          expect: () => [
            isA<LoginState>().having((s) => s.response, 'response', isA<Loading>()),
            isA<LoginState>()
                .having((s) => s.response, 'response', isNull)
                .having((s) => s.bloqueo?.estado, 'bloqueo', estado),
          ],
          verify: (_) => verifyNever(() => mockLoginUseCase.run(any(), any())),
        );
      }

      for (final resultado in [
        ResultadoActualizacion.sinCambios,
        const ResultadoActualizacion(estado: EstadoActualizacion.sugerida),
      ]) {
        blocTest<LoginBloc, LoginState>(
          'con ${resultado.estado.name} entra normal',
          setUp: () {
            consultaDevuelve(resultado);
            when(() => mockLoginUseCase.run(any(), any()))
                .thenAnswer((_) async => Success(TestAuthResponse.valid));
          },
          build: () => loginBloc,
          seed: () => conCredenciales,
          act: (bloc) => bloc.add(const LoginSubmitted()),
          verify: (bloc) {
            verify(() => mockLoginUseCase.run('usuario', 'password123')).called(1);
            expect(bloc.state.bloqueo, isNull);
          },
        );
      }

      blocTest<LoginBloc, LoginState>(
        'la consulta espera como mucho el tiempo corto del login',
        setUp: () => when(() => mockLoginUseCase.run(any(), any()))
            .thenAnswer((_) async => Success(TestAuthResponse.valid)),
        build: () => loginBloc,
        seed: () => conCredenciales,
        act: (bloc) => bloc.add(const LoginSubmitted()),
        verify: (_) => verify(
          () => mockVerificar.run(timeout: AppDurations.timeoutVersionLogin),
        ).called(1),
      );

      blocTest<LoginBloc, LoginState>(
        'LoginBloqueoAtendido limpia el bloqueo',
        build: () => loginBloc,
        seed: () => const LoginState(
          bloqueo: ResultadoActualizacion(
            estado: EstadoActualizacion.mantenimiento,
          ),
        ),
        act: (bloc) => bloc.add(const LoginBloqueoAtendido()),
        expect: () => [
          isA<LoginState>().having((s) => s.bloqueo, 'bloqueo', isNull),
        ],
      );
    });

    group('CheckSession', () {
      blocTest<LoginBloc, LoginState>(
        'debe emitir Success cuando existe sesión guardada',
        setUp: () {
          when(
            () => mockGetUserSessionUseCase.run(),
          ).thenAnswer((_) async => TestAuthResponse.valid);
        },
        build: () => loginBloc,
        act: (bloc) => bloc.add(const CheckSession()),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.response,
            'response',
            isA<Success>(),
          ),
        ],
        verify: (_) {
          verify(() => mockGetUserSessionUseCase.run()).called(1);
        },
      );

      blocTest<LoginBloc, LoginState>(
        'debe emitir null cuando no existe sesión guardada',
        setUp: () {
          when(
            () => mockGetUserSessionUseCase.run(),
          ).thenAnswer((_) async => null);
        },
        build: () => loginBloc,
        act: (bloc) => bloc.add(const CheckSession()),
        expect: () => [
          isA<LoginState>().having((s) => s.response, 'response', isNull),
        ],
      );
    });

    group('RecuperarContrasenaSubmitted', () {
      blocTest<LoginBloc, LoginState>(
        'debe emitir Loading y luego Success cuando la solicitud es exitosa',
        setUp: () {
          when(
            () => mockRecuperarContrasenaUseCase.run(
              username: any(named: 'username'),
              email: any(named: 'email'),
              deviceName: any(named: 'deviceName'),
            ),
          ).thenAnswer((_) async => Success('Correo enviado'));
        },
        build: () => loginBloc,
        act: (bloc) => bloc.add(
          const RecuperarContrasenaSubmitted(
            username: 'usuario1',
            email: 'usuario@test.com',
            deviceName: 'Android',
          ),
        ),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.recuperarResponse,
            'recuperarResponse',
            isA<Loading>(),
          ),
          isA<LoginState>().having(
            (s) => s.recuperarResponse,
            'recuperarResponse',
            isA<Success>(),
          ),
        ],
        verify: (_) {
          verify(
            () => mockRecuperarContrasenaUseCase.run(
              username: 'usuario1',
              email: 'usuario@test.com',
              deviceName: 'Android',
            ),
          ).called(1);
        },
      );

      blocTest<LoginBloc, LoginState>(
        'debe emitir Loading y luego Error cuando el servidor responde con error',
        setUp: () {
          when(
            () => mockRecuperarContrasenaUseCase.run(
              username: any(named: 'username'),
              email: any(named: 'email'),
              deviceName: any(named: 'deviceName'),
            ),
          ).thenAnswer((_) async => Error('Usuario o correo no encontrado'));
        },
        build: () => loginBloc,
        act: (bloc) => bloc.add(
          const RecuperarContrasenaSubmitted(
            username: 'inexistente',
            email: 'no@existe.com',
            deviceName: 'iOS',
          ),
        ),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.recuperarResponse,
            'recuperarResponse',
            isA<Loading>(),
          ),
          isA<LoginState>().having(
            (s) => s.recuperarResponse,
            'recuperarResponse',
            isA<Error>(),
          ),
        ],
      );
    });

    group('RecuperarContrasenaReset', () {
      blocTest<LoginBloc, LoginState>(
        'debe limpiar recuperarResponse del estado',
        build: () => loginBloc,
        seed: () => LoginState(
          recuperarResponse: Success('Correo enviado'),
        ),
        act: (bloc) => bloc.add(const RecuperarContrasenaReset()),
        expect: () => [
          isA<LoginState>().having(
            (s) => s.recuperarResponse,
            'recuperarResponse',
            isNull,
          ),
        ],
      );
    });
  });
}
