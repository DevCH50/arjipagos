import 'package:arjipagos/src/domain/models/AuthResponse.dart';
import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/domain/utils/Resource.dart';

/// Interface para la capa de datos de autenticación.
abstract class AuthRepository {
  Future<AuthResponse?> getUserSession();
  Future<void> saveUserSession(AuthResponse authResponse);
  Future<Resource> login(String username, String password);
  Future<bool> logout();

  /// Vuelve a pedir el perfil al servidor y, si la sesión sigue siendo la
  /// misma, reescribe el usuario guardado. Devuelve el usuario nuevo, o `null`
  /// si no había sesión, falló la consulta o la sesión cambió entretanto.
  Future<User?> refrescarPerfil();

  /// Cambia la contraseña del usuario autenticado.
  Future<Resource> cambiarContrasena({
    required String passwordActual,
    required String passwordNuevo,
  });

  /// Solicita el restablecimiento de contraseña.
  Future<Resource> recuperarContrasena({
    required String username,
    required String email,
    required String deviceName,
  });
}
