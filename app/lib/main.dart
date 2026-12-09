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

/// Aplicación raíz: solo configura el tema y muestra la pantalla de nombre.
class AplicacionChat extends StatelessWidget {
  const AplicacionChat({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UDIT Chat',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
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
      appBar: AppBar(title: const Text('UDIT Chat')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Escribe tu nombre para entrar al chat',
              style: TextStyle(fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controladorNombre,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _entrar(), // Enter también entra
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _entrar, child: const Text('Entrar')),
          ],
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
  final List<MensajeChat> _mensajes = [];
  String _estado = 'Conectando...';

  @override
  void initState() {
    super.initState();
    // 1. Abrimos la conexión WebSocket con el servidor.
    _canal = WebSocketChannel.connect(Uri.parse(direccionServidor));

    // 2. Enviamos UNIRSE. El cliente SOLO envía conversacionId y usuarioId;
    //    nunca envía emisor, id ni fecha: eso lo pone el servidor.
    _canal.sink.add(jsonEncode({
      'evento': 'UNIRSE',
      'conversacionId': conversacionId,
      'usuarioId': widget.nombreUsuario,
    }));

    setState(() {
      _estado = 'Conectado como ${widget.nombreUsuario}';
    });

    // 3. Escuchamos todo lo que llega del servidor.
    _canal.stream.listen(
      _alRecibirDatos,
      onError: (error) {
        _cambiarEstado('Error de conexión');
      },
      onDone: () {
        _cambiarEstado('Desconectado');
      },
    );
  }

  /// Se ejecuta cada vez que llega un mensaje del servidor.
  void _alRecibirDatos(dynamic datosBrutos) {
    final datos = jsonDecode(datosBrutos as String) as Map<String, dynamic>;
    final evento = datos['evento'];

    // El switch sobre el evento: el mismo patrón que SesionCliente, en el cliente.
    switch (evento) {
      case 'HISTORIAL':
        // El servidor envía los mensajes guardados al unirse.
        final lista = datos['mensajes'] as List<dynamic>;
        setState(() {
          _mensajes.clear();
          for (final item in lista) {
            final m = item as Map<String, dynamic>;
            _mensajes.add(MensajeChat(m['emisorId'] as String, m['texto'] as String));
          }
        });
        _bajarAlFinal();
        break;

      case 'MENSAJE':
        // Llega un mensaje nuevo en tiempo real.
        final m = datos['mensaje'] as Map<String, dynamic>;
        setState(() {
          _mensajes.add(MensajeChat(m['emisorId'] as String, m['texto'] as String));
        });
        _bajarAlFinal();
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
      'conversacionId': conversacionId,
      'texto': texto,
    }));
    _controladorMensaje.clear();
  }

  void _cambiarEstado(String nuevoEstado) {
    if (!mounted) return; // la pantalla ya no existe
    setState(() {
      _estado = nuevoEstado;
    });
  }

  void _mostrarAviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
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
      appBar: AppBar(
        title: Text('Chat · $conversacionId'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_estado, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ),
      body: Column(
        children: [
          // Lista de mensajes. setState la redibuja cuando llega uno nuevo.
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(8),
              itemCount: _mensajes.length,
              itemBuilder: (context, indice) {
                final mensaje = _mensajes[indice];
                final esMio = mensaje.emisor == widget.nombreUsuario;
                return Align(
                  alignment: esMio ? Alignment.centerRight : Alignment.centerLeft,
                  child: Card(
                    color: esMio ? Colors.indigo.shade50 : Colors.grey.shade100,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mensaje.emisor,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(mensaje.texto),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          // Caja de texto + botón enviar.
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controladorMensaje,
                    decoration: const InputDecoration(
                      hintText: 'Escribe un mensaje',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _enviarMensaje(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: _enviarMensaje,
                  tooltip: 'Enviar',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
