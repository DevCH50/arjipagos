import 'package:arjipagos/src/domain/models/User.dart';
import 'package:arjipagos/src/domain/repository/AuthRepository.dart';

/// Trae del servidor el perfil del tutor (`GET /api/v1/me`) y lo guarda en la
/// sesión. Así una corrección hecha en la web —un apellido, un correo— llega al
/// teléfono sin cerrar sesión ni reinstalar.
///
/// Devuelve el usuario nuevo, o `null` si no hubo nada que actualizar (sin
/// sesión, sin red, o la sesión cambió mientras se consultaba).
class RefrescarPerfilUseCase {
  final AuthRepository authRepository;

  RefrescarPerfilUseCase(this.authRepository);

  Future<User?> run() => authRepository.refrescarPerfil();
}
