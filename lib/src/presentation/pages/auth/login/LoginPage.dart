import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionBloc.dart';
import 'package:arjipagos/src/presentation/pages/actualizacion/bloc/ActualizacionEvent.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/bloc/LoginBloc.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/includes/LoginContent.dart';
import 'package:arjipagos/src/presentation/pages/auth/login/includes/LoginResponse.dart';
import 'package:arjipagos/src/presentation/widgets/BackgroundImage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  LoginBloc? bloc;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_alCambiarElFoco);

    // Revisa el modo mantenimiento al llegar al login, para que el aviso salga
    // antes de que el usuario escriba su contraseña. Se hace aquí porque a
    // esta ruta se llega por varios caminos (cierre de sesión, cerrojo,
    // cambio de contraseña, fallo de cobro, splash). Sin forzar: en el
    // arranque en frío la consulta del primer frame es de hace menos de 30 s
    // y no se repite; tras cerrar sesión, `logout()` borró la marca y sí se
    // consulta.
    context.read<ActualizacionBloc>().add(const ActualizacionVerificarEvent());
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_alCambiarElFoco);
    _scrollController.dispose();
    super.dispose();
  }

  /// Al cambiar de campo con el teclado ya abierto no hay `build` nuevo, así
  /// que el ajuste se pide desde aquí.
  void _alCambiarElFoco() {
    if (mounted && MediaQuery.viewInsetsOf(context).bottom > 0) {
      _ajustarScrollAlTeclado();
    }
  }

  /// Con el teclado abierto baja lo justo para enseñar el botón "Iniciar
  /// Sesión", **sin pasar nunca del campo en el que se está escribiendo**.
  ///
  /// Hasta la 1.0.38 bajaba siempre hasta el final: en una pantalla de
  /// 360 × 640 eso escondía el campo "Usuario" y se tecleaba a ciegas.
  void _ajustarScrollAlTeclado() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final ScrollPosition posicion = _scrollController.position;
      final double tope = _topeDelCampoActivo() ?? posicion.maxScrollExtent;
      _scrollController.animateTo(
        tope.clamp(posicion.minScrollExtent, posicion.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  /// Desplazamiento que deja el campo activo pegado al borde de arriba, o
  /// `null` si no se está escribiendo en ninguno.
  double? _topeDelCampoActivo() {
    // Se mide el campo entero, con su etiqueta, y no solo la línea de texto.
    final RenderObject? campo = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<FormFieldState<String>>()
        ?.context
        .findRenderObject();
    if (campo == null || !campo.attached) {
      return null;
    }
    return RenderAbstractViewport.maybeOf(campo)
        ?.getOffsetToReveal(campo, 0)
        .offset;
  }

  @override
  Widget build(BuildContext context) {
    bloc = BlocProvider.of<LoginBloc>(context);

    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;

    // Cada vez que el teclado aparece, recoloca el formulario
    if (keyboardHeight > 0) {
      _ajustarScrollAlTeclado();
    }

    // El fondo vive FUERA del Scaffold → nunca se recorta con el teclado.
    // El Scaffold (resizeToAvoidBottomInset: true) encoge su body cuando
    // aparece el teclado y Flutter hace scroll automático al campo activo.
    // _ajustarScrollAlTeclado() enseña además el botón de debajo, si cabe.
    return Stack(
      children: [
        const Positioned.fill(child: BackgroundImage()),
        Scaffold(
          resizeToAvoidBottomInset: true,
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              const LoginResponse(),
              SafeArea(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: LoginContent(bloc)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
