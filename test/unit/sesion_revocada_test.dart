/// Tests de la sesión controlada desde el servidor (2026-12-04):
///
/// - [SesionRevocada]: qué respuestas cuentan como «el servidor ya no acepta
///   este token».
/// - Guardián: los servicios que mandan `Bearer` avisan del `401`, salvo las
///   dos excepciones documentadas.
/// - `AuthService.obtenerPerfil` (`GET /api/v1/me`).
/// - `AuthRepositoryImpl.refrescarPerfil`: reescribe la sesión solo si sigue
///   siendo la misma, y nunca resucita una que se cerró mientras esperaba.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arjipagos/src/data/api/SesionRevocada.dart';
import 'package:arjipagos/src/data/dataSource/local/SecureStorage.dart';
import 'package:arjipagos/src/data/dataSource/remote/services/AuthService.dart';
import 'package:arjipagos/src/data/repository/AuthRepositoryImpl.dart';
import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/mocks.dart';
import '../helpers/test_data.dart';

class _MockSecureStorage extends Mock implements SecureStorage {}

class _MockAuthService extends Mock implements AuthService {}

const String _token = 'token-de-la-sesion';

/// El usuario de la sesión, con otro apellido: lo que devolvería `/me` tras una
/// corrección hecha en la web.
Map<String, dynamic> _usuarioCorregido() =>
    {...TestUser.validJson, 'ap_paterno': 'Corregido', 'full_name': 'Juan Corregido'};

