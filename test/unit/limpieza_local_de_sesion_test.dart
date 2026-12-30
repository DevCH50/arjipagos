/// Tests de [LimpiezaLocalDeSesion]: lo que se borra del teléfono al cerrar
/// sesión fuera de la sesión guardada.
///
/// La carpeta temporal se simula respondiendo al canal de `path_provider` con
/// una carpeta creada para el test, así que nada toca el disco real.
library;

import 'dart:async';
import 'dart:io';

import 'package:arjipagos/src/data/dataSource/local/LimpiezaLocalDeSesion.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel canalRutas =
      MethodChannel('plugins.flutter.io/path_provider');
  late Directory temporal;

  setUp(() {
    temporal = Directory.systemTemp.createTempSync('limpieza_sesion_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalRutas, (llamada) async {
      return llamada.method == 'getTemporaryDirectory' ? temporal.path : null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalRutas, null);
    if (temporal.existsSync()) {
      temporal.deleteSync(recursive: true);
    }
  });

  File crear(String ruta) =>
      File('${temporal.path}/$ruta')..createSync(recursive: true);

  test('borra los tickets PDF y las facturas ZIP descargados', () async {
    final ticket = crear('ticket_T8550.pdf');
    final factura = crear('FACTURA_A123.ZIP');

    await LimpiezaLocalDeSesion().borrarDescargas();

    expect(ticket.existsSync(), isFalse);
    expect(factura.existsSync(), isFalse);
  });

  test('no toca otros archivos ni las subcarpetas de los plugins', () async {
    final otro = crear('notas.txt');
    final enCacheDeImagenes = crear('libCachedImageData/foto.pdf');
    final enShare = crear('share_plus/compartido.zip');

    await LimpiezaLocalDeSesion().borrarDescargas();

    expect(otro.existsSync(), isTrue);
    expect(enCacheDeImagenes.existsSync(), isTrue);
    expect(enShare.existsSync(), isTrue);
  });

  test('si no hay carpeta temporal, no lanza', () async {
    temporal.deleteSync(recursive: true);

    await expectLater(LimpiezaLocalDeSesion().borrarDescargas(), completes);
  });

  test('limpiar() nunca impide cerrar sesión, aunque fallen los plugins',
      () async {
    crear('ticket_1.pdf');

    // La caché falla a propósito, y la bandeja no tiene plugin en el test: los
    // dos errores se anotan, no se propagan.
    final limpieza = LimpiezaLocalDeSesion(
      vaciarCacheEnDisco: () async => throw const FileSystemException('ocupado'),
    );
    await expectLater(limpieza.limpiar(), completes);
    expect(File('${temporal.path}/ticket_1.pdf').existsSync(), isFalse);
  });

  test('limpiar() vacía la caché de imágenes, en disco y en memoria', () async {
    // Ahí se quedaban las fotos de los alumnos hasta la 1.0.38.
    final ImageCache enMemoria = PaintingBinding.instance.imageCache;
    enMemoria.putIfAbsent(
      'foto-de-un-alumno',
      () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
    );
    expect(enMemoria.containsKey('foto-de-un-alumno'), isTrue);
    int vaciados = 0;

    await LimpiezaLocalDeSesion(
      vaciarCacheEnDisco: () async => vaciados++,
    ).limpiar();

    expect(vaciados, 1);
    expect(enMemoria.containsKey('foto-de-un-alumno'), isFalse);
  });
}
