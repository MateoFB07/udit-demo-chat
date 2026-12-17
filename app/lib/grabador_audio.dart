import 'selector_archivo.dart';

/// Stub (plataformas no web): la grabación no está disponible.
bool get grabacionSoportada => false;

Future<bool> iniciarGrabacion() async => false;

Future<ArchivoSeleccionado?> detenerGrabacion() async => null;
