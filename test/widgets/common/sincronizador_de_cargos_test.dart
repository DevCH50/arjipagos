/// Tests de `SincronizadorDeCargos`: **cuándo** se releen los cargos.
///
/// Se monta como en `main.dart`, en el `builder` y con [rutaActualObserver], y
/// los push se meten por un stream propio.
library;

import 'dart:async';

import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosEvent.dart';
import 'package:arjipagos/src/presentation/utils/AppNavigatorKey.dart';
import 'package:arjipagos/src/presentation/utils/RutaActualObserver.dart';
import 'package:arjipagos/src/presentation/widgets/SincronizadorDeCargos.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show MaterialApp;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

class _Lista extends Mock implements EdoCtaListBloc {}

class _Carrito extends Mock implements CarritoBloc {}

class _Pagados extends Mock implements EdoCtaPagadosBloc {}

class _Listas extends Mock implements EdoCtaListBlocPorEmisor {}

class _Carritos extends Mock implements CarritoBlocPorEmisor {}

void main() {
  late StreamController<RemoteMessage> push;
  late List<_Lista> listas;
  late _Carrito carrito;
  late _Pagados pagados;
  late MockGetUserSessionUseCase sesion;

  setUp(() {
    push = StreamController<RemoteMessage>.broadcast();
    addTearDown(push.close);
    listas = [_Lista(), _Lista()];
    carrito = _Carrito();
    pagados = _Pagados();
    when(() => pagados.stream).thenAnswer((_) => const Stream.empty());
    sesion = MockGetUserSessionUseCase();
    when(() => sesion.run()).thenAnswer((_) async => TestAuthResponse.valid);
    final registroListas = _Listas();
    when(() => registroListas.todos).thenReturn(listas);
    final registroCarritos = _Carritos();
    when(() => registroCarritos.todos).thenReturn([carrito]);
    locator.registerSingleton<EdoCtaListBlocPorEmisor>(registroListas);
    locator.registerSingleton<CarritoBlocPorEmisor>(registroCarritos);
  });

  tearDown(() => locator.reset());

  Future<void> montar(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<EdoCtaPagadosBloc>.value(
        value: pagados,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [rutaActualObserver],
          builder: (context, child) => SincronizadorDeCargos(
            mensajes: push.stream,
            authUseCases: createMockAuthUseCases(getUserSession: sesion),
            child: child!,
          ),
          routes: {
            '/': (_) => const Text('carrito'),
            RutaActualObserver.rutaPagoWebView: (_) => const Text('pago'),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void senal([Map<String, String> extra = const {}]) => push.add(
    RemoteMessage(
      data: {'campania': 'estado_cuenta', 'accion': 'refrescar', ...extra},
    ),
  );

  Future<void> pasan(WidgetTester tester, Duration tiempo) async {
    await tester.pump();
    await tester.pump(tiempo);
    await tester.pump();
  }

  const medio = Duration(milliseconds: 500);

  void esperaRelecturas(int veces) {
    for (final lista in listas) {
      if (veces == 0) {
        verifyNever(() => lista.add(const EdoCtaListSincronizarEvent()));
      } else {
        verify(
          () => lista.add(const EdoCtaListSincronizarEvent()),
        ).called(veces);
      }
    }
  }

  testWidgets('varias señales seguidas: una relectura de todos los emisores, '
      'el carrito y los pagados', (tester) async {
    await montar(tester);
    senal();
    senal();
    senal();
    await pasan(tester, medio);

    esperaRelecturas(1);
    verify(() => carrito.add(const CarritoSincronizarEvent())).called(1);
    verify(() => pagados.add(const EdoCtaPagadosSincronizarEvent())).called(1);
  });

  testWidgets('otros push no releen', (tester) async {
    await montar(tester);
    for (final data in [
      {'campania': 'pago', 'accion': 'pago_exitoso'},
      {'campania': 'perfil', 'accion': 'refrescar'},
      {'campania': 'estado_cuenta'},
      <String, String>{},
    ]) {
      push.add(RemoteMessage(data: data));
    }
    await pasan(tester, medio);
    esperaRelecturas(0);
  });

  testWidgets('con el pago abierto espera, y relee UNA vez al salir', (
    tester,
  ) async {
    await montar(tester);
    appNavigatorKey.currentState!.pushNamed(RutaActualObserver.rutaPagoWebView);
    await tester.pumpAndSettle();
    senal();
    await pasan(tester, const Duration(minutes: 5));
    esperaRelecturas(0);

    appNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await pasan(tester, medio);
    esperaRelecturas(1);
  });

  testWidgets('sin sesión no relee', (tester) async {
    when(() => sesion.run()).thenAnswer((_) async => null);
    await montar(tester);
    senal();
    await pasan(tester, medio);
    esperaRelecturas(0);
    verifyNever(() => pagados.add(const EdoCtaPagadosSincronizarEvent()));
  });

  testWidgets('con dispersión espera como mucho lo pedido, y una señal normal '
      'la adelanta', (tester) async {
    await montar(tester);
    senal({'dispersion_s': '99999'});
    senal();
    await pasan(tester, medio);
    esperaRelecturas(1);

    senal({'dispersion_s': '99999'});
    await pasan(tester, const Duration(seconds: 121));
    esperaRelecturas(1);
  });

  testWidgets('al volver del segundo plano relee, pero no tras un diálogo del '
      'sistema', (tester) async {
    await montar(tester);
    final binding = tester.binding;

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pasan(tester, const Duration(seconds: 11));
    esperaRelecturas(0);

    for (final estado in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(estado);
    }
    await pasan(tester, const Duration(seconds: 11));
    esperaRelecturas(1);
  });
}
