/// Tests de `SesionObserver`: el servidor manda sobre la sesión del teléfono.
///
/// Se monta como en `main.dart` —en el `builder` del `MaterialApp`, con
/// `appNavigatorKey`— sobre una pila «menú», y se le inyectan los `401` por un
/// stream propio. El cierre de sesión es un contador: el de verdad ya tiene sus
/// tests (`limpiar_sesion_descarta_cargas_test.dart`).
library;

import 'dart:async';

import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/presentation/pages/biometria/bloc/BiometriaBloc.dart';
import 'package:arjipagos/src/presentation/pages/biometria/bloc/BiometriaEvent.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalBloc.dart';
import 'package:arjipagos/src/presentation/pages/menu_principal/bloc/MenuPrincipalEvent.dart';
import 'package:arjipagos/src/presentation/utils/AppNavigatorKey.dart';
import 'package:arjipagos/src/presentation/widgets/SesionObserver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

class _MockMenu extends Mock implements MenuPrincipalBloc {}

class _MockBiometria extends Mock implements BiometriaBloc {}

void main() {
  final String tokenActual = TestAuthResponse.valid.accessToken;

  late StreamController<String> revocados;
  late MockGetUserSessionUseCase leerSesion;
  late MockRefrescarPerfilUseCase refrescar;
  late _MockMenu menu;
  late _MockBiometria biometria;
  late int cierres;

  setUpAll(() {
    registerFallbackValue(const MenuPrincipalInitialEvent());
    registerFallbackValue(const BiometriaSesionAbandonada());
  });

  setUp(() {
    revocados = StreamController<String>.broadcast();
    leerSesion = MockGetUserSessionUseCase();
    refrescar = MockRefrescarPerfilUseCase();
    when(() => leerSesion.run())
        .thenAnswer((_) async => TestAuthResponse.valid);
    when(() => refrescar.run()).thenAnswer((_) async => null);
    menu = _MockMenu();
    when(() => menu.stream).thenAnswer((_) => const Stream.empty());
    biometria = _MockBiometria();
    when(() => biometria.stream).thenAnswer((_) => const Stream.empty());
    cierres = 0;
  });

  tearDown(() => revocados.close());

  Future<void> montar(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<MenuPrincipalBloc>.value(value: menu),
          BlocProvider<BiometriaBloc>.value(value: biometria),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          restorationScopeId: 'app',
          initialRoute: 'menu',
          routes: {
            'menu': (_) => const Scaffold(body: Text('menu')),
            'login': (_) => const Scaffold(body: Text('login')),
          },
          builder: (context, child) => SesionObserver(
            tokensRevocados: revocados.stream,
            authUseCases: createMockAuthUseCases(
              getUserSession: leerSesion,
              refrescarPerfil: refrescar,
            ),
            cerrarSesion: (_) async => cierres++,
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('401', () {
    testWidgets('del token de la sesión: cierra, va al login y lo explica',
        (tester) async {
      await montar(tester);

      revocados.add(tokenActual);
      await tester.pumpAndSettle();

      expect(cierres, 1);
      expect(find.text('login'), findsOneWidget);
      expect(find.text('menu', skipOffstage: false), findsNothing);
      expect(find.text(AppStrings.sesionTerminadaTitulo), findsOneWidget);
      verify(() => biometria.add(const BiometriaSesionAbandonada())).called(1);

      await tester.tap(find.text(AppStrings.accept));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.sesionTerminadaTitulo), findsNothing);
    });

    testWidgets('de otra sesión (respuesta tardía): no echa a nadie',
        (tester) async {
      await montar(tester);

      revocados.add('token-de-la-sesion-anterior');
      await tester.pumpAndSettle();

      expect(cierres, 0);
      expect(find.text('menu'), findsOneWidget);
    });

    testWidgets('sin sesión guardada: no hace nada', (tester) async {
      when(() => leerSesion.run()).thenAnswer((_) async => null);
      await montar(tester);

      revocados.add(tokenActual);
      await tester.pumpAndSettle();

      expect(cierres, 0);
    });

    testWidgets('varios 401 a la vez: un solo cierre y un solo aviso',
        (tester) async {
      await montar(tester);

      revocados
        ..add(tokenActual)
        ..add(tokenActual)
        ..add(tokenActual);
      await tester.pumpAndSettle();

      expect(cierres, 1);
      expect(find.text(AppStrings.sesionTerminadaTitulo), findsOneWidget);
    });
  });

  group('Perfil desde /me', () {
    testWidgets('al arrancar lo pide y se lo pasa al menú', (tester) async {
      final User corregido = User.fromJson(
        {...TestUser.validJson, 'full_name': 'Juan Corregido'},
      );
      when(() => refrescar.run()).thenAnswer((_) async => corregido);

      await montar(tester);

      verify(() => refrescar.run()).called(1);
      verify(() => menu.add(MenuPrincipalPerfilActualizado(corregido)))
          .called(1);
    });

    testWidgets('sin cambios (o sin red) no molesta al menú', (tester) async {
      await montar(tester);

      verify(() => refrescar.run()).called(1);
      verifyNever(() => menu.add(any()));
    });

    testWidgets('al volver del segundo plano respeta los 30 s', (tester) async {
      await montar(tester);
      clearInteractions(refrescar);

      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      verifyNever(() => refrescar.run());
    });
  });
}
