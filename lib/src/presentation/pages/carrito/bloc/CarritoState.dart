import 'package:arjipagos/src/data/api/configuracion_adquira.dart';
import 'package:arjipagos/src/domain/models/PoliticaEmisor.dart';
import 'package:arjipagos/src/domain/models/Alumno.dart';
import 'package:arjipagos/src/domain/models/ErrorCobroOpenpay.dart';
import 'package:arjipagos/src/domain/models/EstadoDeCuenta.dart';
import 'package:arjipagos/src/domain/utils/AmbitoDeSeleccion.dart';
import 'package:arjipagos/src/presentation/pages/carrito/bloc/AvisoPrevioCobro.dart';
import 'package:equatable/equatable.dart';

/// Estado del BLoC de Carrito.
class CarritoState extends Equatable {
  /// Lista de alumnos con sus estados de cuenta.
  final List<Alumno>? alumnos;

  /// Pagos seleccionados: {cicloId: {alumnoId: [pagoId1, pagoId2, ...]}}.
  ///
  /// El ciclo delimita las reglas de selección: quitar un pago solo se permite
  /// si es el más alto **de su propio ciclo**, no de toda la lista del alumno.
  final Map<int, Map<int, List<int>>> pagosSeleccionados;

  /// Indica si está cargando.
  final bool isLoading;

  /// Indica si está procesando el pago.
  final bool isProcesandoPago;

  /// Mensaje de error si existe.
  final String? errorMessage;

  /// Por qué no se pudieron traer los cargos del servidor al abrir el carrito.
  ///
  /// No es lo mismo que [errorMessage]: aquel es el aviso del diálogo y se
  /// borra en cuanto el usuario lo cierra; éste se queda hasta la siguiente
  /// carga, para que la pantalla siga diciendo «Error al cargar» con
  /// Reintentar. Sin él, un fallo de red pintaba «Carrito vacío» aunque el
  /// usuario tuviera pagos seleccionados.
  final String? errorDeCarga;

  /// Qué hacer además de enseñar [errorMessage], si el cobro de OpenPay no
  /// se pudo crear: volver al login o recargar los cargos. `null` en
  /// cualquier otro error. Se limpia junto con [errorMessage].
  final MotivoFalloCobro? motivoFallo;

  /// Qué encontró la revisión previa al cobro, si no dejó abrir la pasarela o
  /// si al abrir el carrito hubo que sacar cargos. Se limpia con [errorMessage].
  final AvisoPrevioCobro? avisoPrevio;

  /// Datos del pago para el WebView: {url, params, token}.
  final Map<String, dynamic>? pagoData;

  /// Indica si el pago fue exitoso.
  final bool pagoExitoso;

  /// Mensaje de éxito.
  final String? mensajeExito;

  /// Emisor fiscal del carrito que se está viendo.
  ///
  /// Cada emisor tiene su propio carrito porque cada uno se cobra por un
  /// contrato distinto de Adquira y contra otra cuenta bancaria. La selección
  /// se guarda junta —los IDs de pago son únicos, así que no hace falta
  /// separarla en disco—, y es este campo el que decide qué parte de ella
  /// pertenece a este carrito.
  final int emisorFiscalActivo;

  const CarritoState({
    this.alumnos,
    this.pagosSeleccionados = const {},
    this.isLoading = false,
    this.isProcesandoPago = false,
    this.errorMessage,
    this.errorDeCarga,
    this.motivoFallo,
    this.avisoPrevio,
    this.pagoData,
    this.pagoExitoso = false,
    this.mensajeExito,
    this.emisorFiscalActivo = kEmisorFiscalPredeterminado,
  });

  /// Crea una copia del estado con los cambios especificados.
  CarritoState copyWith({
    List<Alumno>? alumnos,
    Map<int, Map<int, List<int>>>? pagosSeleccionados,
    bool? isLoading,
    bool? isProcesandoPago,
    String? errorMessage,
    String? errorDeCarga,
    MotivoFalloCobro? motivoFallo,
    AvisoPrevioCobro? avisoPrevio,
    Map<String, dynamic>? pagoData,
    bool? pagoExitoso,
    String? mensajeExito,
    int? emisorFiscalActivo,
    bool clearError = false,
    bool clearPagoData = false,
    bool clearErrorDeCarga = false,
    bool clearAvisoPrevio = false,
  }) {
    return CarritoState(
      alumnos: alumnos ?? this.alumnos,
      pagosSeleccionados: pagosSeleccionados ?? this.pagosSeleccionados,
      isLoading: isLoading ?? this.isLoading,
      isProcesandoPago: isProcesandoPago ?? this.isProcesandoPago,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorDeCarga: clearErrorDeCarga
          ? null
          : (errorDeCarga ?? this.errorDeCarga),
      motivoFallo: clearError ? null : (motivoFallo ?? this.motivoFallo),
      avisoPrevio: clearError || clearAvisoPrevio
          ? null
          : (avisoPrevio ?? this.avisoPrevio),
      pagoData: clearPagoData ? null : (pagoData ?? this.pagoData),
      pagoExitoso: pagoExitoso ?? this.pagoExitoso,
      mensajeExito: mensajeExito ?? this.mensajeExito,
      emisorFiscalActivo: emisorFiscalActivo ?? this.emisorFiscalActivo,
    );
  }

  /// Pagos seleccionados de un alumno dentro de un ciclo concreto.
  List<int> pagosDe(int cicloId, int alumnoId) {
    return pagosSeleccionados[cicloId]?[alumnoId] ?? const [];
  }

  /// Reglas del emisor de este carrito: formato y tope de la referencia.
  PoliticaEmisor get _politica =>
      ConfiguracionAdquira.para(emisorFiscalActivo).politica;

