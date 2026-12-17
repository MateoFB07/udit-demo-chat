import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui_web' as ui;

import 'package:flutter/widgets.dart';

int _contador = 0;

/// Muestra un reproductor de audio o vídeo (solo web) usando un elemento HTML.
Widget reproductorMedia({required String tipo, required Uint8List bytes, required String mime}) {
  final id = 'media-${_contador++}';
  final blob = html.Blob([bytes], mime);
  final url = html.Url.createObjectUrlFromBlob(blob);

  ui.platformViewRegistry.registerViewFactory(id, (int viewId) {
    if (tipo == 'VIDEO') {
      final video = html.VideoElement()
        ..src = url
        ..controls = true
        ..style.width = '220px'
        ..style.maxWidth = '100%'
        ..style.borderRadius = '12px';
      return video;
    } else {
      final audio = html.AudioElement()
        ..src = url
        ..controls = true
        ..style.width = '220px';
      return audio;
    }
  });

  final alto = tipo == 'VIDEO' ? 180.0 : 48.0;
  return SizedBox(width: 220, height: alto, child: HtmlElementView(viewType: id));
}
