import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'selector_archivo.dart'
    if (dart.library.html) 'selector_archivo_web.dart';
import 'grabador_audio.dart'
    if (dart.library.html) 'grabador_audio_web.dart';
import 'reproductor_media.dart'
    if (dart.library.html) 'reproductor_media_web.dart';

// Dirección del servidor WebSocket.
String _calcularDireccionServidor() {
  const configurada = String.fromEnvironment('SERVIDOR');
  if (configurada.isNotEmpty) {
    return configurada;
  }

  final base = Uri.base;
  final esWeb = base.scheme == 'http' || base.scheme == 'https';
  final esLocal = base.host == 'localhost' || base.host == '127.0.0.1';
  if (esWeb && !esLocal) {
    final esquemaWs = base.scheme == 'https' ? 'wss' : 'ws';
    final puerto = base.hasPort ? ':${base.port}' : '';
    // /ws: en Render nginx sirve la web en / y reenvía WebSocket en /ws al Java.
    return '$esquemaWs://${base.host}$puerto/ws';
  }

  // Local (navegador/escritorio). En emulador Android sería ws://10.0.2.2:8080.
  return 'ws://localhost:8080';
}

final String direccionServidor = _calcularDireccionServidor();

// Conversación fija de la demo (sala general).
const String conversacionId = 'sala-demo';

void main() {
  runApp(const AplicacionChat());
}

/// Aplicación raíz: configura el tema y muestra la pantalla de nombre.
class AplicacionChat extends StatelessWidget {
  const AplicacionChat({super.key});

  @override
  Widget build(BuildContext context) {
    final esquema = ColorScheme.fromSeed(
      seedColor: const Color(0xFF5B5FE9),
      brightness: Brightness.light,
    );
    return MaterialApp(
      title: 'UDIT Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: esquema,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF3F4FB),
      ),
      home: const PantallaNombre(),
    );
  }
}

/// Pantalla 1: pide el nombre y entra al chat.
class PantallaNombre extends StatefulWidget {
  const PantallaNombre({super.key});

  @override
  State<PantallaNombre> createState() => _PantallaNombreState();
}

class _PantallaNombreState extends State<PantallaNombre> {
  final TextEditingController _controladorNombre = TextEditingController();

  @override
  void dispose() {
    _controladorNombre.dispose();
    super.dispose();
  }

