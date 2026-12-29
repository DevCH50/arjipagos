/// Guardián: **un cobro abre un solo WebView**.
///
/// `pagoData` sigue en el estado mientras el WebView está abierto. Hasta el
/// 2026-12-29 el carrito navegaba con *cada* estado que lo llevara puesto: con
/// las relecturas automáticas habría abierto un segundo formulario de cobro.
library;

import 'dart:async';

import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/carrito_body.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart' show AlertDialog, MaterialApp, Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _Carrito extends MockBloc<CarritoEvent, CarritoState>
    implements CarritoBloc {}

void main() {
  late StreamController<CarritoState> estados;
  late int abiertos;
  final llave = GlobalKey<NavigatorState>();

  Future<void> montar(WidgetTester tester) async {
    final carrito = _Carrito();
    estados = StreamController<CarritoState>.broadcast();
    addTearDown(estados.close);
    whenListen(carrito, estados.stream, initialState: const CarritoState());
    abiertos = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: llave,
        home: BlocProvider<CarritoBloc>.value(
          value: carrito,
          child: const Scaffold(body: CarritoBody()),
        ),
        onGenerateRoute: (ajustes) {
          abiertos++;
          return PageRouteBuilder<void>(
            settings: ajustes,
            pageBuilder: (_, _, _) => const Text('pago'),
          );
        },
      ),
    );
  }

  /// Mapa nuevo en cada cobro, como hace el BLoC (sin `const`).
  Map<String, dynamic> cobro() => {
    'url': 'https://pago',
    'params': <String, String>{},
    'token': 't',
  };

  testWidgets('otros estados con el pago abierto no abren otro; pagar de nuevo '
      'sí', (tester) async {
    await montar(tester);
    final conPago = const CarritoState().copyWith(pagoData: cobro());
    estados.add(conPago);
    await tester.pumpAndSettle();
    expect(abiertos, 1);

    estados.add(conPago.copyWith(alumnos: []));
    estados.add(conPago.copyWith(mensajeExito: 'otra cosa'));
    await tester.pumpAndSettle();
    expect(abiertos, 1);

    llave.currentState!.pop();
    estados.add(conPago.copyWith(clearPagoData: true));
    await tester.pumpAndSettle();
    estados.add(const CarritoState().copyWith(pagoData: cobro()));
    await tester.pumpAndSettle();
    expect(abiertos, 2);
  });

  testWidgets('un aviso nuevo cambia el diálogo abierto, sin otro encima', (
    tester,
  ) async {
    await montar(tester);
    CarritoState aviso(double antes, double ahora) =>
        const CarritoState().copyWith(
          avisoPrevio: AvisoPrevioCobro(
            MotivoAvisoPrevio.importeActualizado,
            totalAnterior: antes,
            totalNuevo: ahora,
          ),
        );
    estados.add(aviso(2000, 2200));
    await tester.pumpAndSettle();
    expect(find.textContaining('2,200.00'), findsOneWidget);

    estados.add(aviso(2200, 2500));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('2,500.00'), findsOneWidget);
    expect(find.textContaining('2,000.00'), findsNothing);

    // Se cierra y el estado se limpia, como hace el BLoC: el siguiente abre otro.
    await tester.tap(find.text('Entendido'));
    estados.add(const CarritoState());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    estados.add(aviso(2500, 2600));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('el mismo error no se enseña dos veces', (tester) async {
    await montar(tester);
    final conError = const CarritoState().copyWith(errorMessage: 'Falló');
    estados.add(conError);
    await tester.pumpAndSettle();
    estados.add(conError.copyWith(alumnos: []));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
