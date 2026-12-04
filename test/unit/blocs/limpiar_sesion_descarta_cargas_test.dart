/// Tests del cierre de sesión en los BLoCs que viven en la raíz.
///
/// Fijan dos cosas que se arreglaron el 2026-12-04:
///
/// 1. **Una carga que estaba esperando al servidor cuando se cerró sesión no
///    puede volver a pintar los datos del usuario que se fue.** Los manejadores
///    de `flutter_bloc` corren a la vez, así que esa respuesta llega después
///    del limpiado. Ver `GeneracionDeSesion`.
/// 2. **El login no recuerda usuario ni contraseña tras cerrar sesión.** Los
///    validadores leen el estado, no el campo: sin limpiar, pulsar «Iniciar
///    Sesión» con los campos vacíos volvía a entrar en la cuenta anterior.
///
/// Cada test usa un `Completer` para tener la respuesta del servidor en la mano
/// y soltarla justo después del limpiado.
library;

import 'dart:async';
import 'package:arjipagos/src/domain/models/AuthResponse.dart';

import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/models/FacturaResponse.dart';
import 'package:arjipagos/src/domain/models/notificacion/notificacion.dart';
import 'package:arjipagos/src/domain/useCases/auth/AuthUseCases.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginBloc.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosEvent.dart';
import 'package:arjipagos/src/presentation/pages/facturas/bloc/FacturaBloc.dart';
import 'package:arjipagos/src/presentation/pages/facturas/bloc/FacturaEvent.dart';
import 'package:arjipagos/src/presentation/pages/facturas/bloc/FacturaState.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalBloc.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalEvent.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalState.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionEvent.dart';
import 'package:arjipagos/src/presentation/utils/BlocForItem.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

