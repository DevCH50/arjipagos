import 'package:arjipagos/src/domain/models/Alumno.dart';

/// Quita de [seleccion] los cargos que ya no se pueden pagar desde la app,
/// comparándola con los [alumnos] que acaba de mandar el servidor.
///
/// Sale de la selección todo cargo que:
///
/// - **ya no llega** —se pagó, se canceló o el colegio lo ocultó—, o
/// - llega con `pagable: false`: es «Solo caja» y se paga en la escuela.
///
/// No hay que buscar aquí los cargos posteriores que dependían del que sale: el
/// servidor ya marca `pagable: false` en **toda la serie** desde el bloqueado, y
/// si uno se pagó, el siguiente pasa a ser el primero y sigue siendo válido.
///
/// Devuelve siempre un mapa nuevo, sin ciclos ni alumnos vacíos. No toca el
/// almacén: guardarlo es cosa de quien llama.
Map<int, Map<int, List<int>>> depurarSeleccion(
  Map<int, Map<int, List<int>>> seleccion,
  Iterable<Alumno> alumnos,
) {
  // Clave completa, no solo el id: la selección se guarda por ciclo y alumno, y
  // un cargo que cambió de ciclo tampoco lo encontraría la pantalla.
  final Set<(int, int, int)> pagables = {
    for (final alumno in alumnos)
      for (final pago in alumno.estadoDeCuenta)
        if (pago.pagable) (pago.cicloId, alumno.alumnoId, pago.id),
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

/// Cuántos cargos hay en [seleccion], sumando todos los ciclos y alumnos.
///
/// Como [depurarSeleccion] solo quita, comparar los dos totales basta para
/// saber si algo salió.
int contarSeleccion(Map<int, Map<int, List<int>>> seleccion) => seleccion.values
    .expand((porAlumno) => porAlumno.values)
    .fold(0, (total, ids) => total + ids.length);
