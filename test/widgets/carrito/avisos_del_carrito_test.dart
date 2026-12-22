/// Los diálogos del carrito: los de la revisión previa a Adquira y el de un
/// cobro de OpenPay que no se pudo crear.
library;

import 'dart:async';

import 'package:arjipagos/injection.dart';
import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/di/RegistroEmisores.dart';
import 'package:arjipagos/src/domain/models/ErrorCobroOpenpay.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/pages/carrito/widgets/carrito_body.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Carrito extends MockBloc<CarritoEvent, CarritoState>
    implements CarritoBloc {}

class _Listas extends Mock implements EdoCtaListBlocPorEmisor {}

class _Lista extends Mock implements EdoCtaListBloc {}

void main() {
  late _Carrito carrito;
  late _Lista lista;
  late StreamController<CarritoState> estados;

  setUp(() {
    carrito = _Carrito();
    lista = _Lista();
    estados = StreamController<CarritoState>.broadcast();
    addTearDown(estados.close);
    whenListen(carrito, estados.stream, initialState: const CarritoState());
    final listas = _Listas();
    when(() => listas.de(any())).thenReturn(lista);
    locator.registerSingleton<EdoCtaListBlocPorEmisor>(listas);
  });

  tearDown(() => locator.reset());

  Future<void> montar(
    WidgetTester tester,
    CarritoState estado, {
    double escala = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: BlocProvider<CarritoBloc>.value(
          value: carrito,
          child: const Scaffold(body: CarritoBody()),
        ),
      ),
    );
    estados.add(estado);
    await tester.pumpAndSettle();
  }

  CarritoState aviso(MotivoAvisoPrevio motivo) => CarritoState(
    avisoPrevio: AvisoPrevioCobro(
      motivo,
      totalAnterior: 2000,
      totalNuevo: 2250.5,
      detalle: 'Sin conexión',
    ),
  );

  testWidgets('importe cambiado: enseña los dos y «Continuar» vuelve a pagar', (
    tester,
  ) async {
    await montar(tester, aviso(MotivoAvisoPrevio.importeCambio));
    expect(find.textContaining(r'$2,000.00'), findsOneWidget);
    expect(find.textContaining(r'$2,250.50'), findsOneWidget);

    await tester.tap(find.text(AppStrings.carritoContinuarPago));
    await tester.pumpAndSettle();
    verify(() => carrito.add(const CarritoPagarEvent())).called(1);
  });

  testWidgets('importe cambiado: «Cancelar» no paga', (tester) async {
    await montar(tester, aviso(MotivoAvisoPrevio.importeCambio));
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    verifyNever(() => carrito.add(const CarritoPagarEvent()));
  });

  testWidgets('sin verificar: ofrece «Reintentar»', (tester) async {
    await montar(tester, aviso(MotivoAvisoPrevio.sinVerificar));
    expect(find.textContaining('Sin conexión'), findsOneWidget);
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    verify(() => carrito.add(const CarritoPagarEvent())).called(1);
  });

  testWidgets('cargos cambiados: refresca la lista SIN borrar la selección, y '
      'el aviso sale una sola vez', (tester) async {
    final estado = aviso(MotivoAvisoPrevio.cargosCambiaron);
    await montar(tester, estado);
    expect(find.text(AppStrings.carritoCargosCambiaron), findsOneWidget);
    verify(() => lista.add(const EdoCtaListInitialEvent())).called(1);
    verifyNever(() => lista.add(const EdoCtaListRefreshEvent()));

    await tester.tap(find.text(AppStrings.understood));
    await tester.pumpAndSettle();
    estados.add(estado.copyWith(pagosSeleccionados: {}, isLoading: false));
    estados.add(estado.copyWith(mensajeExito: 'otra cosa'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final motivo in MotivoAvisoPrevio.values) {
    testWidgets('${motivo.name} no desborda en 320x568 con letra x2', (
      tester,
    ) async {
      await montar(tester, aviso(motivo), escala: 2);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('422 de OpenPay: ni tocar fuera ni el botón atrás se saltan la '
      'recarga', (tester) async {
    await montar(
      tester,
      const CarritoState(
        emisorFiscalActivo: 2,
        errorMessage: 'Se pagan en la escuela: COLEGIATURA DICIEMBRE.',
        motivoFallo: MotivoFalloCobro.cargosDesactualizados,
      ),
    );

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('COLEGIATURA DICIEMBRE'), findsOneWidget);
    verifyNever(() => carrito.add(const CarritoLimpiarEvent()));
  });
}
