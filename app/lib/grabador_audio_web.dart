import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'selector_archivo.dart';

html.MediaRecorder? _recorder;
html.MediaStream? _stream;
List<html.Blob> _chunks = [];
Completer<ArchivoSeleccionado?>? _completer;
String _mime = 'audio/webm';

/// En web la grabación está soportada si el navegador expone getUserMedia.
bool get grabacionSoportada => html.window.navigator.mediaDevices != null;

Future<bool> iniciarGrabacion() async {
  final mediaDevices = html.window.navigator.mediaDevices;
  if (mediaDevices == null) return false;
  try {
    _stream = await mediaDevices.getUserMedia({'audio': true});
    _chunks = [];

    // Elegimos un tipo de audio que soporte el navegador.
    _mime = 'audio/webm';
    try {
      if (html.MediaRecorder.isTypeSupported('audio/webm;codecs=opus')) {
        _mime = 'audio/webm;codecs=opus';
      } else if (html.MediaRecorder.isTypeSupported('audio/webm')) {
        _mime = 'audio/webm';
      } else if (html.MediaRecorder.isTypeSupported('audio/mp4')) {
        _mime = 'audio/mp4';
      }
    } catch (_) {
      _mime = 'audio/webm';
    }

    _recorder = html.MediaRecorder(_stream!, {'mimeType': _mime});
    _completer = Completer<ArchivoSeleccionado?>();

    _recorder!.addEventListener('dataavailable', (event) {
      final e = event as html.BlobEvent;
      final data = e.data;
      if (data != null && data.size > 0) {
        _chunks.add(data);
      }
    });

    _recorder!.addEventListener('stop', (_) async {
      try {
        final blob = html.Blob(_chunks, _mime);
        if (blob.size == 0) {
          _completer?.complete(null);
          _limpiar();
          return;
        }
        final reader = html.FileReader();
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
          if (bytes != null && bytes.isNotEmpty) {
            final nombre = _mime.contains('mp4') ? 'nota-voz.mp4' : 'nota-voz.webm';
            _completer?.complete(ArchivoSeleccionado(nombre: nombre, mime: _mime, bytes: bytes));
          } else {
            _completer?.complete(null);
          }
          _limpiar();
        });
        reader.onError.listen((_) {
          _completer?.complete(null);
          _limpiar();
        });
        reader.readAsArrayBuffer(blob);
      } catch (_) {
        _completer?.complete(null);
        _limpiar();
      }
    });

    // timeslice: hace que lleguen datos periódicamente (evita blob vacío).
    _recorder!.start(250);
    return true;
  } catch (e) {
    _limpiar();
    return false;
  }
}

Future<ArchivoSeleccionado?> detenerGrabacion() async {
  final recorder = _recorder;
  final completer = _completer;
  if (recorder == null || completer == null) return null;
  try {
    if (recorder.state == 'recording') {
      // Pedimos el último trozo antes de parar.
      try {
        recorder.requestData();
      } catch (_) {}
      recorder.stop();
    } else {
      _limpiar();
      return null;
    }
  } catch (_) {
    _limpiar();
    return null;
  }
  return completer.future;
}

void _limpiar() {
  try {
    _stream?.getTracks().forEach((t) => t.stop());
  } catch (_) {}
  _stream = null;
  _recorder = null;
  _chunks = [];
}
