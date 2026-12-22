/// Tests de los cargos **«Solo caja»** en la lista: se enseñan, pero no se
/// seleccionan, no suman y no estorban al resto (encargo del 2026-12-19).
library;

import 'package:arjipagos/src/data/dataSource/local/SeleccionPagosStorage.dart';
import 'package:arjipagos/src/domain/models/EstadoDeCuenta.dart';
import 'package:arjipagos/src/domain/utils/DepurarSeleccion.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/CarritoState.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListEvent.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListState.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/mocks.dart';
import '../helpers/test_data.dart';

const int _ciclo = TestEstadoDeCuenta.cicloActual;

void main() {
  group('Modelo', () {
    final Map<String, dynamic> json = pagoDePrueba(id: 1).toJson();

    test('lee pagable: false', () {
      expect(
        EstadoDeCuenta.fromJson({...json, 'pagable': false}).pagable,
        isFalse,
      );
    });

    test('si no llega, o llega null, es pagable: servidor anterior', () {
      expect(EstadoDeCuenta.fromJson(json).pagable, isTrue);
      expect(
        EstadoDeCuenta.fromJson({...json, 'pagable': null}).pagable,
        isTrue,
      );
    });

    test('sobrevive a la ida y vuelta', () {
      final pago = pagoDePrueba(id: 1, pagable: false);
      expect(EstadoDeCuenta.fromJson(pago.toJson()).pagable, isFalse);
    });
  });

  group('depurarSeleccion', () {
    test('quita los bloqueados y los que ya no llegan; el resto se queda', () {
      final alumnos = [
        alumnoConPagos(1, [
          pagoDePrueba(id: 10),
          pagoDePrueba(id: 11, pagable: false),
        ]),
        alumnoConPagos(2, [pagoDePrueba(id: 20, pagable: false)]),
      ];

      final resultado = depurarSeleccion({
        _ciclo: {
          1: [10, 11, 12],
          2: [20],
        },
      }, alumnos);

      expect(resultado, {
        _ciclo: {
          1: [10],
        },
      });
      expect(contarSeleccion(resultado), 1);
    });
  });

  group('Lista', () {
    late MockSharedPref prefs;
    late MockGetEstadosDeCuentaUseCase lista;

    setUp(() {
      prefs = MockSharedPref();
      lista = MockGetEstadosDeCuentaUseCase();
      when(() => prefs.readMap(any())).thenAnswer((_) async => null);
      when(() => prefs.save(any(), any())).thenAnswer((_) async {});
    });

    EdoCtaListBloc crear() {
      final bloc = EdoCtaListBloc(
        createMockEdoCtaUseCases(getEstadosDeCuenta: lista),
        SeleccionPagosStorage(prefs, claveSeleccion: 'seleccion_pagos_ef1'),
        emisorFiscalId: 1,
        fcmPrimerPlanoStream: const Stream.empty(),
        fcmToqueStream: const Stream.empty(),
      );
      addTearDown(bloc.close);
      return bloc;
    }

    EdoCtaListState con(List<EstadoDeCuenta> pagos, [List<int>? elegidos]) =>
        EdoCtaListState(
          alumnos: [alumnoConPagos(1, pagos)],
          pagosSeleccionados: elegidos == null
              ? const {}
              : {
                  _ciclo: {1: elegidos},
                },
        );

    Future<EdoCtaListBloc> tocar(EdoCtaListState estado, int pagoId) async {
      final bloc = crear()..emit(estado);
      bloc.add(EdoCtaTogglePagoEvent(alumnoId: 1, pagoId: pagoId));
      await pumpEventQueue();
      return bloc;
    }

    test('no se deja seleccionar, ni aunque no exija orden', () async {
      for (final diversos in [true, false]) {
        final bloc = await tocar(
          con([
            pagoDePrueba(id: 10, pagable: false, aceptaPagosDiversos: diversos),
          ]),
          10,
        );
        expect(bloc.state.pagosSeleccionados, isEmpty);
      }
    });

    test('el anterior al bloqueado se paga igual', () async {
      final bloc = await tocar(
        con([pagoDePrueba(id: 10), pagoDePrueba(id: 11, pagable: false)]),
        10,
      );
      expect(bloc.state.cantidadPagosSeleccionados, 1);
    });

    test('no cuenta como «el que sigue por pagar»', () async {
      final bloc = await tocar(
        con([pagoDePrueba(id: 10, pagable: false), pagoDePrueba(id: 11)]),
        11,
      );
      expect(bloc.state.cantidadPagosSeleccionados, 1);
    });

    test('nunca suma, ni en la lista ni en el carrito', () {
      final estado = con(
        [pagoDePrueba(id: 10), pagoDePrueba(id: 11, pagable: false)],
        [10, 11],
      );
      final carrito = CarritoState(
        alumnos: estado.alumnos,
        pagosSeleccionados: estado.pagosSeleccionados,
      );

      expect(estado.totalSeleccionado, 1000);
      expect(estado.cantidadPagosSeleccionados, 1);
      expect(carrito.totalAPagar, 1000);
      expect(carrito.referenciaPago, isNot(contains('11')));
    });

    test('al cargar, la selección guardada se depura', () async {
      when(() => prefs.readMap(any())).thenAnswer(
        (_) async => {
          '$_ciclo': {
            '1': [10, 11, 12],
          },
        },
      );
      when(() => lista.run(emisorFiscalId: 1)).thenAnswer(
        (_) async => Success(
          respuestaCon([
            alumnoConPagos(1, [
              pagoDePrueba(id: 10),
              pagoDePrueba(id: 11, pagable: false),
            ]),
          ]),
        ),
      );
      final bloc = crear()..add(const EdoCtaListInitialEvent());
      await pumpEventQueue();
      expect(bloc.state.pagosDe(_ciclo, 1), [10]);

      // Y no vuelve al releer el disco, que aún guarda los tres.
      bloc.add(const EdoCtaRecargarSeleccionEvent());
      await pumpEventQueue();
      expect(bloc.state.pagosDe(_ciclo, 1), [10]);
    });
  });
}
