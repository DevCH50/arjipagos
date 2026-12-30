/// El login con el teclado abierto en una pantalla pequeña.
///
/// Hasta la 1.0.38 la pantalla bajaba siempre hasta el final al salir el
/// teclado: en 360 × 640 el campo «Usuario» quedaba fuera de la vista y se
/// escribía a ciegas. Visto en Android 7 el 2026-12-30.
library;

import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionEvent.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionState.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/LoginPage.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginBloc.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginEvent.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginState.dart';
import 'package:arjipagos/src/presentation/widgets/PrimaryElevatedButton.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockLoginBloc extends MockBloc<LoginEvent, LoginState>
    implements LoginBloc {}

class _MockActualizacionBloc
    extends MockBloc<ActualizacionEvent, ActualizacionState>
    implements ActualizacionBloc {}

/// Barra de estado y teclado del Nexus 5 con Android 7, en dp.
const double _barraDeEstado = 24;
const double _teclado = 263;

Future<void> _montar(WidgetTester tester, Size tamano) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = tamano;
  tester.view.padding = const FakeViewPadding(top: _barraDeEstado);
  addTearDown(tester.view.reset);

  final login = _MockLoginBloc();
  whenListen(
    login,
    const Stream<LoginState>.empty(),
    initialState: const LoginState(),
  );

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<LoginBloc>.value(value: login),
        BlocProvider<ActualizacionBloc>.value(value: _MockActualizacionBloc()),
      ],
      child: const MaterialApp(home: LoginPage()),
    ),
  );
  await tester.pump();
}

Finder _campo(String etiqueta) => find.widgetWithText(TextFormField, etiqueta);

/// Toca el campo y, como en el teléfono, el teclado sale después.
Future<void> _tocar(WidgetTester tester, String etiqueta) async {
  await tester.ensureVisible(_campo(etiqueta));
  await tester.tap(_campo(etiqueta));
  await tester.pump();
  tester.view.viewInsets = const FakeViewPadding(bottom: _teclado);
  await tester.pumpAndSettle();
}

void _seVeEntero(WidgetTester tester, Finder que, Size tamano) {
  final Rect caja = tester.getRect(que);
  expect(caja.top, greaterThanOrEqualTo(_barraDeEstado - 0.5));
  expect(caja.bottom, lessThanOrEqualTo(tamano.height - _teclado + 0.5));
}

void main() {
  const pequena = Size(360, 640);
  final boton = find.byType(PrimaryElevatedButton);

  for (final tamano in const [pequena, Size(320, 568), Size(360, 780)]) {
    testWidgets('$tamano: el campo que se toca queda a la vista', (tester) async {
      await _montar(tester, tamano);

      await _tocar(tester, AppStrings.loginUsername);
      _seVeEntero(tester, _campo(AppStrings.loginUsername), tamano);

      await _tocar(tester, AppStrings.loginPassword);
      _seVeEntero(tester, _campo(AppStrings.loginPassword), tamano);
      _seVeEntero(tester, boton, tamano);
    });
  }

  testWidgets('al pasar a la contraseña con el teclado abierto se ve el botón',
      (tester) async {
    await _montar(tester, pequena);
    await _tocar(tester, AppStrings.loginUsername);

    // Como el «siguiente» del teclado: cambia el foco sin cerrarlo.
    FocusManager.instance.primaryFocus!.nextFocus();
    await tester.pumpAndSettle();

    _seVeEntero(tester, _campo(AppStrings.loginPassword), pequena);
    _seVeEntero(tester, boton, pequena);
  });

  testWidgets('salir del login con el teclado abierto no deja nada escuchando',
      (tester) async {
    await _montar(tester, pequena);
    await _tocar(tester, AppStrings.loginUsername);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TextField(autofocus: true))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