  void _entrar() {
    final nombre = _controladorNombre.text.trim();
    if (nombre.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PantallaChat(nombreUsuario: nombre),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF), Color(0xFF4FC3F7)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  elevation: 12,
                  shadowColor: Colors.black26,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)]),
                          ),
                          child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 36),
                        ),
                        const SizedBox(height: 20),
                        const Text('UDIT Chat',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Color(0xFF1F2340))),
                        const SizedBox(height: 8),
                        const Text('Entra con tu nombre y chatea en tiempo real',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 15, color: Color(0xFF6B7287))),
                        const SizedBox(height: 28),
                        TextField(
                          controller: _controladorNombre,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'Tu nombre',
                            hintText: 'Ej. ana',
                            prefixIcon: const Icon(Icons.person_outline),
                            filled: true,
                            fillColor: const Color(0xFFF6F7FB),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          ),
                          onSubmitted: (_) => _entrar(),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _entrar,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: const Color(0xFF5B5FE9),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('Entrar al chat', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Modelo sencillo para mostrar un mensaje en pantalla.
class MensajeChat {
  final String emisor;
  final String tipo; // TEXTO, IMAGEN, VIDEO, AUDIO
  final String texto;
  final String? contenido; // base64 (para media)
  final String? nombreArchivo;
  final String? mime;

  MensajeChat({
    required this.emisor,
    required this.tipo,
    required this.texto,
    this.contenido,
    this.nombreArchivo,
    this.mime,
  });
}

/// Pantalla 2: el chat.
class PantallaChat extends StatefulWidget {
  final String nombreUsuario;
  const PantallaChat({super.key, required this.nombreUsuario});

  @override
  State<PantallaChat> createState() => _PantallaChatState();
}

class _PantallaChatState extends State<PantallaChat> {
  late final WebSocketChannel _canal;
  final TextEditingController _controladorMensaje = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final Map<String, List<MensajeChat>> _mensajesPorConversacion = {};
  final Set<String> _conversacionesUnidas = {};
  List<String> _usuariosConectados = [];

  String _conversacionActualId = conversacionId;
  String _tituloActual = 'Sala general';

  String _estado = 'Conectando...';
  bool _conectado = false;
  bool _grabandoAudio = false;

  List<MensajeChat> get _mensajesActuales =>
      _mensajesPorConversacion[_conversacionActualId] ?? [];

  @override
  void initState() {
    super.initState();
    _canal = WebSocketChannel.connect(Uri.parse(direccionServidor));
    _unirseA(conversacionId);
    setState(() {
      _estado = 'Conectado como ${widget.nombreUsuario}';
      _conectado = true;
    });

    _canal.stream.listen(
      _alRecibirDatos,
      onError: (error) => _cambiarEstado('Error de conexión', conectado: false),
      onDone: () => _cambiarEstado('Desconectado', conectado: false),
    );
  }

  void _unirseA(String conversacion) {
    if (_conversacionesUnidas.contains(conversacion)) return;
    _canal.sink.add(jsonEncode({
      'evento': 'UNIRSE',
      'conversacionId': conversacion,
      'usuarioId': widget.nombreUsuario,
    }));
    _conversacionesUnidas.add(conversacion);
    _mensajesPorConversacion.putIfAbsent(conversacion, () => []);
  }

  String _idPrivadoCon(String otroUsuario) {
    final nombres = [widget.nombreUsuario, otroUsuario]..sort();
    return 'priv::${nombres[0]}::${nombres[1]}';
  }

  void _abrirGeneral() {
    _unirseA(conversacionId);
    setState(() {
      _conversacionActualId = conversacionId;
      _tituloActual = 'Sala general';
    });
    _bajarAlFinal();
  }

  void _abrirPrivado(String otroUsuario) {
    final id = _idPrivadoCon(otroUsuario);
    _unirseA(id);
    setState(() {
      _conversacionActualId = id;
      _tituloActual = 'Chat con $otroUsuario';
    });
    _bajarAlFinal();
  }

  MensajeChat _mensajeDesdeMapa(Map<String, dynamic> m) {
    return MensajeChat(
      emisor: (m['emisorId'] ?? '') as String,
      tipo: (m['tipo'] ?? 'TEXTO') as String,
      texto: (m['texto'] ?? '') as String,
      contenido: m['contenido'] as String?,
      nombreArchivo: m['nombreArchivo'] as String?,
      mime: m['mime'] as String?,
    );
  }

  void _alRecibirDatos(dynamic datosBrutos) {
    final datos = jsonDecode(datosBrutos as String) as Map<String, dynamic>;
    final evento = datos['evento'];

    switch (evento) {
      case 'HISTORIAL':
        final conv = (datos['conversacionId'] ?? _conversacionActualId) as String;
        final lista = datos['mensajes'] as List<dynamic>;
        final mensajes = <MensajeChat>[];
        for (final item in lista) {
          mensajes.add(_mensajeDesdeMapa(item as Map<String, dynamic>));
        }
        setState(() {
          _mensajesPorConversacion[conv] = mensajes;
        });
        if (conv == _conversacionActualId) _bajarAlFinal();
        break;

      case 'MENSAJE':
        final m = datos['mensaje'] as Map<String, dynamic>;
        final conv = (m['conversacionId'] ?? _conversacionActualId) as String;
        final mensaje = _mensajeDesdeMapa(m);
        setState(() {
          _mensajesPorConversacion.putIfAbsent(conv, () => []);
          _mensajesPorConversacion[conv]!.add(mensaje);
        });
        if (conv == _conversacionActualId) _bajarAlFinal();
        break;

      case 'USUARIOS':
        final conv = (datos['conversacionId'] ?? '') as String;
        if (conv == conversacionId) {
          final lista = (datos['usuarios'] as List<dynamic>).cast<String>();
          setState(() {
            _usuariosConectados = lista;
          });
        }
        break;

      case 'ERROR':
        final codigo = datos['codigo'];
        final mensaje = datos['mensaje'];
        _mostrarAviso('Error $codigo: $mensaje');
        break;

      default:
        break;
    }
  }

  /// Abre una imagen a pantalla completa al pulsarla.
  void _ampliarImagen(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _bajarAlFinal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _enviarMensaje() {
    final texto = _controladorMensaje.text.trim();
    if (texto.isEmpty) return;
    _canal.sink.add(jsonEncode({
      'evento': 'ENVIAR',
      'conversacionId': _conversacionActualId,
      'tipo': 'TEXTO',
      'texto': texto,
    }));
    _controladorMensaje.clear();
  }

  Future<void> _enviarArchivo(String tipo, String accept) async {
    final archivo = await seleccionarArchivo(accept);
    if (archivo == null) {
      _mostrarAviso('No se pudo leer el archivo.');
      return;
    }
    await _enviarArchivoSeleccionado(tipo, archivo);
  }

  Future<void> _enviarArchivoSeleccionado(String tipo, ArchivoSeleccionado archivo) async {
    // Límite sencillo en cliente para no colgar la demo (coherente con el servidor).
    final limite = (tipo == 'IMAGEN') ? 2000000 : (tipo == 'AUDIO' ? 5000000 : 10000000);
    if (archivo.bytes.length > limite) {
      _mostrarAviso('El archivo es demasiado grande para la demo.');
      return;
    }

    try {
      final contenidoBase64 = base64Encode(archivo.bytes);
      _canal.sink.add(jsonEncode({
        'evento': 'ENVIAR',
        'conversacionId': _conversacionActualId,
        'tipo': tipo,
        'texto': '',
        'contenido': contenidoBase64,
        'nombreArchivo': archivo.nombre,
        'mime': archivo.mime,
      }));
    } catch (e) {
      _mostrarAviso('No se pudo enviar el archivo.');
    }
  }

  Future<void> _alternarGrabacionAudio() async {
    if (_grabandoAudio) {
      final archivo = await detenerGrabacion();
      setState(() {
        _grabandoAudio = false;
      });
      if (archivo != null && archivo.bytes.isNotEmpty) {
        await _enviarArchivoSeleccionado('AUDIO', archivo);
      } else {
        _mostrarAviso('No se ha grabado audio. Mantén pulsado/grabando unos segundos y prueba de nuevo.');
      }
      return;
    }

    if (!grabacionSoportada) {
      _mostrarAviso('La grabación de voz no está disponible en este navegador.');
      return;
    }

    final ok = await iniciarGrabacion();
    if (!ok) {
      _mostrarAviso('No se pudo acceder al micrófono.');
      return;
    }
    setState(() {
      _grabandoAudio = true;
    });
    _mostrarAviso('Grabando audio... pulsa de nuevo para enviarlo.');
  }

  void _cambiarEstado(String nuevoEstado, {bool? conectado}) {
    if (!mounted) return;
    setState(() {
      _estado = nuevoEstado;
      if (conectado != null) _conectado = conectado;
    });
  }

  void _mostrarAviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Color _colorPara(String nombre) {
    const colores = [
      Color(0xFF5B5FE9), Color(0xFF0EA5A6), Color(0xFFEF6C6C),
      Color(0xFFF59E0B), Color(0xFF3B82F6), Color(0xFF8B5CF6),
    ];
    final indice = nombre.codeUnits.fold<int>(0, (a, b) => a + b) % colores.length;
    return colores[indice];
  }

  String _inicialDe(String nombre) {
    if (nombre.isEmpty) return '?';
    return nombre.trim().substring(0, 1).toUpperCase();
  }

  @override
  void dispose() {
    _canal.sink.close();
    _controladorMensaje.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0xFFECEBFF), Color(0xFFF7F8FC)]),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _construirCabecera(),
              _construirSelectorConversacion(),
              Expanded(child: _construirListaMensajes()),
              _construirZonaEntrada(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirCabecera() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Volver'),
            Container(
              width: 44, height: 44,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)])),
              child: const Icon(Icons.forum_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_tituloActual, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1F2340))),
                Text(_estado, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7287))),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _conectado ? const Color(0xFFE8FAF0) : const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 8, color: _conectado ? const Color(0xFF22A06A) : const Color(0xFFE05A5A)),
                const SizedBox(width: 6),
                Text(_conectado ? 'Conectado' : 'Desconectado',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                        color: _conectado ? const Color(0xFF1E8E5A) : const Color(0xFFD14B4B))),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirSelectorConversacion() {
    final otros = _usuariosConectados.where((u) => u != widget.nombreUsuario).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x10000000), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ChoiceChip(label: const Text('General'), selected: _conversacionActualId == conversacionId, onSelected: (_) => _abrirGeneral()),
            const SizedBox(width: 8),
            Text('Conectados (${otros.length})', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7287))),
          ]),
          const SizedBox(height: 8),
          if (otros.isEmpty)
            const Text('Nadie más conectado ahora. Abre otra pestaña para probar un chat privado.',
                style: TextStyle(fontSize: 12, color: Color(0xFF6B7287)))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final nombre in otros)
                ActionChip(
                  avatar: CircleAvatar(
                    backgroundColor: _colorPara(nombre).withValues(alpha: 0.2),
                    child: Text(_inicialDe(nombre), style: TextStyle(fontSize: 11, color: _colorPara(nombre))),
                  ),
                  label: Text('$nombre · conectado'),
                  onPressed: () => _abrirPrivado(nombre),
                ),
            ]),
        ]),
      ),
    );
  }

  Widget _construirListaMensajes() {
    final mensajes = _mensajesActuales;
    if (mensajes.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Aún no hay mensajes.\n¡Sé el primero en saludar! 👋',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Color(0xFF6B7287), height: 1.5)),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: mensajes.length,
      itemBuilder: (context, indice) {
        final mensaje = mensajes[indice];
        final esMio = mensaje.emisor == widget.nombreUsuario;
        return _burbujaMensaje(mensaje, esMio);
      },
    );
  }

  Widget _contenidoMensaje(MensajeChat mensaje, Color textoColor, bool esMio) {
    // Según el tipo, mostramos texto, imagen, vídeo o audio.
    if (mensaje.tipo == 'IMAGEN' && mensaje.contenido != null) {
      final bytes = base64Decode(mensaje.contenido!);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: () => _ampliarImagen(bytes),
          child: ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.memory(bytes, width: 220, fit: BoxFit.cover)),
        ),
        if (mensaje.texto.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(mensaje.texto, style: TextStyle(fontSize: 14, color: textoColor))),
      ]);
    }
    if ((mensaje.tipo == 'VIDEO' || mensaje.tipo == 'AUDIO') && mensaje.contenido != null) {
      final bytes = base64Decode(mensaje.contenido!);
      final mime = mensaje.mime ?? (mensaje.tipo == 'VIDEO' ? 'video/mp4' : 'audio/webm');
      final etiqueta = mensaje.tipo == 'VIDEO' ? 'Vídeo' : 'Mensaje de voz';
      final icono = mensaje.tipo == 'VIDEO' ? Icons.videocam_rounded : Icons.mic_rounded;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, color: textoColor, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(etiqueta, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textoColor))),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: reproductorMedia(tipo: mensaje.tipo, bytes: bytes, mime: mime),
        ),
      ]);
    }
    // TEXTO (por defecto)
    return Text(mensaje.texto, style: TextStyle(fontSize: 15, color: textoColor, height: 1.35));
  }


  Widget _burbujaMensaje(MensajeChat mensaje, bool esMio) {
    final colorAutor = _colorPara(mensaje.emisor);
    final burbujaColor = esMio ? const Color(0xFF5B5FE9) : Colors.white;
    final textoColor = esMio ? Colors.white : const Color(0xFF1F2340);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: esMio ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!esMio) ...[
            CircleAvatar(radius: 18, backgroundColor: colorAutor.withValues(alpha: 0.15),
                child: Text(_inicialDe(mensaje.emisor), style: TextStyle(color: colorAutor, fontWeight: FontWeight.w700))),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: burbujaColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20), topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(esMio ? 20 : 6), bottomRight: Radius.circular(esMio ? 6 : 20),
                ),
                boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 10, offset: Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: esMio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (!esMio)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(mensaje.emisor, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colorAutor)),
                    ),
                  _contenidoMensaje(mensaje, textoColor, esMio),
                ],
              ),
            ),
          ),
          if (esMio) const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _construirZonaEntrada() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Row(children: [
          // Botones para adjuntar imagen, vídeo o mensaje de voz (audio).
          IconButton(icon: const Icon(Icons.image_rounded, color: Color(0xFF5B5FE9)), tooltip: 'Enviar imagen',
              onPressed: () => _enviarArchivo('IMAGEN', 'image/*')),
          IconButton(icon: const Icon(Icons.videocam_rounded, color: Color(0xFF5B5FE9)), tooltip: 'Enviar vídeo',
              onPressed: () => _enviarArchivo('VIDEO', 'video/*')),
          IconButton(
              icon: Icon(_grabandoAudio ? Icons.stop_circle_rounded : Icons.mic_rounded,
                  color: _grabandoAudio ? const Color(0xFFE05A5A) : const Color(0xFF5B5FE9)),
              tooltip: _grabandoAudio ? 'Detener y enviar nota de voz' : 'Grabar mensaje de voz',
              onPressed: _alternarGrabacionAudio),
          Expanded(
            child: TextField(
              controller: _controladorMensaje,
              textInputAction: TextInputAction.send,
              minLines: 1, maxLines: 4,
              decoration: const InputDecoration(hintText: 'Escribe un mensaje...', border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 12)),
              onSubmitted: (_) => _enviarMensaje(),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)])),
            child: IconButton(icon: const Icon(Icons.send_rounded, color: Colors.white), onPressed: _enviarMensaje, tooltip: 'Enviar'),
          ),
        ]),
      ),
    );
  }
}
