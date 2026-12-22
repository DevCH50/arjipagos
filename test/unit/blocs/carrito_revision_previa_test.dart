/// Tests de la **revisión previa al cobro**: antes de abrir Adquira se vuelve a
/// pedir la lista (encargo del 2026-12-19).
///
/// Adquira cobra sin preguntarle a nuestro servidor. Lo que no se puede romper
/// es que, ante cualquier duda, **`pagoData` quede en `null`**: es lo que abre
/// la pasarela.
library;

import 'dart:async';

import 'package:arjipagos/src/data/dataSource/local/SeleccionPagosStorage.dart';
import 'package:arjipagos/src/domain/models/EstadoDeCuenta.dart';
import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/models/OpenpayCheckout.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

const int _ciclo = TestEstadoDeCuenta.cicloActual;
const String _clave = 'seleccion_pagos_ef1';

/// Lo guardado en disco: los cargos 10 y 11 del alumno 1.
Map<String, dynamic> _guardado(List<int> ids) => {
  '$_ciclo': {'1': ids},
};

void main() {
  late MockSharedPref prefs;
  late MockGetUserSessionUseCase sesion;
  late MockGetEstadosDeCuentaUseCase lista;
  late MockOpenpayService openpay;

  setUp(() {
    prefs = MockSharedPref();
    sesion = MockGetUserSessionUseCase();
    lista = MockGetEstadosDeCuentaUseCase();
    openpay = MockOpenpayService();
    when(() => prefs.readMap(any())).thenAnswer((_) async => null);
    when(() => prefs.save(any(), any())).thenAnswer((_) async {});
    when(() => sesion.run()).thenAnswer((_) async => TestAuthResponse.valid);
  });

  CarritoBloc crear({int emisor = 1}) {
    final bloc = CarritoBloc(
      seleccionStorage: SeleccionPagosStorage(prefs, claveSeleccion: _clave),
      authUseCases: createMockAuthUseCases(getUserSession: sesion),
      edoCtaUseCases: createMockEdoCtaUseCases(getEstadosDeCuenta: lista),
      emisorFiscalId: emisor,
      openpayService: openpay,
    );
    addTearDown(bloc.close);
    return bloc;
  }

  void responde(Future<Resource<EstadosDeCuentaResponse>> Function() con) =>
      when(
        () => lista.run(emisorFiscalId: any(named: 'emisorFiscalId')),
      ).thenAnswer((_) => con());

  void respondeCargos(List<EstadoDeCuenta> pagos) =>
      responde(() async => Success(respuestaCon([alumnoConPagos(1, pagos)])));

  CarritoState elegidos({int emisor = 1}) => CarritoState(
    emisorFiscalActivo: emisor,
    alumnos: [
      alumnoConPagos(1, [
        pagoDePrueba(id: 10, emisorFiscalId: emisor),
        pagoDePrueba(id: 11, emisorFiscalId: emisor),
      ]),
    ],
    pagosSeleccionados: const {
      _ciclo: {
        1: [10, 11],
      },
    },
  );

  Future<CarritoState> pagar(CarritoBloc bloc) async {
    bloc.emit(elegidos());
    bloc.add(const CarritoPagarEvent());
    return bloc.stream.firstWhere((s) => !s.isProcesandoPago);
  }

  test('todo igual: abre Adquira, y consulta con su emisor', () async {
    respondeCargos([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]);

    final estado = await pagar(crear());

    expect(estado.avisoPrevio, isNull);
    expect((estado.pagoData!['params'] as Map)['importe'], '2000.00');
    verify(() => lista.run(emisorFiscalId: 1)).called(1);
  });

  test('un cargo quedó en «Solo caja»: no abre y saca solo ese', () async {
    respondeCargos([
      pagoDePrueba(id: 10),
      pagoDePrueba(id: 11, pagable: false),
    ]);

    final estado = await pagar(crear());

    expect(estado.pagoData, isNull);
    expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
    expect(estado.pagosSeleccionados, {
      _ciclo: {
        1: [10],
      },
    });
    expect(estado.totalAPagar, 1000);
    verify(() => prefs.save(_clave, _guardado([10]))).called(1);
  });

  test('un cargo ya no llega: no abre y lo saca', () async {
    respondeCargos([pagoDePrueba(id: 11)]);

    final estado = await pagar(crear());

    expect(estado.pagoData, isNull);
    expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
    expect(estado.cantidadPagos, 1);
  });

  test('ya no llega ninguno: no abre y el carrito queda vacío', () async {
    responde(() async => Success(EstadosDeCuentaResponse.vacio()));

    final estado = await pagar(crear());

    expect(estado.pagoData, isNull);
    expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
    expect(estado.pagosSeleccionados, isEmpty);
  });

  test('un cargo pasó a otro emisor: tampoco abre', () async {
    respondeCargos([
      pagoDePrueba(id: 10),
      pagoDePrueba(id: 11, emisorFiscalId: 2),
    ]);

    final estado = await pagar(crear());

    expect(estado.pagoData, isNull);
    expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
  });

  test('cambió el importe: enseña los dos totales; al continuar cobra el '
      'nuevo', () async {
    respondeCargos([pagoDePrueba(id: 10), pagoDePrueba(id: 11, total: 1250.5)]);
    final bloc = crear();

    final estado = await pagar(bloc);

    expect(estado.pagoData, isNull);
    expect(
      estado.avisoPrevio,
      const AvisoPrevioCobro(
        MotivoAvisoPrevio.importeCambio,
        totalAnterior: 2000,
        totalNuevo: 2250.5,
      ),
    );

    bloc.add(const CarritoPagarEvent());
    final segundo = await bloc.stream.firstWhere((s) => !s.isProcesandoPago);
    expect((segundo.pagoData!['params'] as Map)['importe'], '2250.50');
    // «Continuar» no se salta la revisión.
    verify(() => lista.run(emisorFiscalId: 1)).called(2);
  });

  test('la consulta falla: no abre y conserva el carrito', () async {
    responde(() async => Error<EstadosDeCuentaResponse>('Sin conexión'));

    final estado = await pagar(crear());

    expect(estado.pagoData, isNull);
    expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.sinVerificar);
    expect(estado.avisoPrevio!.detalle, 'Sin conexión');
    expect(estado.cantidadPagos, 2);
    verifyNever(() => prefs.save(any(), any()));
  });

  group('Mientras se consulta', () {
    late Completer<Resource<EstadosDeCuentaResponse>> pendiente;

    setUp(() {
      pendiente = Completer();
      responde(() => pendiente.future);
    });

    final respuesta = Success(
      respuestaCon([
        alumnoConPagos(1, [pagoDePrueba(id: 10), pagoDePrueba(id: 11)]),
      ]),
    );

    Future<CarritoBloc> empezarAPagar() async {
      final bloc = crear();
      bloc.emit(elegidos());
      bloc.add(const CarritoPagarEvent());
      await pumpEventQueue();
      expect(bloc.state.isProcesandoPago, isTrue);
      return bloc;
    }

    test('otro toque no lanza otro cobro, ni se quita ni se vacía', () async {
      final bloc = await empezarAPagar();
      bloc
        ..add(const CarritoPagarEvent())
        ..add(const CarritoQuitarPagoEvent(alumnoId: 1, pagoId: 11))
        ..add(const CarritoLimpiarEvent());
      await pumpEventQueue();
      pendiente.complete(respuesta);
      await pumpEventQueue();

      expect(bloc.state.cantidadPagos, 2);
      expect(bloc.state.pagoData, isNotNull);
      verify(() => lista.run(emisorFiscalId: 1)).called(1);
    });

    test('si sale del carrito, el pago no se abre después', () async {
      final bloc = await empezarAPagar();
      bloc.add(const CarritoAbandonarCobroEvent());
      await pumpEventQueue();
      pendiente.complete(respuesta);
      await pumpEventQueue();

      expect(bloc.state.pagoData, isNull);
      expect(bloc.state.isProcesandoPago, isFalse);
    });

    test('si se cierra la sesión, la respuesta tardía se descarta', () async {
      final bloc = await empezarAPagar();
      bloc.add(const CarritoLimpiarSesionEvent());
      await pumpEventQueue();
      pendiente.complete(respuesta);
      await pumpEventQueue();

      expect(bloc.state, const CarritoState());
    });
  });

  test('OpenPay: si sale del carrito, tampoco se abre después', () async {
    final pendiente = Completer<Resource<OpenpayCheckout>>();
    when(() => openpay.crearCargo(any())).thenAnswer((_) => pendiente.future);
    final bloc = crear(emisor: 2)..emit(elegidos(emisor: 2));
    bloc.add(const CarritoPagarEvent());
    await pumpEventQueue();
    bloc.add(const CarritoAbandonarCobroEvent());
    await pumpEventQueue();
    pendiente.complete(
      Success(
        const OpenpayCheckout(url: 'https://x', orderId: 'o', importe: 2000),
      ),
    );
    await pumpEventQueue();

    expect(bloc.state.pagoData, isNull);
  });

  group('Al abrir el carrito', () {
    Future<CarritoState> abrir() async {
      when(
        () => prefs.readMap(any()),
      ).thenAnswer((_) async => _guardado([10, 11]));
      final bloc = crear()..add(const CarritoInitialEvent());
      return bloc.stream.firstWhere((s) => !s.isLoading);
    }

    test('saca lo que ya no se puede pagar, también del disco', () async {
      respondeCargos([
        pagoDePrueba(id: 10),
        pagoDePrueba(id: 11, pagable: false),
      ]);

      final estado = await abrir();

      expect(estado.cantidadPagos, 1);
      expect(estado.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
      verify(() => prefs.save(_clave, _guardado([10]))).called(1);
    });

    test('sin cambios no avisa ni escribe nada', () async {
      respondeCargos([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]);

      final estado = await abrir();

      expect(estado.cantidadPagos, 2);
      expect(estado.avisoPrevio, isNull);
      verifyNever(() => prefs.save(any(), any()));
    });
  });
}
