/// Tests de la **relectura silenciosa**: lo que pasa en la lista, en Pagos
/// Realizados y en el carrito cuando el colegio cambia un cargo.
///
/// Lo que no se puede romper: que no parpadee ni borre la selección, que un
/// fallo de red no abra diálogos, que una respuesta vieja no pise a una nueva y
/// que **nunca** se toque el carrito con un cobro en marcha.
library;

import 'dart:async';

import 'package:arjipagos/src/data/dataSource/local/SeleccionPagosStorage.dart';
import 'package:arjipagos/src/domain/models/EstadoDeCuenta.dart';
import 'package:arjipagos/src/domain/models/EstadosDeCuentaResponse.dart';
import 'package:arjipagos/src/domain/utils/DepurarSeleccion.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoBloc.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListState.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta_pagados/bloc/EdoCtaPagadosEvent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

const int _ciclo = TestEstadoDeCuenta.cicloActual;
const String _clave = 'seleccion_pagos_ef1';

typedef _Respuesta = Resource<EstadosDeCuentaResponse>;

Map<int, Map<int, List<int>>> _marcados(List<int> ids) => {
  _ciclo: {1: ids},
};

_Respuesta _con(List<EstadoDeCuenta> pagos) =>
    Success(respuestaCon([alumnoConPagos(1, pagos)]));