void main() {
  group('SesionRevocada', () {
    test('publica el token solo con un 401', () async {
      final SesionRevocada aviso = SesionRevocada();
      final List<String> recibidos = [];
      aviso.tokensRevocados.listen(recibidos.add);

      for (final int codigo in [200, 403, 404, 422, 500]) {
        aviso.revisar(codigo, _token);
      }
      aviso.revisar(401, '');
      aviso.revisar(401, null);
      aviso.revisar(401, _token);
      await Future<void>.delayed(Duration.zero);

      expect(recibidos, [_token]);
    });
  });

  group('Guardián: los servicios con Bearer avisan del 401', () {
    const String carpeta = 'lib/src/data/dataSource/remote/services';

    /// Cuántas llamadas a `revisar` tiene que haber en cada servicio. Las
    /// excepciones están explicadas en `SesionRevocada`.
    const Map<String, int> esperadas = {
      'AuthService.dart': 2, // cambiar contraseña y /me
      'BannerService.dart': 1,
      'EdoCtaService.dart': 1,
      'EdoCtaPagadosService.dart': 1,
      'FacturaService.dart': 1,
      'NotificacionService.dart': 4,
      'TicketService.dart': 1,
      'FcmService.dart': 1, // solo el alta: la baja corre durante el cierre
      'OpenpayService.dart': 0, // el cobro trata su 401 con su propio diálogo
    };

    test('ningún servicio con Bearer se queda fuera de la lista', () {
      final List<String> conBearer = Directory(carpeta)
          .listSync()
          .whereType<File>()
          .where((f) => f.readAsStringSync().contains("'Bearer"))
          .map((f) => f.uri.pathSegments.last)
          .toList();
      expect(
        conBearer.where((nombre) => !esperadas.containsKey(nombre)),
        isEmpty,
        reason: 'Un servicio nuevo con Bearer tiene que llamar a '
            'sesionRevocada.revisar() tras cada respuesta, y darse de alta aquí.',
      );
    });

    for (final MapEntry<String, int> servicio in esperadas.entries) {
      test('${servicio.key}: ${servicio.value} aviso(s)', () {
        final String codigo =
            File('$carpeta/${servicio.key}').readAsStringSync();
        expect(
          'sesionRevocada.revisar('.allMatches(codigo).length,
          servicio.value,
        );
      });
    }
  });

  group('AuthService.obtenerPerfil', () {
    Future<Resource<User>> pedir(int codigo, Object cuerpo) =>
        http.runWithClient(
          () => AuthService().obtenerPerfil(_token),
          () => MockClient((peticion) async {
            expect(peticion.url.path, '/api/v1/me');
            expect(peticion.headers['Authorization'], 'Bearer $_token');
            return http.Response(jsonEncode(cuerpo), codigo);
          }),
        );

    test('200 con user: devuelve el perfil del servidor', () async {
      final resultado =
          await pedir(200, {'success': true, 'user': _usuarioCorregido()});

      expect(resultado, isA<Success<User>>());
      expect((resultado as Success<User>).data.apPaterno, 'Corregido');
    });

    test('401: error y aviso de sesión revocada', () async {
      final Future<String> aviso = sesionRevocada.tokensRevocados.first;

      final resultado = await pedir(401, {'message': 'Unauthenticated.'});

      expect(resultado, isA<Error<User>>());
      expect(await aviso.timeout(const Duration(seconds: 1)), _token);
    });

    test('200 sin user: error, no un usuario vacío', () async {
      final resultado = await pedir(200, {'success': true});

      expect(resultado, isA<Error<User>>());
    });
  });

  group('AuthRepositoryImpl.refrescarPerfil', () {
    late _MockSecureStorage almacen;
    late _MockAuthService servicio;
    late MockSharedPref preferencias;
    late AuthRepositoryImpl repositorio;

    setUp(() {
      almacen = _MockSecureStorage();
      servicio = _MockAuthService();
      preferencias = MockSharedPref();
      when(() => preferencias.clear()).thenAnswer((_) async {});
      repositorio = AuthRepositoryImpl(servicio, almacen, preferencias);
      when(() => almacen.saveUserSession(any())).thenAnswer((_) async {});
      when(() => almacen.saveAccessToken(any())).thenAnswer((_) async {});
      when(() => almacen.clearUserSession()).thenAnswer((_) async {});
    });

    Map<String, dynamic> sesionGuardada({String token = _token}) =>
        {...TestAuthResponse.validJson, 'access_token': token};

    test('reescribe el usuario guardado y conserva el token', () async {
      when(() => almacen.getUserSession())
          .thenAnswer((_) async => sesionGuardada());
      when(() => servicio.obtenerPerfil(_token)).thenAnswer(
        (_) async => Success(User.fromJson(_usuarioCorregido())),
      );

      final User? perfil = await repositorio.refrescarPerfil();

      expect(perfil?.apPaterno, 'Corregido');
      final Map<String, dynamic> guardada =
          verify(() => almacen.saveUserSession(captureAny())).captured.single
              as Map<String, dynamic>;
      expect(guardada['access_token'], _token);
      expect(guardada['user']['ap_paterno'], 'Corregido');
    });

    test('sin sesión no consulta', () async {
      when(() => almacen.getUserSession()).thenAnswer((_) async => null);

      expect(await repositorio.refrescarPerfil(), isNull);
      verifyNever(() => servicio.obtenerPerfil(any()));
    });

    test('si falla la consulta, no toca la sesión', () async {
      when(() => almacen.getUserSession())
          .thenAnswer((_) async => sesionGuardada());
      when(() => servicio.obtenerPerfil(_token))
          .thenAnswer((_) async => Error('sin red'));

      expect(await repositorio.refrescarPerfil(), isNull);
      verifyNever(() => almacen.saveUserSession(any()));
    });

    test('si entretanto entró otro, no le pone el perfil del anterior',
        () async {
      final List<Map<String, dynamic>?> lecturas = [
        sesionGuardada(),
        sesionGuardada(token: 'token-del-siguiente'),
      ];
      when(() => almacen.getUserSession())
          .thenAnswer((_) async => lecturas.removeAt(0));
      when(() => servicio.obtenerPerfil(_token)).thenAnswer(
        (_) async => Success(User.fromJson(_usuarioCorregido())),
      );

      expect(await repositorio.refrescarPerfil(), isNull);
      verifyNever(() => almacen.saveUserSession(any()));
    });

    test('un cierre de sesión durante la consulta no resucita la sesión',
        () async {
      when(() => almacen.getUserSession())
          .thenAnswer((_) async => sesionGuardada());
      final Completer<Resource<User>> respuesta = Completer();
      when(() => servicio.obtenerPerfil(_token))
          .thenAnswer((_) => respuesta.future);

      final Future<User?> refresco = repositorio.refrescarPerfil();
      await Future<void>.delayed(Duration.zero);
      // El logout borra; en el mock la lectura sigue dando la sesión vieja,
      // que es justo el caso que el contador tiene que cubrir.
      await repositorio.logout();
      respuesta.complete(Success(User.fromJson(_usuarioCorregido())));

      expect(await refresco, isNull);
      verifyNever(() => almacen.saveUserSession(any()));
    });
  });
}