/// Deja correr los `Future` pendientes, también los lanzados sin `await`.
Future<void> _dejarCorrer() async {
  for (int i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

EstadosDeCuentaResponse _respuestaDe(String familia) => EstadosDeCuentaResponse(
      familia: familia,
      alumnos: [TestAlumno.activo],
      success: true,
      message: '',
    );

void main() {
  group('MenuPrincipalBloc', () {
    late MockGetUserSessionUseCase getUserSession;
    late MockGetEstadosDeCuentaUseCase getEstadosDeCuenta;
    late MockFcmService fcm;
    late MockDispositivoStorage dispositivo;

    MenuPrincipalBloc crear() => MenuPrincipalBloc(
          createMockAuthUseCases(getUserSession: getUserSession),
          createMockEdoCtaUseCases(getEstadosDeCuenta: getEstadosDeCuenta),
          fcm,
          dispositivo,
        );

    setUp(() {
      getUserSession = MockGetUserSessionUseCase();
      getEstadosDeCuenta = MockGetEstadosDeCuentaUseCase();
      fcm = MockFcmService();
      dispositivo = MockDispositivoStorage();
      when(() => dispositivo.obtenerDeviceId()).thenAnswer((_) async => 'dev-1');
      when(() => fcm.onTokenRefresh).thenAnswer((_) => const Stream.empty());
      when(() => fcm.obtenerToken()).thenAnswer((_) async => null);
      when(() => getUserSession.run())
          .thenAnswer((_) async => TestAuthResponse.valid);
    });

    test('la familia que llega después de cerrar sesión no se pinta', () async {
      final servidor = Completer<Resource<EstadosDeCuentaResponse>>();
      when(() => getEstadosDeCuenta.run()).thenAnswer((_) => servidor.future);
      final bloc = crear();

      bloc.add(const MenuPrincipalInitialEvent());
      await _dejarCorrer();
      bloc.add(const MenuPrincipalLimpiarSesion());
      await _dejarCorrer();
      servidor.complete(Success(_respuestaDe('Familia del que se fue')));
      await _dejarCorrer();

      expect(bloc.state, const MenuPrincipalState());
      await bloc.close();
    });

    test('una carga posterior al cierre sí se pinta', () async {
      when(() => getEstadosDeCuenta.run())
          .thenAnswer((_) async => Success(_respuestaDe('Familia nueva')));
      final bloc = crear();

      bloc.add(const MenuPrincipalLimpiarSesion());
      await _dejarCorrer();
      bloc.add(const MenuPrincipalInitialEvent());
      await _dejarCorrer();

      expect(bloc.state.familia, 'Familia nueva');
      await bloc.close();
    });

    test(
        'si el alta de FCM termina después de cerrar sesión, se da de baja '
        'con el mismo token de acceso', () async {
      final alta = Completer<Resource<bool>>();
      when(() => fcm.obtenerToken()).thenAnswer((_) async => 'fcm-1');
      when(() => fcm.obtenerTipoDispositivo()).thenReturn('android');
      when(
        () => fcm.registrarToken(
          authToken: any(named: 'authToken'),
          fcmToken: any(named: 'fcmToken'),
          mobileType: any(named: 'mobileType'),
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) => alta.future);
      when(
        () => fcm.eliminarToken(
          authToken: any(named: 'authToken'),
          fcmToken: any(named: 'fcmToken'),
        ),
      ).thenAnswer((_) async => Success(true));
      when(() => getEstadosDeCuenta.run())
          .thenAnswer((_) async => Error('sin red'));
      final bloc = crear();

      bloc.add(const MenuPrincipalInitialEvent());
      await _dejarCorrer();
      bloc.add(const MenuPrincipalLimpiarSesion());
      await _dejarCorrer();
      alta.complete(Success(true));
      await _dejarCorrer();

      verify(
        () => fcm.eliminarToken(
          authToken: TestAuthResponse.valid.accessToken,
          fcmToken: 'fcm-1',
        ),
      ).called(1);
      await bloc.close();
    });

    test('sin cierre de sesión, el alta de FCM no se deshace', () async {
      when(() => fcm.obtenerToken()).thenAnswer((_) async => 'fcm-1');
      when(() => fcm.obtenerTipoDispositivo()).thenReturn('android');
      when(
        () => fcm.registrarToken(
          authToken: any(named: 'authToken'),
          fcmToken: any(named: 'fcmToken'),
          mobileType: any(named: 'mobileType'),
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => Success(true));
      when(() => getEstadosDeCuenta.run())
          .thenAnswer((_) async => Error('sin red'));
      final bloc = crear();

      bloc.add(const MenuPrincipalInitialEvent());
      await _dejarCorrer();

      verifyNever(
        () => fcm.eliminarToken(
          authToken: any(named: 'authToken'),
          fcmToken: any(named: 'fcmToken'),
        ),
      );
      await bloc.close();
    });
  });

  group('FacturaBloc', () {
    test('las facturas que llegan después de cerrar sesión no se pintan',
        () async {
      final getFacturas = MockGetFacturasUseCase();
      final servidor = Completer<Resource<FacturaResponse>>();
      when(() => getFacturas.run()).thenAnswer((_) => servidor.future);
      final bloc =
          FacturaBloc(createMockFacturaUseCases(getFacturas: getFacturas));

      bloc.add(const FacturaRefreshEvent());
      await _dejarCorrer();
      bloc.add(const FacturaLimpiarSesionEvent());
      await _dejarCorrer();
      servidor.complete(
        Success(FacturaResponse(
          familia: 'Familia del que se fue',
          facturas: [],
          success: true,
          message: 'ok',
        )),
      );
      await _dejarCorrer();

      expect(bloc.state, FacturaState.initial());
      await bloc.close();
    });
  });

  group('EdoCtaPagadosBloc', () {
    test('un push de pago a medias no navega tras cerrar sesión', () async {
      final getPagados = MockGetEstadosDeCuentaPagadosUseCase();
      final servidor = Completer<Resource<EstadosDeCuentaResponse>>();
      when(() => getPagados.run()).thenAnswer((_) => servidor.future);
      final bloc = EdoCtaPagadosBloc(
        createMockEdoCtaPagadosUseCases(getEstadosDeCuentaPagados: getPagados),
        fcmPrimerPlanoStream: const Stream.empty(),
        fcmToqueStream: const Stream.empty(),
        getInitialMessage: () async => null,
      );

      bloc.add(const EdoCtaPagadosPushRecibidoEvent(alumnoId: 7));
      await _dejarCorrer();
      bloc.add(const EdoCtaPagadosLimpiarSesionEvent());
      await _dejarCorrer();
      servidor.complete(Success(_respuestaDe('Familia del que se fue')));
      await _dejarCorrer();

      expect(bloc.state.debeNavegar, isFalse);
      expect(bloc.state.alumnos, isNull);
      await bloc.close();
    });
  });

  group('NotificacionBloc', () {
    late MockGetNotificacionesUseCase getNotificaciones;
    late MockGetCountNoLeidasUseCase getCount;
    final List<int> globos = [];

    NotificacionBloc crear() => NotificacionBloc(
          createMockNotificacionUseCases(
            getNotificaciones: getNotificaciones,
            getCountNoLeidas: getCount,
          ),
          fcmForegroundStream: const Stream.empty(),
          fcmBackgroundTapStream: const Stream.empty(),
          getInitialMessage: () async => null,
          sincronizarBadge: (n) async => globos.add(n),
        );

    setUp(() {
      getNotificaciones = MockGetNotificacionesUseCase();
      getCount = MockGetCountNoLeidasUseCase();
      globos.clear();
    });

    test('el limpiado deja el contador en cero y apaga el globo', () async {
      when(() => getCount.run()).thenAnswer((_) async => Success(4));
      final bloc = crear();

      bloc.add(const ActualizarContadorEvent());
      await _dejarCorrer();
      expect(bloc.state.noLeidas, 4);

      bloc.add(const NotificacionLimpiarSesionEvent());
      await _dejarCorrer();

      expect(bloc.state.noLeidas, 0);
      expect(bloc.state.notificaciones, isEmpty);
      expect(globos.last, 0);
      await bloc.close();
    });

    test('el contador que llega después de cerrar sesión no se pinta',
        () async {
      final servidor = Completer<Resource<int>>();
      when(() => getCount.run()).thenAnswer((_) => servidor.future);
      final bloc = crear();

      bloc.add(const ActualizarContadorEvent());
      await _dejarCorrer();
      bloc.add(const NotificacionLimpiarSesionEvent());
      await _dejarCorrer();
      servidor.complete(Success(9));
      await _dejarCorrer();

      expect(bloc.state.noLeidas, 0);
      await bloc.close();
    });

    test('la lista que llega después de cerrar sesión no se pinta', () async {
      final lista = Completer<Resource<List<Notificacion>>>();
      when(() => getNotificaciones.run(page: any(named: 'page')))
          .thenAnswer((_) => lista.future);
      when(() => getCount.run()).thenAnswer((_) async => Success(3));
      final bloc = crear();

      bloc.add(const NotificacionInicialEvent());
      await _dejarCorrer();
      bloc.add(const NotificacionLimpiarSesionEvent());
      await _dejarCorrer();
      lista.complete(Success([TestNotificacion.noLeida]));
      await _dejarCorrer();

      expect(bloc.state.notificaciones, isEmpty);
      expect(bloc.state.noLeidas, 0);
      await bloc.close();
    });
  });

  group('LoginBloc', () {
    late MockLoginUseCase login;
    late MockGetUserSessionUseCase leerSesion;
    late LoginBloc bloc;

    setUp(() {
      login = MockLoginUseCase();
      leerSesion = MockGetUserSessionUseCase();
      final verificar = MockVerificarActualizacionUseCase();
      bloc = LoginBloc(
        AuthUseCases(
          login: login,
          saveUserSession: MockSaveUserSessionUseCase(),
          getUserSession: leerSesion,
          logout: MockLogoutUseCase(),
          cambiarContrasena: MockCambiarContrasenaUseCase(),
          recuperarContrasena: MockRecuperarContrasenaUseCase(),
          refrescarPerfil: MockRefrescarPerfilUseCase(),
        ),
        VersionUseCases(verificarActualizacion: verificar),
      );
    });

    tearDown(() => bloc.close());

    test(
        'tras cerrar sesión no recuerda usuario, contraseña ni la respuesta '
        'anterior', () async {
      bloc
        ..add(const EmailChanged(email: BlocForItem(value: 'CATutorA')))
        ..add(const PasswordChanged(password: BlocForItem(value: 'secreta')));
      await _dejarCorrer();
      expect(bloc.state.email.value, 'CATutorA');

      bloc.add(const LoginLimpiarSesion());
      await _dejarCorrer();

      // Los validadores leen estos `error`: con valor, el formulario vacío no
      // pasa y «Iniciar Sesión» ya no entra en la cuenta anterior.
      expect(bloc.state.email.value, isEmpty);
      expect(bloc.state.password.value, isEmpty);
      expect(bloc.state.email.error, isNotNull);
      expect(bloc.state.password.error, isNotNull);
      expect(bloc.state.response, isNull);
      expect(bloc.state.formKey, same(bloc.formKey));
      verifyNever(() => login.run(any(), any()));
    });

    test(
        'si nace en el propio cierre de sesión, no carga la sesión del que se '
        'va', () async {
      // Arrancar con sesión guardada no abre el login, así que el BLoC nace
      // en `CierreDeSesion` y su `create` lanza la carga inicial. La sesión
      // aún existe (el logout va después): sin la guarda, volvía a meter el
      // token del usuario que se va justo después del limpiado.
      final sesion = Completer<AuthResponse?>();
      when(() => leerSesion.run()).thenAnswer((_) => sesion.future);

      bloc.add(const LoginInitialEvent());
      await _dejarCorrer();
      bloc.add(const LoginLimpiarSesion());
      await _dejarCorrer();
      sesion.complete(TestAuthResponse.valid);
      await _dejarCorrer();

      expect(bloc.state.response, isNull);
      expect(bloc.state.formKey, same(bloc.formKey));
    });
  });
}
