/// Verifica las raíces que `ConfianzaTls` añade a las autoridades del sistema.
///
/// El 2026-08-27 varios usuarios no podían entrar en la app: su teléfono no
/// tenía la raíz con la que el servidor cerraba su cadena, el handshake fallaba
/// y salía «No se pudo establecer una conexión segura». La app empaqueta ahora
/// **ISRG Root X1** para no depender del almacén de confianza del aparato.
///
/// El 2026-11-25 el servidor pasó a ZeroSSL, cuya cadena cierra en **Sectigo
/// Public Server Authentication Root R46**. Este test empezó a fallar ese día
/// —con razón: en un Android 7 la app ya no podía conectar— y se empaquetó
/// también esa raíz.
///
/// Lo que se comprueba aquí es que el certificado empaquetado **sirve de
/// verdad**: que cada uno es el que se cree que es y que un `SecurityContext` que
/// confía *solo* en ellos valida la cadena real del servidor. Ese último caso es
/// exactamente la situación del teléfono que fallaba, y es lo único que
/// demuestra que el arreglo funciona.
library;

import 'dart:convert';
import 'dart:io';

import 'package:arjipagos/src/data/api/ConfianzaTls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Identidad de cada raíz empaquetada.
  //
  // Se comprueba por los bytes y no por sujeto/emisor porque `dart:io` no
  // expone ningún analizador de X.509: `X509Certificate` solo se obtiene de una
  // conexión real, nunca de un fichero. Comparar el contenido es además más
  // estricto que mirar el nombre, que cualquiera puede repetir.
  //
  // Si alguien sustituye un `.pem` por otro certificado —por error o sin saber
  // para qué está—, estas comprobaciones caen.
  //
  // La caducidad sale del propio certificado con `openssl x509 -noout -dates`.
  // Es un valor fijo porque las comprobaciones de bytes garantizan que el
  // fichero es exactamente ese certificado.
  final raices = <String, _RaizEsperada>{
    ConfianzaTls.rutaIsrgRootX1: _RaizEsperada(
      nombre: 'ISRG Root X1',
      inicio: 'MIIFazCCA1OgAwIBAgIRAIIQz7DSQONZRGPgu2OCiwAwDQYJKoZIhvcNAQELBQAw',
      fin: 'm+kXQ99b21/+jh5Xos1AnX5iItreGCc=',
      bytesDer: 1391,
      caducidad: DateTime.utc(2035, 6, 4, 11, 4, 38),
    ),
    // SHA-256 7B:B6:47:A6:…:5A:06. Copiada del almacén de Mozilla
    // (`ca-certificates`) y comprobada contra la cadena real del servidor.
    ConfianzaTls.rutaSectigoR46: _RaizEsperada(
      nombre: 'Sectigo Public Server Authentication Root R46',
      inicio: 'MIIFijCCA3KgAwIBAgIQdY39i658BwD6qSWn4cetFDANBgkqhkiG9w0BAQwFADBf',
      fin: 'QqszKbrAKbkTidOIijlBO8n9pu0f9GBj39ItVQGL',
      bytesDer: 1422,
      caducidad: DateTime.utc(2046, 3, 21, 23, 59, 59),
    ),
  };

  final pems = <String, Uint8List>{};

  setUpAll(() async {
    for (final ruta in ConfianzaTls.rutasCertificados) {
      pems[ruta] = (await rootBundle.load(ruta)).buffer.asUint8List();
    }
  });

  String cuerpoBase64(Uint8List pem) => const LineSplitter()
      .convert(utf8.decode(pem))
      .where((l) => !l.startsWith('-----'))
      .join();

  test('cada raíz de la lista tiene su identidad comprobada aquí', () {
    expect(ConfianzaTls.rutasCertificados.toSet(), raices.keys.toSet());
  });

  for (final MapEntry(key: ruta, value: esperada) in raices.entries) {
    group('Certificado empaquetado ${esperada.nombre}', () {
      test('está empaquetado y tiene forma de PEM', () {
        final pem = pems[ruta]!;
        expect(pem.lengthInBytes, greaterThan(0),
            reason: 'el certificado se resolvió pero llegó vacío');

        final texto = utf8.decode(pem);
        expect(texto, contains('-----BEGIN CERTIFICATE-----'));
        expect(texto, contains('-----END CERTIFICATE-----'));
      });

      test('es ${esperada.nombre} y no otro certificado', () {
        final cuerpo = cuerpoBase64(pems[ruta]!);
        expect(cuerpo, startsWith(esperada.inicio));
        expect(cuerpo, endsWith(esperada.fin));
        expect(base64.decode(cuerpo).length, equals(esperada.bytesDer));
      });

      test('sigue vigente y con margen de sobra', () {
        final ahora = DateTime.now().toUtc();

        expect(esperada.caducidad.isAfter(ahora), isTrue,
            reason: 'el certificado empaquetado ha caducado');
        // Avisa con un año de antelación: sustituirlo exige publicar versión
        // y esperar a que la gente actualice, así que enterarse el día que
        // caduca llega tarde.
        expect(
            esperada.caducidad.isAfter(ahora.add(const Duration(days: 365))),
            isTrue,
            reason: 'al certificado le queda menos de un año: hay que '
                'renovarlo');
      });

      test('construir el SecurityContext con él no lanza', () {
        final contexto = SecurityContext(withTrustedRoots: true);
        // Puede lanzar `TlsException` si la raíz ya estaba en el almacén del
        // sistema; `ConfianzaTls` lo captura a propósito, así que aquí solo se
        // comprueba que no salte ninguna otra cosa.
        try {
          contexto.setTrustedCertificatesBytes(pems[ruta]!);
        } on TlsException {
          // Aceptable: la raíz ya estaba.
        }
      });
    });
  }

  group('Contra el servidor real', () {
    test(
      'un cliente que solo confía en las raíces empaquetadas completa el '
      'handshake',
      () async {
        // `withTrustedRoots: false` es la clave de esta prueba: simula un
        // teléfono cuyo almacén no trae ninguna de las raíces. Si la cadena
        // que sirve arjipagos.moriah.mx no se pudiera validar SOLO con lo que
        // la app empaqueta, este test fallaría — que es justo el fallo que
        // sufrían los usuarios.
        final contexto = SecurityContext(withTrustedRoots: false);
        for (final pem in pems.values) {
          contexto.setTrustedCertificatesBytes(pem);
        }
        // `TestWidgetsFlutterBinding` instala un `HttpOverrides` que corta toda
        // la red y responde 400 a cualquier petición. Aquí hace falta una
        // conexión de verdad —es lo único que prueba que la cadena valida—, así
        // que se aparta durante el test y se repone al terminar. El binding
        // sigue haciendo falta para `rootBundle`, de ahí no quitarlo entero.
        final overridesDelBinding = HttpOverrides.current;
        HttpOverrides.global = null;

        final cliente = HttpClient(context: contexto);
        try {
          final peticion =
              await cliente.getUrl(Uri.https('arjipagos.moriah.mx', '/'));
          final respuesta = await peticion.close();
          await respuesta.drain<void>();

          expect(respuesta.certificate, isNotNull,
              reason: 'la conexión debía ser TLS');
        } finally {
          cliente.close(force: true);
          HttpOverrides.global = overridesDelBinding;
        }
      },
      // Necesita salir a Internet: excluible con
      // `flutter test --exclude-tags red`.
      tags: ['red'],
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });
}

/// Lo que se sabe de una raíz empaquetada, para reconocerla por sus bytes.
class _RaizEsperada {
  const _RaizEsperada({
    required this.nombre,
    required this.inicio,
    required this.fin,
    required this.bytesDer,
    required this.caducidad,
  });

  final String nombre;
  final String inicio;
  final String fin;
  final int bytesDer;
  final DateTime caducidad;
}
