import 'dart:io';

import 'package:arjipagos/src/core/utils/app_logger.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

/// Borra del teléfono lo que el usuario que cierra sesión dejó **fuera** de la
/// sesión guardada y de los BLoCs.
///
/// La sesión y las preferencias las borra `AuthRepositoryImpl.logout()`, y los
/// BLoCs los vacía `cerrarSesionCompleta`. Esto es lo que quedaba suelto:
///
/// - **Tickets y facturas descargados.** `TicketArchivoStorage` guarda
///   `ticket_<folio>.pdf` y la pantalla de facturas el `.zip`, los dos en la
///   carpeta temporal **de la app**. Nadie los borraba: se quedaban hasta que el
///   sistema necesitara espacio, con los datos fiscales del usuario anterior.
/// - **Su foto de perfil en caché.** Si la foto cambia en el servidor con la
///   misma URL, la caché seguiría enseñando la vieja.
/// - **Las notificaciones de la bandeja** y el número del icono. El número lo
///   pone a cero `NotificacionBloc` al vaciarse; aquí se quitan las de la
///   bandeja, que eran del usuario que se fue.
///
/// **Nada de esto puede impedir cerrar sesión.** Cada paso captura su error,
/// lo anota y sigue: un archivo bloqueado o un plugin ausente no deja a nadie
/// dentro. No borra nada que no sea del usuario: ni el `device_id`, ni la
/// preferencia del bloqueo biométrico, ni la caché de los banners.
class LimpiezaLocalDeSesion {
  /// Extensiones de lo que la app descarga a la carpeta temporal.
  static const Set<String> _extensionesDescargadas = {'.pdf', '.zip'};

  /// Ejecuta los tres pasos. [urlFotoPerfil] sale de la sesión que se cierra;
  /// vacía o nula, ese paso se salta.
  Future<void> limpiar({String? urlFotoPerfil}) async {
    await borrarDescargas();
    await olvidarFotoPerfil(urlFotoPerfil);
    await quitarAvisosDeBandeja();
  }

  /// Borra los `.pdf` y `.zip` del **primer nivel** de la carpeta temporal.
  ///
  /// Solo el primer nivel y solo esas extensiones, a propósito: las
  /// subcarpetas son de los plugins (la caché de imágenes, `share_plus`…) y no
  /// se tocan. La carpeta temporal es privada de la app, así que no hay
  /// archivos de nadie más.
  Future<void> borrarDescargas() async {
    try {
      final Directory temporal = await getTemporaryDirectory();
      if (!temporal.existsSync()) {
        return;
      }
      int borrados = 0;
      for (final FileSystemEntity entrada in temporal.listSync()) {
        if (entrada is File && _esDescarga(entrada.path)) {
          entrada.deleteSync();
          borrados++;
        }
      }
      AppLogger.info('Descargas borradas al cerrar sesión: $borrados', tag: 'Auth');
    } catch (e) {
      AppLogger.warning('No se pudieron borrar las descargas: $e', tag: 'Auth');
    }
  }

  /// Saca la foto de perfil de la caché, en disco y en memoria.
  Future<void> olvidarFotoPerfil(String? url) async {
    if (url == null || url.isEmpty) {
      return;
    }
    try {
      await CachedNetworkImage.evictFromCache(url);
    } catch (e) {
      AppLogger.warning('No se pudo olvidar la foto de perfil: $e', tag: 'Auth');
    }
  }

  /// Quita de la bandeja las notificaciones de la app.
  Future<void> quitarAvisosDeBandeja() async {
    try {
      await FlutterLocalNotificationsPlugin().cancelAll();
    } catch (e) {
      AppLogger.warning('No se pudieron quitar los avisos: $e', tag: 'Auth');
    }
  }

  bool _esDescarga(String ruta) {
    final String minusculas = ruta.toLowerCase();
    return _extensionesDescargadas.any(minusculas.endsWith);
  }
}
