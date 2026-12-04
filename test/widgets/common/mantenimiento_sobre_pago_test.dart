// Test de widget: el diálogo de mantenimiento NUNCA sale encima del pago.
//
// Decisión de Carlos del 2026-12-03 (encargo ENCARGO_MANTENIMIENTO_APP.md, en
// ArjiApp). Con la consulta cada 30 s al volver del segundo plano, es fácil que
// el mantenimiento se detecte cuando el tutor sale a copiar el código del banco
// y vuelve al WebView del pago. Bloquear ahí dejaría a medias un cobro que la
// pasarela sí podría completar. El diálogo espera a que `pago_webview` salga de
// la pila, aunque tenga encima un diálogo sin nombre (el «¿cancelar el pago?»).
//
// Igual que en `actualizacion_observer_test.dart`, el BLoC se crea dentro de
// cada prueba para que nazca en la zona `FakeAsync` de `testWidgets`.

import 'package:arjipagos/src/domain/models/version/EstadoActualizacion.dart';
import 'package:arjipagos/src/domain/useCases/version/VersionUseCases.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionEvent.dart';
import 'package:arjipagos/src/presentation/utils/AppNavigatorKey.dart';
import 'package:arjipagos/src/presentation/utils/RutaActualObserver.dart';
import 'package:arjipagos/src/presentation/widgets/ActualizacionObserver.dart';
import 'package:arjipagos/src/presentation/widgets/ActualizacionRequeridaDialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';

void main() {
  const mantenimiento = ResultadoActualizacion(
    estado: EstadoActualizacion.mantenimiento,
    mensaje: 'Estamos en mantenimiento',
  );

  /// Monta la app como `main.dart`: el observador en el `builder` y
  /// [rutaActualObserver] en `navigatorObservers`. Al arrancar no hay nada que
  /// avisar; el mantenimiento se mete después con el evento del login, que no
  /// consulta al servidor.
  Future<ActualizacionBloc> montarApp(WidgetTester tester) async {
    final mockVerificar = MockVerificarActualizacionUseCase();
    when(() => mockVerificar.run())
        .thenAnswer((_) async => ResultadoActualizacion.sinCambios);

    final sharedPref = MockSharedPref();
    when(() => sharedPref.read(any())).thenAnswer((_) async => null);
    when(() => sharedPref.save(any(), any())).thenAnswer((_) async {});

    final bloc = ActualizacionBloc(
      VersionUseCases(verificarActualizacion: mockVerificar),
      sharedPref,
    );

    await tester.pumpWidget(
      BlocProvider<ActualizacionBloc>.value(
        value: bloc,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [rutaActualObserver],
          builder: (context, child) => ActualizacionObserver(child: child!),
          routes: {
            '/': (_) => const Scaffold(body: Text('carrito')),
            RutaActualObserver.rutaPagoWebView: (_) =>
                const Scaffold(body: Text('pago')),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return bloc;
  }

  /// Deja correr la espera tras la navegación que cerró el pago.
  Future<void> asentar(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('sin pago en curso, el bloqueo sale en el acto', (tester) async {
    final bloc = await montarApp(tester);

    bloc.add(const ActualizacionBloqueoDetectadoEvent(mantenimiento));
    await asentar(tester);

    expect(find.byType(ActualizacionRequeridaDialog), findsOneWidget);
  });

  testWidgets(
      'con el pago en la pila espera, aunque haya un diálogo encima, '
      'y sale al cerrarlo', (tester) async {
    final bloc = await montarApp(tester);
    final navegador = appNavigatorKey.currentState!;

    navegador.pushNamed(RutaActualObserver.rutaPagoWebView);
    await tester.pumpAndSettle();
    // Un diálogo sin nombre encima del pago, como el «¿cancelar el pago?».
    showDialog<void>(
      context: appNavigatorKey.currentContext!,
      builder: (_) => const AlertDialog(content: Text('¿cancelar?')),
    );
    await tester.pumpAndSettle();
    expect(rutaActualObserver.pagoEnPila.value, isTrue);

    bloc.add(const ActualizacionBloqueoDetectadoEvent(mantenimiento));
    await asentar(tester);
    expect(find.byType(ActualizacionRequeridaDialog), findsNothing);

    // Se cierra el diálogo del pago: el WebView sigue en la pila.
    navegador.pop();
    await asentar(tester);
    expect(find.byType(ActualizacionRequeridaDialog), findsNothing);

    // Se cierra el pago: ahora sí.
    navegador.pop();
    await asentar(tester);
    expect(rutaActualObserver.pagoEnPila.value, isFalse);
    expect(find.byType(ActualizacionRequeridaDialog), findsOneWidget);
    expect(find.text('carrito'), findsOneWidget);
  });
}
