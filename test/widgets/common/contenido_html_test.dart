/// Imágenes dentro de los avisos y notificaciones (encargo del 2026-12-19).
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:arjipagos/src/core/utils/contenido_a_html.dart';
import 'package:arjipagos/src/domain/models/banner/BannerInfo.dart';
import 'package:arjipagos/src/presentation/widgets/contenido_html.dart';
import 'package:arjipagos/src/presentation/widgets/imagen_remota.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Proveedor que termina cuando el test lo diga.
class _Proveedor extends ImageProvider<_Proveedor> {
  final Completer<ImageInfo> resultado = Completer<ImageInfo>();

  @override
  Future<_Proveedor> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Proveedor key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(resultado.future);
}

void main() {
  const String url = 'https://arjipagos.moriah.mx/storage/banners/cartel.jpg';
  const String markdown = '![Cartel]($url)\n\nMañana no habrá clases.';
  const String html = '<p><img src="$url"></p><p>Mañana no habrá clases.</p>';

  late _Proveedor proveedor;
  late List<String> pedidas;

  setUp(() {
    pedidas = [];
    imageCache.clear();
  });

  Future<void> montar(WidgetTester tester, String contenido) async {
    // Aquí y no en `setUp`: un `Completer` creado fuera de la zona del test no
    // resuelve con ningún `pump`.
    proveedor = _Proveedor();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ContenidoHtml(
              contenido,
              crearProveedor: (u) {
                pedidas.add(u);
                return proveedor;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final texto = find.textContaining(
    'Mañana no habrá clases.',
    findRichText: true,
  );

  for (final (nombre, contenido) in [
    ('markdown', contenidoAHtml(markdown, BannerFormato.markdown)),
    ('html', html),
  ]) {
    testWidgets('$nombre: hueco mientras carga, luego la imagen al ancho '
        'disponible', (tester) async {
      await montar(tester, contenido);
      expect(pedidas.toSet(), {url});
      expect(find.byType(ImagenRemotaCargando), findsOneWidget);
      expect(texto, findsOneWidget);

      final imagen = await tester.runAsync(() async {
        final grabadora = ui.PictureRecorder();
        Canvas(grabadora).drawPaint(Paint());
        return grabadora.endRecording().toImage(1200, 600);
      });
      proveedor.resultado.complete(ImageInfo(image: imagen!));
      await tester.pump();
      await tester.pump();

      expect(find.byType(ImagenRemotaCargando), findsNothing);
      // 360 menos los 20 de cada lado, y sin deformar.
      expect(tester.getSize(find.byType(RawImage)), const Size(320, 160));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('si falla, el texto se lee igual y no sale «❌»', (tester) async {
    await montar(tester, html);
    proveedor.resultado.completeError('sin red');
    await tester.pump();
    await tester.pump();

    expect(find.byType(ImagenRemotaError), findsOneWidget);
    expect(texto, findsOneWidget);
    expect(find.textContaining('❌', findRichText: true), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