Future<void> _dejarCorrer() async {
  for (int i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late MockSharedPref prefs;
  late MockGetEstadosDeCuentaUseCase lista;

  /// Una petición por entrada, en orden; cada test la contesta cuando quiere.
  late List<Completer<_Respuesta>> peticiones;

  setUp(() {
    prefs = MockSharedPref();
    lista = MockGetEstadosDeCuentaUseCase();
    peticiones = [];
    when(() => prefs.save(any(), any())).thenAnswer((_) async {});
    when(() => prefs.readMap(any())).thenAnswer((_) async => null);
    when(
      () => lista.run(emisorFiscalId: any(named: 'emisorFiscalId')),
    ).thenAnswer((_) {
      peticiones.add(Completer<_Respuesta>());
      return peticiones.last.future;
    });
  });

  Future<void> responder(int n, _Respuesta con) async {
    peticiones[n].complete(con);
    await _dejarCorrer();
  }

  group('depurarSeleccion: huecos', () {
    Map<int, Map<int, List<int>>> depurar(
      List<int> ids,
      List<EstadoDeCuenta> pagos, {
      bool orden = true,
    }) => depurarSeleccion(_marcados(ids), [
      alumnoConPagos(1, pagos),
    ], exigeOrdenAscendente: orden);

    test('reactivan uno anterior: salen los que quedan detrás', () {
      final pagos = [for (final id in [9, 10, 11]) pagoDePrueba(id: id)];
      expect(depurar([10, 11], pagos), isEmpty);
    });

    test('un hueco en medio conserva los de delante', () {
      final pagos = [for (final id in [9, 10, 11]) pagoDePrueba(id: id)];
      expect(depurar([9, 11], pagos), _marcados([9]));
    });

    test('un cargo de OTRO concepto no hace hueco', () {
      final pagos = [
        pagoDePrueba(id: 9, pagoId: 7),
        pagoDePrueba(id: 10, pagoId: 8),
      ];
      expect(depurar([10], pagos), _marcados([10]));
    });

    test('ni uno en «Solo caja», ni si el emisor no exige orden, ni si el '
        'cargo va suelto', () {
      expect(
        depurar([10], [
          pagoDePrueba(id: 9, pagable: false),
          pagoDePrueba(id: 10),
        ]),
        _marcados([10]),
      );
      final dos = [pagoDePrueba(id: 9), pagoDePrueba(id: 10)];
      expect(depurar([10], dos, orden: false), _marcados([10]));
      final sueltos = [
        pagoDePrueba(id: 9, aceptaPagosDiversos: false),
        pagoDePrueba(id: 10, aceptaPagosDiversos: false),
      ];
      expect(depurar([10], sueltos), _marcados([10]));
    });

    test('un cargo que la lista ya no enseña sale', () {
      final pagos = [pagoDePrueba(id: 10, estaDisponibleEnInternet: false)];
      expect(depurar([10], pagos), isEmpty);
    });
  });

  group('lista', () {
    EdoCtaListBloc crear({bool cargada = true}) {
      final bloc = EdoCtaListBloc(
        createMockEdoCtaUseCases(getEstadosDeCuenta: lista),
        SeleccionPagosStorage(prefs, claveSeleccion: _clave),
        emisorFiscalId: 1,
        fcmPrimerPlanoStream: const Stream.empty(),
        fcmToqueStream: const Stream.empty(),
      );
      addTearDown(bloc.close);
      if (cargada) {
        bloc.emit(
          EdoCtaListState(
            alumnos: [
              alumnoConPagos(1, [pagoDePrueba(id: 10), pagoDePrueba(id: 11)]),
            ],
            pagosSeleccionados: _marcados([10, 11]),
          ),
        );
      }
      return bloc;
    }

    test('un bloqueo: se desmarca solo, sin esqueleto de carga', () async {
      final bloc = crear();
      final estados = <EdoCtaListState>[];
      bloc.stream.listen(estados.add);

      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      await responder(
        0,
        _con([pagoDePrueba(id: 10), pagoDePrueba(id: 11, pagable: false)]),
      );

      expect(estados.any((s) => s.isLoading), isFalse);
      expect(bloc.state.pagosSeleccionados, _marcados([10]));
      expect(bloc.state.alumnos!.first.estadoDeCuenta.last.pagable, isFalse);
    });

    test('lo que sale se quita también de lo guardado, sin escribir lo de '
        'memoria', () async {
      final bloc = crear();
      // En el carrito ya quitaron el 11: en memoria sigue, guardado no.
      when(() => prefs.readMap(any())).thenAnswer(
        (_) async => {
          '$_ciclo': {
            '1': [9, 10],
          },
        },
      );
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      await responder(0, _con([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]));

      verify(
        () => prefs.save(_clave, {
          '$_ciclo': {
            '1': [10],
          },
        }),
      ).called(1);

      bloc.add(const EdoCtaListLimpiarSesionEvent());
      await _dejarCorrer();
      verifyNever(() => prefs.save(any(), any()));
    });

    test('un fallo de red no cambia nada ni deja error', () async {
      final bloc = crear();
      final antes = bloc.state;
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      await responder(0, Error('Sin conexión'));
      expect(bloc.state, same(antes));
    });

    test('sin nada cargado no pide', () async {
      crear(cargada: false).add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      expect(peticiones, isEmpty);
    });

    test('varias señales mientras lee: UNA repetición', () async {
      final bloc = crear();
      for (int i = 0; i < 4; i++) {
        bloc.add(const EdoCtaListSincronizarEvent());
      }
      await _dejarCorrer();
      expect(peticiones, hasLength(1));

      await responder(0, _con([pagoDePrueba(id: 10)]));
      expect(peticiones, hasLength(2));
      await responder(1, _con([pagoDePrueba(id: 10)]));
      expect(peticiones, hasLength(2));
    });

    test('si el usuario recarga a la vez, la respuesta vieja se tira', () async {
      final bloc = crear();
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      bloc.add(const EdoCtaListRefreshEvent());
      await _dejarCorrer();

      await responder(1, _con([pagoDePrueba(id: 99)]));
      await responder(0, _con([pagoDePrueba(id: 10)]));

      expect(bloc.state.alumnos!.first.estadoDeCuenta.single.id, 99);
      expect(bloc.state.isLoading, isFalse);
    });

    test('una señal durante la carga se atiende al terminar', () async {
      final bloc = crear();
      bloc.add(const EdoCtaListRefreshEvent());
      await _dejarCorrer();
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      expect(peticiones, hasLength(1));

      await responder(0, _con([pagoDePrueba(id: 10)]));
      expect(peticiones, hasLength(2));
    });

    test('tras cerrar sesión no repinta, y la siguiente sesión sí relee',
        () async {
      final bloc = crear();
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      bloc.add(const EdoCtaListLimpiarSesionEvent());
      await _dejarCorrer();
      await responder(0, _con([pagoDePrueba(id: 10)]));
      expect(bloc.state.alumnos, isNull);

      bloc.add(const EdoCtaListRefreshEvent());
      await _dejarCorrer();
      await responder(1, _con([pagoDePrueba(id: 20)]));
      bloc.add(const EdoCtaListSincronizarEvent());
      await _dejarCorrer();
      expect(peticiones, hasLength(3));
    });
  });

  group('pagos realizados', () {
    test('relee sin cargar ni pedir navegar', () async {
      final pagados = MockGetEstadosDeCuentaPagadosUseCase();
      when(
        () => pagados.run(),
      ).thenAnswer((_) async => _con([pagoDePrueba(id: 10)]));
      final bloc = EdoCtaPagadosBloc(
        createMockEdoCtaPagadosUseCases(getEstadosDeCuentaPagados: pagados),
        fcmPrimerPlanoStream: const Stream.empty(),
        fcmToqueStream: const Stream.empty(),
        getInitialMessage: () async => null,
      );
      addTearDown(bloc.close);

      bloc.add(const EdoCtaPagadosSincronizarEvent());
      await _dejarCorrer();
      verifyNever(() => pagados.run());

      bloc.add(const EdoCtaPagadosInitialEvent());
      await _dejarCorrer();
      when(() => pagados.run()).thenAnswer((_) async => _con([]));
      final cargas = <bool>[];
      bloc.stream.listen((s) => cargas.add(s.isLoading));
      bloc.add(const EdoCtaPagadosSincronizarEvent());
      await _dejarCorrer();

      expect(bloc.state.cantidadPagos, 0);
      expect(cargas, [false]);
      expect(bloc.state.debeNavegar, isFalse);
    });
  });

  group('carrito', () {
    late MockGetUserSessionUseCase sesion;

    /// Carrito abierto con los cargos 10 y 11, ya cargado (petición 0).
    Future<CarritoBloc> abrir() async {
      sesion = MockGetUserSessionUseCase();
      when(() => sesion.run()).thenAnswer((_) async => TestAuthResponse.valid);
      when(() => prefs.readMap(any())).thenAnswer(
        (_) async => {
          '$_ciclo': {
            '1': [10, 11],
          },
        },
      );
      final bloc = CarritoBloc(
        seleccionStorage: SeleccionPagosStorage(prefs, claveSeleccion: _clave),
        authUseCases: createMockAuthUseCases(getUserSession: sesion),
        edoCtaUseCases: createMockEdoCtaUseCases(getEstadosDeCuenta: lista),
        emisorFiscalId: 1,
        openpayService: MockOpenpayService(),
      );
      addTearDown(bloc.close);
      bloc.add(const CarritoInitialEvent());
      await _dejarCorrer();
      await responder(0, _con([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]));
      expect(bloc.state.cantidadPagos, 2);
      expect(bloc.state.avisoPrevio, isNull);
      return bloc;
    }

    Future<void> sincronizar(
      CarritoBloc bloc,
      List<EstadoDeCuenta> pagos,
    ) async {
      bloc.add(const CarritoSincronizarEvent());
      await _dejarCorrer();
      await responder(peticiones.length - 1, _con(pagos));
    }

    test('cancelan uno: sale solo ese, se guarda y avisa', () async {
      final bloc = await abrir();
      await sincronizar(bloc, [pagoDePrueba(id: 10)]);

      expect(bloc.state.pagosSeleccionados, _marcados([10]));
      expect(
        bloc.state.avisoPrevio!.motivo,
        MotivoAvisoPrevio.cargosCambiaron,
      );
      verify(
        () => prefs.save(_clave, {
          '$_ciclo': {
            '1': [10],
          },
        }),
      ).called(1);
    });

    test('cambia un importe: avisa con los dos totales', () async {
      final bloc = await abrir();
      await sincronizar(bloc, [
        pagoDePrueba(id: 10),
        pagoDePrueba(id: 11, total: 1200),
      ]);
      final aviso = bloc.state.avisoPrevio!;
      expect(aviso.motivo, MotivoAvisoPrevio.importeActualizado);
      expect((aviso.totalAnterior, aviso.totalNuevo), (2000, 2200));
    });

    test('nada cambia: no avisa', () async {
      final bloc = await abrir();
      await sincronizar(bloc, [pagoDePrueba(id: 10), pagoDePrueba(id: 11)]);
      expect(bloc.state.avisoPrevio, isNull);
    });

    test('dos cambios seguidos: el segundo avisa al cerrar el primero',
        () async {
      final bloc = await abrir();
      await sincronizar(bloc, [pagoDePrueba(id: 10)]);
      bloc.add(const CarritoAvisoAtendidoEvent());
      await _dejarCorrer();
      expect(bloc.state.avisoPrevio, isNull);
      await sincronizar(bloc, []);
      expect(bloc.state.cantidadPagos, 0);
      expect(bloc.state.avisoPrevio, isNotNull);
    });

    test('otro cambio con el aviso abierto lo pone al día', () async {
      final bloc = await abrir();
      List<EstadoDeCuenta> con(double total) => [
        pagoDePrueba(id: 10),
        pagoDePrueba(id: 11, total: total),
      ];
      await sincronizar(bloc, con(1200));
      await sincronizar(bloc, con(1500));
      final aviso = bloc.state.avisoPrevio!;
      expect((aviso.totalAnterior, aviso.totalNuevo), (2200, 2500));

      // Que salga un cargo manda sobre el importe, y no al revés.
      await sincronizar(bloc, [pagoDePrueba(id: 10)]);
      expect(bloc.state.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
      await sincronizar(bloc, [pagoDePrueba(id: 10, total: 700)]);
      expect(bloc.state.avisoPrevio!.motivo, MotivoAvisoPrevio.cargosCambiaron);
      expect(bloc.state.totalAPagar, 700);
    });

    test('con el pago abierto no pide ni cambia nada', () async {
      final bloc = await abrir();
      bloc.add(const CarritoPagarEvent());
      await _dejarCorrer();
      await responder(1, _con([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]));
      final conPago = bloc.state;
      expect(conPago.pagoData, isNotNull);

      bloc.add(const CarritoSincronizarEvent());
      await _dejarCorrer();
      expect(peticiones, hasLength(2));
      expect(bloc.state, same(conPago));
    });

    test('pulsa «Pagar» mientras relee: la relectura no toca el cobro',
        () async {
      final bloc = await abrir();
      bloc.add(const CarritoSincronizarEvent());
      await _dejarCorrer();
      bloc.add(const CarritoPagarEvent());
      await _dejarCorrer();

      await responder(1, _con([]));
      expect(bloc.state.cantidadPagos, 2);
      expect(bloc.state.isProcesandoPago, isTrue);

      await responder(2, _con([pagoDePrueba(id: 10), pagoDePrueba(id: 11)]));
      expect(bloc.state.pagoData, isNotNull);
    });

    test('con la pantalla cerrada no pide', () async {
      final bloc = await abrir();
      bloc.add(const CarritoAbandonarCobroEvent());
      bloc.add(const CarritoSincronizarEvent());
      await _dejarCorrer();
      expect(peticiones, hasLength(1));
    });
  });
}
