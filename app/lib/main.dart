import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// Dirección del servidor WebSocket.
// - Si se pasa --dart-define=SERVIDOR=..., se usa ese valor.
// - Si la web se sirve desde un host real (p. ej. Render), usa ese mismo host.
// - En local (navegador/escritorio) usa ws://localhost:8080.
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

// Conversación fija de la demo (la misma que usa la página de prueba HTML).
const String conversacionId = 'sala-demo';

void main() {
  runApp(const AplicacionChat());
}

/// Aplicación raíz: configura el tema y muestra la pantalla de nombre.
class AplicacionChat extends StatelessWidget {
  const AplicacionChat({super.key});

  @override
  Widget build(BuildContext context) {
    // Tema claro, moderno y sencillo (Material 3).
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
    // Liberamos el controlador cuando la pantalla se destruye.
    _controladorNombre.dispose();
    super.dispose();
  }

  void _entrar() {
    final nombre = _controladorNombre.text.trim();
    if (nombre.isEmpty) {
      return; // no entramos sin nombre
    }
    // Navegamos a la pantalla de chat pasando el nombre elegido.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PantallaChat(nombreUsuario: nombre),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Fondo con degradado para darle un aspecto moderno.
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 36,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Icono/logo sencillo.
                        Container(
                          width: 72,
                          height: 72,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)],
                            ),
                          ),
                          child: const Icon(
                            Icons.chat_bubble_rounded,
                            color: Colors.white,
                            size: 36,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'UDIT Chat',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1F2340),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Entra con tu nombre y chatea en tiempo real',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: Color(0xFF6B7287),
                          ),
                        ),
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
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (_) => _entrar(), // Enter también entra
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _entrar,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: const Color(0xFF5B5FE9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Text(
                            'Entrar al chat',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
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
  final String texto;

  MensajeChat(this.emisor, this.texto);
}

/// Pantalla 2: el chat. Se conecta al servidor, envía UNIRSE y muestra mensajes.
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

  // Mensajes guardados por conversación (general y privadas).
  final Map<String, List<MensajeChat>> _mensajesPorConversacion = {};
  final Set<String> _conversacionesUnidas = {};
  List<String> _usuariosConectados = [];

  // Conversación que se está mostrando ahora.
  String _conversacionActualId = conversacionId; // sala general por defecto
  String _tituloActual = 'Sala general';

  String _estado = 'Conectando...';
  bool _conectado = false;

  List<MensajeChat> get _mensajesActuales =>
      _mensajesPorConversacion[_conversacionActualId] ?? [];

  @override
  void initState() {
    super.initState();
    // 1. Abrimos la conexión WebSocket con el servidor.
    _canal = WebSocketChannel.connect(Uri.parse(direccionServidor));

    // 2. Nos unimos a la sala general.
    _unirseA(conversacionId);

    setState(() {
      _estado = 'Conectado como ${widget.nombreUsuario}';
      _conectado = true;
    });

    // 3. Escuchamos todo lo que llega del servidor.
    _canal.stream.listen(
      _alRecibirDatos,
      onError: (error) {
        _cambiarEstado('Error de conexión', conectado: false);
      },
      onDone: () {
        _cambiarEstado('Desconectado', conectado: false);
      },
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

  /// Se ejecuta cada vez que llega un mensaje del servidor.
  void _alRecibirDatos(dynamic datosBrutos) {
    final datos = jsonDecode(datosBrutos as String) as Map<String, dynamic>;
    final evento = datos['evento'];

    // El switch sobre el evento: el mismo patrón que SesionCliente, en el cliente.
    switch (evento) {
      case 'HISTORIAL':
        // El servidor envía los mensajes guardados al unirse.
        final conv = (datos['conversacionId'] ?? _conversacionActualId) as String;
        final lista = datos['mensajes'] as List<dynamic>;
        final mensajes = <MensajeChat>[];
        for (final item in lista) {
          final m = item as Map<String, dynamic>;
          mensajes.add(MensajeChat(m['emisorId'] as String, m['texto'] as String));
        }
        setState(() {
          _mensajesPorConversacion[conv] = mensajes;
        });
        if (conv == _conversacionActualId) _bajarAlFinal();
        break;

      case 'MENSAJE':
        // Llega un mensaje nuevo en tiempo real.
        final m = datos['mensaje'] as Map<String, dynamic>;
        final conv = (m['conversacionId'] ?? _conversacionActualId) as String;
        final mensaje = MensajeChat(m['emisorId'] as String, m['texto'] as String);
        setState(() {
          _mensajesPorConversacion.putIfAbsent(conv, () => []);
          _mensajesPorConversacion[conv]!.add(mensaje);
        });
        if (conv == _conversacionActualId) _bajarAlFinal();
        break;

      case 'USUARIOS':
        // Lista de usuarios conectados (presencia) en una conversación.
        final conv = (datos['conversacionId'] ?? '') as String;
        if (conv == conversacionId) {
          final lista = (datos['usuarios'] as List<dynamic>).cast<String>();
          setState(() {
            _usuariosConectados = lista;
          });
        }
        break;

      case 'ERROR':
        // El servidor nos indica un problema (código estable + mensaje).
        final codigo = datos['codigo'];
        final mensaje = datos['mensaje'];
        _mostrarAviso('Error $codigo: $mensaje');
        break;

      default:
        // Evento desconocido: lo ignoramos (no rompe la app).
        break;
    }
  }

  /// Desplaza la lista al final para que se vea el último mensaje.
  void _bajarAlFinal() {
    // Esperamos a que se dibuje el nuevo mensaje antes de hacer scroll.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _enviarMensaje() {
    final texto = _controladorMensaje.text.trim();
    if (texto.isEmpty) {
      return;
    }
    // Enviamos ENVIAR. Solo conversacionId y texto: el servidor pone el resto.
    _canal.sink.add(jsonEncode({
      'evento': 'ENVIAR',
      'conversacionId': _conversacionActualId,
      'texto': texto,
    }));
    _controladorMensaje.clear();
  }

  void _cambiarEstado(String nuevoEstado, {bool? conectado}) {
    if (!mounted) return; // la pantalla ya no existe
    setState(() {
      _estado = nuevoEstado;
      if (conectado != null) {
        _conectado = conectado;
      }
    });
  }

  void _mostrarAviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // Color estable por usuario (mismo nombre -> mismo color) para distinguirlos.
  Color _colorPara(String nombre) {
    const colores = [
      Color(0xFF5B5FE9),
      Color(0xFF0EA5A6),
      Color(0xFFEF6C6C),
      Color(0xFFF59E0B),
      Color(0xFF3B82F6),
      Color(0xFF8B5CF6),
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
    // Cerramos la conexión al salir de la pantalla (ciclo de vida).
    _canal.sink.close();
    _controladorMensaje.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // Fondo suave para que resalten las burbujas.
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFECEBFF), Color(0xFFF7F8FC)],
          ),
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
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Volver',
            ),
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)],
                ),
              ),
              child: const Icon(Icons.forum_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tituloActual,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1F2340),
                    ),
                  ),
                  Text(
                    _estado,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7287)),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _conectado ? const Color(0xFFE8FAF0) : const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: _conectado ? const Color(0xFF22A06A) : const Color(0xFFE05A5A),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _conectado ? 'En línea' : 'Offline',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _conectado ? const Color(0xFF1E8E5A) : const Color(0xFFD14B4B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Selector: chat general o chat privado con alguien conectado.
  Widget _construirSelectorConversacion() {
    final otros = _usuariosConectados.where((u) => u != widget.nombreUsuario).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(color: Color(0x10000000), blurRadius: 10, offset: Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ChoiceChip(
                  label: const Text('General'),
                  selected: _conversacionActualId == conversacionId,
                  onSelected: (_) => _abrirGeneral(),
                ),
                const SizedBox(width: 8),
                Text(
                  'Conectados (${otros.length})',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF6B7287)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (otros.isEmpty)
              const Text(
                'Nadie más conectado ahora. Abre otra pestaña para probar un chat privado.',
                style: TextStyle(fontSize: 12, color: Color(0xFF6B7287)),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final nombre in otros)
                    ActionChip(
                      avatar: CircleAvatar(
                        backgroundColor: _colorPara(nombre).withValues(alpha: 0.2),
                        child: Text(
                          _inicialDe(nombre),
                          style: TextStyle(fontSize: 11, color: _colorPara(nombre)),
                        ),
                      ),
                      label: Text(nombre),
                      onPressed: () => _abrirPrivado(nombre),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _construirListaMensajes() {
    final mensajes = _mensajesActuales;
    if (mensajes.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no hay mensajes.\n¡Sé el primero en saludar! 👋',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Color(0xFF6B7287), height: 1.5),
          ),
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
            CircleAvatar(
              radius: 18,
              backgroundColor: colorAutor.withValues(alpha: 0.15),
              child: Text(
                _inicialDe(mensaje.emisor),
                style: TextStyle(color: colorAutor, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: burbujaColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(esMio ? 20 : 6),
                  bottomRight: Radius.circular(esMio ? 6 : 20),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x12000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment:
                    esMio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (!esMio)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        mensaje.emisor,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colorAutor,
                        ),
                      ),
                    ),
                  Text(
                    mensaje.texto,
                    style: TextStyle(fontSize: 15, color: textoColor, height: 1.35),
                  ),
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controladorMensaje,
                textInputAction: TextInputAction.send,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Escribe un mensaje...',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onSubmitted: (_) => _enviarMensaje(),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF5B5FE9), Color(0xFF8E6CFF)],
                ),
              ),
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Colors.white),
                onPressed: _enviarMensaje,
                tooltip: 'Enviar',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
