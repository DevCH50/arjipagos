/// El renglón de un cargo «Solo caja»: candado, motivo a la vista y sin casilla.
library;

import 'package:arjipagos/src/core/constants/app_strings.dart';
import 'package:arjipagos/src/core/theme/app_theme.dart';
import 'package:arjipagos/src/data/dataSource/local/SeleccionPagosStorage.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/bloc/EdoCtaListBloc.dart';
import 'package:arjipagos/src/presentation/pages/edo_cta/widgets/pagos_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';
import '../../helpers/test_data.dart';

void main() {
  Future<void> montar(
    WidgetTester tester, {
    double ancho = 360,
    double escala = 1,
    bool oscuro = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(ancho, 900);
    addTearDown(tester.view.reset);
    final prefs = MockSharedPref();
    when(() => prefs.readMap(any())).thenAnswer((_) async => null);
    final bloc = EdoCtaListBloc(
      createMockEdoCtaUseCases(),
      SeleccionPagosStorage(prefs, claveSeleccion: 'seleccion_pagos_ef1'),
      emisorFiscalId: 1,
      fcmPrimerPlanoStream: const Stream.empty(),
      fcmToqueStream: const Stream.empty(),
    );
    addTearDown(bloc.close);
    final pagos = [pagoDePrueba(id: 10), pagoDePrueba(id: 11, pagable: false)];

    await tester.pumpWidget(
      MaterialApp(
        theme: oscuro ? AppTheme.dark : AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(ancho, 900),
            textScaler: TextScaler.linear(escala),
          ),
          child: BlocProvider<EdoCtaListBloc>.value(
            value: bloc,
            child: Scaffold(
              body: SingleChildScrollView(
                child: PagosList(
                  alumno: alumnoConPagos(1, pagos),
                  pagos: pagos,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('candado y motivo en el bloqueado; casilla en el otro', (
    tester,
  ) async {
    await montar(tester);

    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.text(AppStrings.edoCtaPagoEnEscuela), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
  });

  testWidgets('el lector de pantalla lee el motivo una sola vez', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await montar(tester);

    final etiqueta = tester
        .getSemantics(find.text(AppStrings.edoCtaPagoEnEscuela))
        .label;
    expect(AppStrings.edoCtaPagoEnEscuela.allMatches(etiqueta).length, 1);
    semantica.dispose();
  });

  testWidgets('al tocarlo dice que se paga en la escuela, no que falten '
      'pagos anteriores', (tester) async {
    await montar(tester);
    await tester.tap(find.byIcon(Icons.lock_outline));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(AppStrings.edoCtaPagoEnEscuela),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.edoCtaInfoDialogMsg), findsNothing);
  });

  for (final (ancho, escala, oscuro) in [
    (320.0, 1.0, false),
    (320.0, 2.0, true),
    (669.0, 1.3, false),
  ]) {
    testWidgets('no desborda a $ancho px, letra x$escala', (tester) async {
      await montar(tester, ancho: ancho, escala: escala, oscuro: oscuro);
      expect(tester.takeException(), isNull);
    });
  }
}
