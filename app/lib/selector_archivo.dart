import 'dart:typed_data';

/// Resultado de elegir un archivo (nombre, tipo mime y bytes).
class ArchivoSeleccionado {
  final String nombre;
  final String mime;
  final Uint8List bytes;

  ArchivoSeleccionado({required this.nombre, required this.mime, required this.bytes});
}

/// Abre el selector de archivos. En plataformas no web devuelve null.
/// (En la demo web se usa la implementación de selector_archivo_web.dart).
Future<ArchivoSeleccionado?> seleccionarArchivo(String accept) async {
  return null;
}

/// Abre una URL en una nueva pestaña (solo web). En otras plataformas no hace nada.
void abrirEnNuevaPestana(String url) {
  // No disponible fuera de web.
}
