import 'package:arjipagos/src/domain/models/Alumno.dart';
import 'package:arjipagos/src/domain/models/EstadoDeCuenta.dart';
import 'package:arjipagos/src/domain/utils/AmbitoDeSeleccion.dart';

/// Quita de [seleccion] los cargos que ya no se pueden pagar desde la app,
/// comparándola con los [alumnos] que acaba de mandar el servidor.
///
/// Sale de la selección todo cargo que:
///
/// - **ya no llega** —se pagó, se canceló o el colegio lo ocultó—,
/// - llega con `pagable: false`: es «Solo caja» y se paga en la escuela,
/// - llega sin publicar en internet: la lista no lo enseña, y cobrarlo sería
///   cobrar algo que el tutor no ve, o
/// - **se quedó detrás de un hueco**: el colegio reactivó un cargo anterior de
///   su mismo ámbito y ya no es el que sigue por pagar. Solo cuando
///   [exigeOrdenAscendente], que es la regla del emisor.
///
/// Por un cargo que **sale** no hay que buscar los posteriores: el servidor ya
/// marca `pagable: false` en toda la serie desde el bloqueado, y si uno se pagó,
/// el siguiente pasa a ser el primero y sigue siendo válido.
///
/// Devuelve siempre un mapa nuevo, sin ciclos ni alumnos vacíos. No toca el
/// almacén: guardarlo es cosa de quien llama.
Map<int, Map<int, List<int>>> depurarSeleccion(
  Map<int, Map<int, List<int>>> seleccion,
  Iterable<Alumno> alumnos, {
  bool exigeOrdenAscendente = true,
}) {
  // Clave completa, no solo el id: la selección se guarda por ciclo y alumno, y
  // un cargo que cambió de ciclo tampoco lo encontraría la pantalla.
  final Set<(int, int, int)> pagables = {
    for (final alumno in alumnos)
      for (final pago in _sinHuecos(
        alumno,
        seleccion,
        exigeOrdenAscendente: exigeOrdenAscendente,
      ))
        (pago.cicloId, alumno.alumnoId, pago.id),
  };

  final Map<int, Map<int, List<int>>> resultado = {};
  seleccion.forEach((cicloId, porAlumno) {
    porAlumno.forEach((alumnoId, ids) {
      final List<int> vigentes = ids
          .where((id) => pagables.contains((cicloId, alumnoId, id)))
          .toList();
      if (vigentes.isNotEmpty) {
        (resultado[cicloId] ??= {})[alumnoId] = vigentes;
      }
    });
  });
  return resultado;
}

/// Los cargos de [alumno] que pueden seguir seleccionados.
///
/// La misma regla que al marcar en la lista (`EdoCtaListBloc._onTogglePago`): un
/// cargo con pagos diversos exige tener marcados todos los anteriores **de su
/// ámbito**. Los que no llevan pagos diversos van sueltos.
Iterable<EstadoDeCuenta> _sinHuecos(
  Alumno alumno,
  Map<int, Map<int, List<int>>> seleccion, {
  required bool exigeOrdenAscendente,
}) sync* {
  final List<EstadoDeCuenta> cobrables =
      alumno.estadoDeCuenta
          .where((pago) => pago.pagable && pago.estaDisponibleEnInternet)
          .toList()
        ..sort((a, b) => a.id.compareTo(b.id));

  // Ámbitos en los que ya apareció un cargo sin marcar.
  final Set<String> conHueco = {};
  for (final pago in cobrables) {
    final String ambito = ambitoDeSeleccion(pago);
    final bool marcado =
        seleccion[pago.cicloId]?[alumno.alumnoId]?.contains(pago.id) ?? false;
    final bool exigeOrden = exigeOrdenAscendente && pago.aceptaPagosDiversos;
    if (!marcado || (exigeOrden && conHueco.contains(ambito))) {
      conHueco.add(ambito);
      continue;
    }
    yield pago;
  }
}

/// Cuántos cargos hay en [seleccion], sumando todos los ciclos y alumnos.
///
/// Como [depurarSeleccion] solo quita, comparar los dos totales basta para
/// saber si algo salió.
int contarSeleccion(Map<int, Map<int, List<int>>> seleccion) => seleccion.values
    .expand((porAlumno) => porAlumno.values)
    .fold(0, (total, ids) => total + ids.length);
