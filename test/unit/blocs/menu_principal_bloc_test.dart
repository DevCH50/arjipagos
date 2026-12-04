/// Tests unitarios para MenuPrincipalBloc y MenuPrincipalState.
///
/// Verifica el comportamiento del BLoC del menú principal:
/// - Carga de datos de sesión y estados de cuenta
/// - Selección de items del menú
/// - Cierre de sesión
/// - Getter resumenAlumnos del estado
library;

import 'dart:async';

import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalBloc.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalEvent.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalState.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

void main() {
  late MenuPrincipalBloc bloc;
  late MockGetUserSessionUseCase mockGetUserSession;
  late MockGetEstadosDeCuentaUseCase mockGetEstadosDeCuenta;
  late MockLogoutUseCase mockLogout;
  late MockFcmService mockFcmService;
  late MockDispositivoStorage mockDispositivoStorage;

  final testAuthResponse = TestAuthResponse.valid;
  final testAlumnoActivo = TestAlumno.activo;
  final testAlumnoBaja = TestAlumno.baja;

  /// Crea una instancia del BLoC con los mocks configurados.
  MenuPrincipalBloc createBloc() {
    return MenuPrincipalBloc(
      createMockAuthUseCases(
        getUserSession: mockGetUserSession,
        logout: mockLogout,
      ),
      createMockEdoCtaUseCases(
        getEstadosDeCuenta: mockGetEstadosDeCuenta,
      ),
      mockFcmService,
      mockDispositivoStorage,
    );
  }

  setUp(() {
    // Arrange - configurar mocks antes de cada test
    mockGetUserSession = MockGetUserSessionUseCase();
    mockGetEstadosDeCuenta = MockGetEstadosDeCuentaUseCase();
    mockLogout = MockLogoutUseCase();
    mockFcmService = MockFcmService();
    mockDispositivoStorage = MockDispositivoStorage();
    when(() => mockDispositivoStorage.obtenerDeviceId())
        .thenAnswer((_) async => 'dev-1');
    // Stub obtenerToken para que _registrarTokenFcm no lance MissingStubError
    when(() => mockFcmService.obtenerToken()).thenAnswer((_) async => null);
    // Stub del stream de renovación de token: el BLoC lo escucha en su
    // constructor vía FcmService.onTokenRefresh (ya desacoplado de Firebase).
    when(() => mockFcmService.onTokenRefresh)
        .thenAnswer((_) => const Stream<String>.empty());
    // Inicializar bloc por defecto para que tearDown siempre funcione
    bloc = createBloc();
  });

  tearDown(() {
    bloc.close();
  });

  // ==========================================================================
  // TESTS DE MenuPrincipalState
  // ==========================================================================

  group('MenuPrincipalState', () {
    group('resumenAlumnos', () {
      test('devuelve "Sin alumnos" cuando la lista está vacía', () {
        // Arrange
        const estado = MenuPrincipalState(alumnos: []);

        // Act
        final resumen = estado.resumenAlumnos;

        // Assert
        expect(resumen, equals('Sin alumnos'));
      });

      test('devuelve singular con nombre cuando hay un solo alumno', () {
        // Arrange
        final estado = MenuPrincipalState(alumnos: [testAlumnoActivo]);

        // Act
        final resumen = estado.resumenAlumnos;

        // Assert - usa el campo `nombre` (María), no `alumno` (apellidos)
        expect(resumen, equals('1 alumno: María'));
      });

      test('devuelve plural con nombres separados por coma cuando hay dos alumnos', () {
        // Arrange
        final estado = MenuPrincipalState(
          alumnos: [testAlumnoActivo, testAlumnoBaja],
        );

        // Act
        final resumen = estado.resumenAlumnos;

        // Assert - usa `nombre` de cada alumno: 'María' y 'Pedro'
        expect(resumen, equals('2 alumnos: María, Pedro'));
      });

      test('usa el campo nombre y NO el campo alumno (apellidos en mayúsculas)', () {
        // Arrange
        final estado = MenuPrincipalState(alumnos: [testAlumnoActivo]);

        // Act
        final resumen = estado.resumenAlumnos;

        // Assert - no debe contener la cadena de apellidos en mayúsculas
        expect(resumen, isNot(contains('LOPEZ GARCIA MARIA')));
        expect(resumen, contains('María'));
      });
    });

    test('defaultMenuItems contiene los items de pagos y facturas', () {
      // Act
      final items = MenuPrincipalState.defaultMenuItems;

      // Assert
      // 'otros_pagos' son los pagos del emisor fiscal 2: van por otro contrato
      // de Adquira y a otra cuenta bancaria, así que tienen su propia entrada.
      // 'Calificar la app' ya no está aquí: se mudó a Configuraciones.
      expect(items, hasLength(4));
      expect(
        items.map((i) => i.id),
        containsAll([
          'pagos_pendientes',
          'otros_pagos',
          'pagos_realizados',
          'facturas',
        ]),
      );
    });

    test('cada item del menú apunta a su ruta', () {
      // Act
      final rutasPorId = {
        for (final item in MenuPrincipalState.defaultMenuItems)
          item.id: item.ruta,
      };

      // Assert: los pagos pendientes conservan la ruta original y los
      // realizados estrenan la suya, sin pisarse entre sí.
      expect(rutasPorId['pagos_pendientes'], equals('edo_cta'));
      expect(rutasPorId['otros_pagos'], equals('edo_cta_otros'));
      expect(rutasPorId['pagos_realizados'], equals('edo_cta_pagados'));
      expect(rutasPorId['facturas'], equals('facturas'));
    });

    test('todos los items del menú navegan a una ruta', () {
      // Desde que "Calificar la app" se mudó a Configuraciones, el menú ya no
      // tiene items especiales: MenuPrincipalPage solo sabe navegar.
      for (final item in MenuPrincipalState.defaultMenuItems) {
        expect(item.ruta, isNotNull, reason: item.id);
      }
    });
  });

  // ==========================================================================
  // TESTS DE MenuPrincipalBloc
  // ==========================================================================

  group('MenuPrincipalBloc', () {
    test('estado inicial es correcto', () {
      // Arrange & Act
      bloc = createBloc();

      // Assert
      expect(bloc.state.isLoading, isFalse);
      expect(bloc.state.alumnos, isEmpty);
      expect(bloc.state.menuItems, isEmpty);
      expect(bloc.state.nombreUsuario, isNull);
      expect(bloc.state.errorMessage, isNull);
      expect(bloc.state.selectedItemId, isNull);
    });

    // ========================================================================
    // MenuPrincipalInitialEvent
    // ========================================================================

    group('MenuPrincipalInitialEvent', () {
      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'emite isLoading=false sin error cuando getUserSession devuelve null (caso normal sin sesión)',
        setUp: () {
          when(() => mockGetUserSession.run()).thenAnswer((_) async => null);
        },
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuPrincipalInitialEvent()),
        expect: () => [
          // Estado de carga
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isTrue),
          // Sin sesión es un caso normal (SplashPage navega a login), no se emite error
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isFalse)
              .having((s) => s.errorMessage, 'errorMessage', isNull),
        ],
        verify: (_) {
          verify(() => mockGetUserSession.run()).called(1);
        },
      );

      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'carga usuario y alumnos cuando getUserSession y getEstadosDeCuenta son exitosos',
        setUp: () {
          when(() => mockGetUserSession.run())
              .thenAnswer((_) async => testAuthResponse);
          when(() => mockGetEstadosDeCuenta.run()).thenAnswer(
            (_) async => Success(
              EstadosDeCuentaResponse(
                familia: 'Familia López García',
                alumnos: [testAlumnoActivo],
                success: true,
                message: '',
              ),
            ),
          );
        },
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuPrincipalInitialEvent()),
        expect: () => [
          // Estado de carga
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isTrue),
          // Estado intermedio con datos de usuario cargados
          isA<MenuPrincipalState>()
              .having(
                (s) => s.nombreUsuario,
                'nombreUsuario',
                testAuthResponse.user.fullName,
              )
              .having(
                (s) => s.emailUsuario,
                'emailUsuario',
                testAuthResponse.user.email,
              )
              .having(
                (s) => s.menuItems,
                'menuItems',
                hasLength(MenuPrincipalState.defaultMenuItems.length),
              ),
          // Estado final con alumnos y familia cargados
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isFalse)
              .having((s) => s.familia, 'familia', 'Familia López García')
              .having((s) => s.alumnos, 'alumnos', hasLength(1))
              .having((s) => s.errorMessage, 'errorMessage', isNull),
        ],
        verify: (_) {
          verify(() => mockGetUserSession.run()).called(1);
          verify(() => mockGetEstadosDeCuenta.run()).called(1);
        },
      );

      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'carga usuario sin alumnos cuando getEstadosDeCuenta devuelve Error',
        setUp: () {
          when(() => mockGetUserSession.run())
              .thenAnswer((_) async => testAuthResponse);
          when(() => mockGetEstadosDeCuenta.run())
              .thenAnswer((_) async => Error('Error de conexión'));
        },
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuPrincipalInitialEvent()),
        expect: () => [
          // Estado de carga
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isTrue),
          // Estado intermedio con datos de usuario
          isA<MenuPrincipalState>()
              .having(
                (s) => s.nombreUsuario,
                'nombreUsuario',
                testAuthResponse.user.fullName,
              ),
          // Estado final: usuario cargado pero sin alumnos
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isFalse)
              .having((s) => s.alumnos, 'alumnos', isEmpty)
              .having((s) => s.familia, 'familia', isNull),
        ],
        verify: (_) {
          verify(() => mockGetUserSession.run()).called(1);
          verify(() => mockGetEstadosDeCuenta.run()).called(1);
        },
      );

      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'carga usuario sin alumnos cuando getEstadosDeCuenta lanza excepción',
        setUp: () {
          when(() => mockGetUserSession.run())
              .thenAnswer((_) async => testAuthResponse);
          when(() => mockGetEstadosDeCuenta.run())
              .thenThrow(Exception('Fallo de red inesperado'));
        },
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuPrincipalInitialEvent()),
        expect: () => [
          // Estado de carga
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isTrue),
          // Estado intermedio con datos de usuario
          isA<MenuPrincipalState>()
              .having((s) => s.nombreUsuario, 'nombreUsuario', isNotNull),
          // Estado final: cargado sin alumnos (excepción interna capturada)
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isFalse)
              .having((s) => s.alumnos, 'alumnos', isEmpty),
        ],
      );

      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'emite mensaje de error cuando getUserSession lanza excepción',
        setUp: () {
          when(() => mockGetUserSession.run())
              .thenThrow(Exception('Sin conexión'));
        },
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuPrincipalInitialEvent()),
        expect: () => [
          // Estado de carga
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isTrue),
          // Estado de error
          isA<MenuPrincipalState>()
              .having((s) => s.isLoading, 'isLoading', isFalse)
              // Mensaje legible, sin filtrar el detalle de la excepción.
              .having(
                (s) => s.errorMessage,
                'errorMessage',
                AppStrings.errorUnexpected,
              )
              .having(
                (s) => s.menuItems,
                'menuItems',
                hasLength(MenuPrincipalState.defaultMenuItems.length),
              ),
        ],
        verify: (_) {
          verify(() => mockGetUserSession.run()).called(1);
        },
      );
    });

    // ========================================================================
    // MenuItemSelected
    // ========================================================================

    group('MenuItemSelected', () {
      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'emite el itemId seleccionado y luego null para permitir re-selección',
        build: () => createBloc(),
        act: (bloc) => bloc.add(const MenuItemSelected(itemId: 'pagos')),
        expect: () => [
          // Primer emit: item seleccionado
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', 'pagos'),
          // Segundo emit: reset a null
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', isNull),
        ],
      );

      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'permite seleccionar el mismo item más de una vez',
        build: () => createBloc(),
        act: (bloc) {
          bloc.add(const MenuItemSelected(itemId: 'facturas'));
          bloc.add(const MenuItemSelected(itemId: 'facturas'));
        },
        expect: () => [
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', 'facturas'),
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', isNull),
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', 'facturas'),
          isA<MenuPrincipalState>()
              .having((s) => s.selectedItemId, 'selectedItemId', isNull),
        ],
      );
    });

    // ========================================================================
    // MenuPrincipalLimpiarSesion
    // ========================================================================

    group('MenuPrincipalLimpiarSesion', () {
      blocTest<MenuPrincipalBloc, MenuPrincipalState>(
        'vacía la familia del usuario anterior, que el copyWith no puede borrar',
        build: () => createBloc(),
        seed: () => const MenuPrincipalState(
          nombreUsuario: 'USUARIO ANTERIOR',
          familia: 'FAMILIA ANTERIOR',
        ),
        act: (bloc) => bloc.add(const MenuPrincipalLimpiarSesion()),
        expect: () => [const MenuPrincipalState()],
      );
    });

    // ========================================================================
    // REGISTRO DEL DISPOSITIVO EN EL BACKEND
    // ========================================================================

    group('registro del dispositivo', () {
      late StreamController<String> renovaciones;
      late MenuPrincipalBloc blocRegistro;

      /// Deja correr los `Future` sin `await` que lanza el BLoC.
      Future<void> dejarCorrer() async {
        for (int i = 0; i < 20; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      /// Las llamadas a `registrarToken`, con cualquier argumento.
      dynamic llamadasARegistrar() => verify(
            () => mockFcmService.registrarToken(
              authToken: any(named: 'authToken'),
              fcmToken: any(named: 'fcmToken'),
              mobileType: any(named: 'mobileType'),
              deviceId: any(named: 'deviceId'),
            ),
          );

      setUp(() {
        renovaciones = StreamController<String>();
        when(() => mockFcmService.onTokenRefresh)
            .thenAnswer((_) => renovaciones.stream);
        when(() => mockFcmService.obtenerToken())
            .thenAnswer((_) async => 'token-1');
        when(() => mockFcmService.obtenerTipoDispositivo())
            .thenReturn('android');
        when(
          () => mockFcmService.registrarToken(
            authToken: any(named: 'authToken'),
            fcmToken: any(named: 'fcmToken'),
            mobileType: any(named: 'mobileType'),
            deviceId: any(named: 'deviceId'),
          ),
        ).thenAnswer((_) async => Success(true));
        when(() => mockGetUserSession.run())
            .thenAnswer((_) async => testAuthResponse);
        when(() => mockGetEstadosDeCuenta.run())
            .thenAnswer((_) async => Error('sin red'));
        blocRegistro = createBloc();
      });

      tearDown(() async {
        await blocRegistro.close();
        await renovaciones.close();
      });

      test('manda el device_id del almacén', () async {
        blocRegistro.add(const MenuPrincipalInitialEvent());
        await dejarCorrer();

        verify(
          () => mockFcmService.registrarToken(
            authToken: any(named: 'authToken'),
            fcmToken: 'token-1',
            mobileType: 'android',
            deviceId: 'dev-1',
          ),
        ).called(1);
      });

      test('login y onTokenRefresh con el mismo token registran UNA vez',
          () async {
        // El SDK emite onTokenRefresh también en la primera generación del
        // token, así que tras un login pueden coincidir los dos caminos.
        blocRegistro.add(const MenuPrincipalInitialEvent());
        renovaciones.add('token-1');
        await dejarCorrer();

        llamadasARegistrar().called(1);
      });

      test('un token nuevo de verdad sí se registra', () async {
        blocRegistro.add(const MenuPrincipalInitialEvent());
        await dejarCorrer();
        renovaciones.add('token-2');
        await dejarCorrer();

        llamadasARegistrar().called(2);
      });

      test('tras cerrar sesión, el siguiente usuario vuelve a registrarse',
          () async {
        blocRegistro.add(const MenuPrincipalInitialEvent());
        await dejarCorrer();
        blocRegistro.add(const MenuPrincipalLimpiarSesion());
        blocRegistro.add(const MenuPrincipalInitialEvent());
        await dejarCorrer();

        llamadasARegistrar().called(2);
      });

      test('si el registro falla, el siguiente intento no se lo salta',
          () async {
        when(
          () => mockFcmService.registrarToken(
            authToken: any(named: 'authToken'),
            fcmToken: any(named: 'fcmToken'),
            mobileType: any(named: 'mobileType'),
            deviceId: any(named: 'deviceId'),
          ),
        ).thenAnswer((_) async => Error('sin red'));

        blocRegistro.add(const MenuPrincipalInitialEvent());
        await dejarCorrer();
        renovaciones.add('token-1');
        await dejarCorrer();

        llamadasARegistrar().called(2);
      });
    });
  });

  // ==========================================================================
  // PERFIL ACTUALIZADO DESDE /me
  // ==========================================================================

  group('MenuPrincipalPerfilActualizado', () {
    final User corregido = User.fromJson({
      ...TestUser.validJson,
      'email': 'nuevo@ejemplo.com',
      'full_name': 'Juan Corregido',
    });

    blocTest<MenuPrincipalBloc, MenuPrincipalState>(
      'pinta el nombre y el correo nuevos del mismo usuario',
      build: createBloc,
      seed: () => MenuPrincipalState(
        user: TestUser.valid,
        nombreUsuario: TestUser.valid.fullName,
        emailUsuario: TestUser.valid.email,
      ),
      act: (bloc) => bloc.add(MenuPrincipalPerfilActualizado(corregido)),
      verify: (bloc) {
        expect(bloc.state.nombreUsuario, 'Juan Corregido');
        expect(bloc.state.emailUsuario, 'nuevo@ejemplo.com');
        expect(bloc.state.user, same(corregido));
      },
    );

    blocTest<MenuPrincipalBloc, MenuPrincipalState>(
      'con el menú vacío (sin sesión) no pinta a nadie',
      build: createBloc,
      act: (bloc) => bloc.add(MenuPrincipalPerfilActualizado(corregido)),
      expect: () => <MenuPrincipalState>[],
    );
  });
}
