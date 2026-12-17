import 'dart:async';
import 'dart:html' as html;
import 'dart:convert';
import 'dart:typed_data';

export 'selector_archivo.dart' show ArchivoSeleccionado;
import 'selector_archivo.dart';

/// Abre el selector de archivos del navegador y devuelve el archivo elegido.
/// "accept" indica qué tipos se permiten (ej. "image/*", "video/*", "audio/*").
Future<ArchivoSeleccionado?> seleccionarArchivo(String accept) async {
  final input = html.FileUploadInputElement()..accept = accept;
  input.click();

  // Esperamos a que el usuario elija un archivo.
  await input.onChange.first;
  final files = input.files;
  if (files == null || files.isEmpty) return null;
  final file = files.first;

  // Para imágenes, las reducimos antes de enviarlas (para que no sean enormes).
  if (accept.startsWith('image/')) {
    final reducido = await _reducirImagen(file);
    if (reducido != null) return reducido;
    // si falla la reducción, seguimos con la lectura normal
  }

  final reader = html.FileReader();
  final completer = Completer<ArchivoSeleccionado?>();
  reader.onLoadEnd.listen((_) {
    final result = reader.result;
    Uint8List? bytes;
    if (result is Uint8List) {
      bytes = result;
    } else if (result is ByteBuffer) {
      bytes = result.asUint8List();
    } else if (result is List<int>) {
      bytes = Uint8List.fromList(result);
    }
    if (bytes == null) {
      completer.complete(null);
      return;
    }
    completer.complete(ArchivoSeleccionado(
      nombre: file.name,
      mime: file.type.isEmpty ? 'application/octet-stream' : file.type,
      bytes: bytes,
    ));
  });
  reader.onError.listen((_) => completer.complete(null));
  reader.readAsArrayBuffer(file);
  return completer.future;
}

Future<ArchivoSeleccionado?> _reducirImagen(html.File file) async {
  try {
    final reader = html.FileReader();
    final c = Completer<String?>();
    reader.onLoadEnd.listen((_) => c.complete(reader.result as String?));
    reader.onError.listen((_) => c.complete(null));
    reader.readAsDataUrl(file);
    final dataUrl = await c.future;
    if (dataUrl == null) return null;

    final img = html.ImageElement();
    final c2 = Completer<bool>();
    img.onLoad.listen((_) => c2.complete(true));
    img.onError.listen((_) => c2.complete(false));
    img.src = dataUrl;
    final ok = await c2.future;
    if (!ok) return null;

    // Redimensionamos si es grande (máximo 1024px).
    final maxLado = 1024;
    var w = img.width ?? 1024;
    var h = img.height ?? 1024;
    if (w > maxLado || h > maxLado) {
      final escala = w > h ? maxLado / w : maxLado / h;
      w = (w * escala).round();
      h = (h * escala).round();
    }
    final canvas = html.CanvasElement(width: w, height: h);
    canvas.context2D.drawImageScaled(img, 0, 0, w, h);
    final outDataUrl = canvas.toDataUrl('image/jpeg', 0.75);
    // data:image/jpeg;base64,....
    final base64Part = outDataUrl.split(',').last;
    final bytes = base64Decode(base64Part);
    // nombre con .jpg
    var nombre = file.name;
    final punto = nombre.lastIndexOf('.');
    if (punto > 0) nombre = nombre.substring(0, punto);
    nombre = '$nombre.jpg';
    return ArchivoSeleccionado(nombre: nombre, mime: 'image/jpeg', bytes: bytes);
  } catch (_) {
    return null;
  }
}

/// Abre una URL en una nueva pestaña del navegador.
void abrirEnNuevaPestana(String url) {
  html.window.open(url, '_blank');
}
