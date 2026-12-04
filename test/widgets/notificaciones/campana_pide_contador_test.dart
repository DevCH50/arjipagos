/// La campana del menú pide el contador de no leídas al montarse.
///
/// Desde el 2026-12-04 `NotificacionBloc` nace vacío (su `create` ya no carga
/// nada) y se vacía al cerrar sesión. Si la campana no pidiera el contador, el
/// usuario que entra después de otro vería siempre «sin avisos nuevos» hasta
/// abrir la pantalla de Notificaciones. Fue lo que se vio en el Galaxy al
/// probar el cierre de sesión.
library;

import 'package:arjipagos/src/presentation/pages/notificaciones/bloc/NotificacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/notificaciones/widgets/notificacion_badge_button.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';

void main() {
  testWidgets('al montarse pide el contador y lo muestra en el estado',
      (tester) async {
    final getCount = MockGetCountNoLeidasUseCase();
    when(() => getCount.run()).thenAnswer((_) async => Success(5));
    // Creado dentro del `testWidgets`: así sus `Future` corren en la zona
    // del test y `pump` los resuelve.
    final bloc = NotificacionBloc(
      createMockNotificacionUseCases(getCountNoLeidas: getCount),
      fcmForegroundStream: const Stream.empty(),
      fcmBackgroundTapStream: const Stream.empty(),
      getInitialMessage: () async => null,
      sincronizarBadge: (_) async {},
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              BlocProvider<NotificacionBloc>.value(
                value: bloc,
                child: const NotificacionBadgeButton(),
              ),
            ],
          ),
        ),
      ),
    );
    // Sin `pumpAndSettle`: con no leídas, el punto anima sin parar.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    verify(() => getCount.run()).called(1);
    expect(bloc.state.noLeidas, 5);
  });
}