  /// Tope de referencia que admite la pasarela de este emisor. Lo usan los
  /// mensajes de aviso, que deben citar el límite real y no el de otro.
  int get maxLongitudReferencia => _politica.maxLongitudReferencia;

  /// `true` si el pago pertenece a este carrito: está seleccionado, es del
  /// emisor fiscal que se está viendo y no es «Solo caja».
  bool _enEsteCarrito(Alumno alumno, EstadoDeCuenta pago) =>
      pago.emisorFiscalId == emisorFiscalActivo &&
      pago.pagable &&
      pagosDe(pago.cicloId, alumno.alumnoId).contains(pago.id);

  /// Calcula el total a pagar de los pagos seleccionados de este emisor, de
  /// todos los ciclos.
  double get totalAPagar {
    if (alumnos == null) {
      return 0.0;
    }

    double total = 0.0;
    for (final alumno in alumnos!) {
      for (final pago in alumno.estadoDeCuenta) {
        if (_enEsteCarrito(alumno, pago)) {
          total += pago.total;
        }
      }
    }
    return total;
  }

  /// Cantidad de pagos de **este** carrito, en todos los ciclos.
  ///
  /// No vale contar `pagosSeleccionados` a secas: ese mapa guarda junta la
  /// selección de los dos emisores, y este carrito solo cobra la de uno.
  int get cantidadPagos {
    if (alumnos == null) {
      return 0;
    }

    int total = 0;
    for (final alumno in alumnos!) {
      for (final pago in alumno.estadoDeCuenta) {
        if (_enEsteCarrito(alumno, pago)) {
          total++;
        }
      }
    }
    return total;
  }

  /// Obtiene los items del carrito agrupados por alumno.
  ///
  /// Un alumno con pagos de varios ciclos produce un único item que los
  /// contiene todos; el ámbito de ciclo se aplica dentro de [CarritoItem].
  List<CarritoItem> get itemsCarrito {
    if (alumnos == null) {
      return [];
    }

    final items = <CarritoItem>[];
    for (final alumno in alumnos!) {
      final pagos = alumno.estadoDeCuenta
          .where((pago) => _enEsteCarrito(alumno, pago))
          .toList();

      if (pagos.isNotEmpty) {
        items.add(CarritoItem(alumno: alumno, pagos: pagos));
      }
    }
    return items;
  }

  /// Genera la referencia para el pago (IDs separados por D).
  /// Ejemplo: "5358D5359D5360"
  String get referenciaPago {
    // Solo los pagos de este emisor: cada carrito se cobra en su propia
    // transacción, y por tanto lleva su propia referencia. Meter aquí los del
    // otro emisor mandaría a Adquira IDs que ese cobro no incluye.
    final allIds = <int>[];
    if (alumnos != null) {
      for (final alumno in alumnos!) {
        for (final pago in alumno.estadoDeCuenta) {
          if (_enEsteCarrito(alumno, pago)) {
            allIds.add(pago.id);
          }
        }
      }
    }
    return _politica.generarReferencia(allIds);
  }

  /// Longitud actual de la referencia de pago.
  int get longitudReferencia => referenciaPago.length;

  /// Indica si la referencia cabe dentro del límite de Adquira México.
  ///
  /// Cuando es `false`, el pago no puede procesarse y el usuario debe
  /// reducir la cantidad de pagos seleccionados.
  bool get referenciaValida =>
      referenciaPago.isEmpty ||
      _politica.referenciaDentroDelLimite(referenciaPago);

  @override
  List<Object?> get props => [
        alumnos,
        pagosSeleccionados,
        isLoading,
        isProcesandoPago,
        errorMessage,
        errorDeCarga,
        motivoFallo,
        avisoPrevio,
        pagoData,
        pagoExitoso,
        mensajeExito,
      ];
}

/// Representa un item del carrito (alumno con sus pagos seleccionados).
class CarritoItem {
  final Alumno alumno;
  final List<EstadoDeCuenta> pagos;

  const CarritoItem({
    required this.alumno,
    required this.pagos,
  });

  /// Total de los pagos de este alumno.
  double get subtotal {
    return pagos.fold(0.0, (sum, pago) => sum + pago.total);
  }

  /// ID del pago más alto SOLO de los que tienen aceptaPagosDiversos = true,
  /// **dentro del ámbito de [pago]**: ciclo, emisor, concepto y tipo de deuda.
  ///
  /// Cada ámbito tiene su propio máximo, así que quitar del carrito la última
  /// parcialidad de un concepto no depende de lo que haya de los demás. Los
  /// pagos sin pagos diversos se pueden eliminar libremente.
  int? maxPagoIdConPagosDiversos(EstadoDeCuenta pago) {
    final pagosConDiversos = pagos
        .where((p) => p.aceptaPagosDiversos)
        .delMismoAmbitoQue(pago);
    if (pagosConDiversos.isEmpty) {
      return null;
    }
    return pagosConDiversos.last.id;
  }

  /// Verifica si un pago específico se puede eliminar.
  /// - Si aceptaPagosDiversos = false: Siempre se puede eliminar
  /// - Si aceptaPagosDiversos = true: Solo si es el ID más alto de los que
  ///   aceptan pagos diversos dentro de su mismo ámbito.
  bool puedeEliminarPago(int pagoId) {
    final pago = pagos.firstWhere(
      (p) => p.id == pagoId,
      orElse: () => throw Exception('Pago no encontrado'),
    );

    // Si no acepta pagos diversos, se puede eliminar libremente
    if (!pago.aceptaPagosDiversos) {
      return true;
    }

    // Si acepta pagos diversos, solo puede eliminarse si es el ID más alto
    // de su propio ámbito
    return pagoId == maxPagoIdConPagosDiversos(pago);
  }
}
