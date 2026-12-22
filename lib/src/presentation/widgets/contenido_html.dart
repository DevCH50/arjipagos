import 'package:arjipagos/src/presentation/widgets/imagen_remota.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

/// Crea el proveedor de una imagen a partir de su dirección.
typedef CrearProveedor = ImageProvider Function(String url);

/// HTML que manda el colegio —la nota de un aviso, el mensaje de una
/// notificación— con sus imágenes bien resueltas.
///
/// El `HtmlWidget` a secas ya pinta un `<img>`, pero con tres pegas: no enseña
/// nada hasta que llegan los primeros datos, si falla escribe «❌» o el texto
/// alternativo como si fuera parte del aviso, y ni guarda la imagen en disco ni
/// la reduce al decodificarla. Un cartel puede pesar 3 MB.
class ContenidoHtml extends StatelessWidget {
  const ContenidoHtml(
    this.html, {
    super.key,
    this.textStyle,
    this.crearProveedor = CachedNetworkImageProvider.new,
  });

  final String html;
  final TextStyle? textStyle;

  /// De dónde salen las imágenes. Solo lo cambian los tests, que no tienen red
  /// ni caché en disco.
  final CrearProveedor crearProveedor;

  @override
  Widget build(BuildContext context) {
    return HtmlWidget(
      html,
      textStyle: textStyle,
      factoryBuilder: () => _FabricaConImagenes(crearProveedor),
    );
  }
}

/// Fábrica que cambia solo las imágenes de red; lo demás es lo del paquete.
class _FabricaConImagenes extends WidgetFactory {
  _FabricaConImagenes(this._crearProveedor);

  final CrearProveedor _crearProveedor;

  @override
  Widget? buildImageWidget(BuildTree tree, ImageSource src) {
    if (!src.url.startsWith('http')) {
      return super.buildImageWidget(tree, src);
    }
    return ImagenDeContenido(
      proveedor: _crearProveedor(src.url),
      descripcion: src.image?.alt ?? src.image?.title,
    );
  }
}

/// Imagen dentro del texto: se ve entera, sin pasar del ancho disponible.
class ImagenDeContenido extends StatelessWidget {
  const ImagenDeContenido({
    super.key,
    required this.proveedor,
    this.descripcion,
  });

  final ImageProvider proveedor;

  /// Texto alternativo, para el lector de pantalla.
  final String? descripcion;

  /// Alto del hueco mientras carga y del aviso de que no se pudo.
  static const double _altoCargando = 180;
  static const double _altoError = 96;

  /// Ancho que pide el hueco. Es más que cualquier hoja de la app, así que lo
  /// recorta el espacio disponible. No es `infinity` porque dentro de una tabla
  /// el ancho puede llegar sin acotar.
  static const double _anchoHueco = 640;

  @override
  Widget build(BuildContext context) {
    // Se decodifica como mucho al ancho de la pantalla, nunca ampliando.
    final int ancho =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round();

    return Image(
      image: ResizeImage.resizeIfNeeded(ancho, null, proveedor),
      fit: BoxFit.contain,
      semanticLabel: descripcion,
      // Antes del primer dato todavía no hay progreso: el hueco lo pone esto.
      frameBuilder: (_, imagen, fotograma, yaEstaba) =>
          yaEstaba || fotograma != null
          ? imagen
          : _hueco(_altoCargando, const ImagenRemotaCargando()),
      loadingBuilder: (_, imagen, progreso) {
        final int? total = progreso?.expectedTotalBytes;
        if (progreso == null || total == null || total == 0) {
          return imagen;
        }
        return _hueco(
          _altoCargando,
          ImagenRemotaCargando(
            progreso: progreso.cumulativeBytesLoaded / total,
          ),
        );
      },
      errorBuilder: (_, _, _) => _hueco(_altoError, const ImagenRemotaError()),
    );
  }

  Widget _hueco(double alto, Widget contenido) =>
      SizedBox(width: _anchoHueco, height: alto, child: contenido);
}
