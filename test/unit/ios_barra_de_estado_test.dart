import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guardián de la barra de estado en iOS 27.
///
/// Con `UIViewControllerBasedStatusBarAppearance` en `false`, Flutter usa
/// `UIApplication.setStatusBarStyle`, que iOS 27 ignora: la app dejaría de
/// controlar el color de la hora y la batería, sin ningún error.
void main() {
  test('Info.plist deja el estilo de la barra de estado al view controller', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(
      plist,
      matches(
        RegExp(
          r'<key>UIViewControllerBasedStatusBarAppearance</key>\s*<true/>',
        ),
      ),
    );
  });
}
