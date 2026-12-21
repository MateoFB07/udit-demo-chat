# UDIT Chat

Chat grupal en tiempo real hecho para la práctica de **PSP y AD** de 2.º DAM (UDIT FP).
El servidor es Java con Maven (sin frameworks), el cliente es Flutter y la
comunicación va por WebSocket con mensajes JSON. El historial se guarda en MongoDB.

El código está pensado para leerse en clase: pocas clases, un evento por mensaje
y comentarios que explican el porqué de cada parte.

## Capturas

Clientes web ejecutados en local con datos de ejemplo (los nombres `ana`, `lucia`
y `mateo` son ficticios):

| Landing de acceso | Pantalla para entrar |
|---|---|
| ![Página de acceso](capturas/01-landing.png) | ![Pantalla de nombre](capturas/02-entrar.png) |

| Chat en escritorio | Chat en móvil |
|---|---|
| ![Chat en escritorio](capturas/03-chat.png) | ![Chat en móvil](capturas/04-chat-movil.png) |

En la sala general se ve el historial, quién está conectado y los chats privados;
en la barra inferior se pueden enviar textos, imágenes, vídeos y notas de voz.

## Arquitectura

```text
Flutter (app/)  ──WebSocket──▶  nginx  ──/ws──▶  ServidorWebSocket (Java)
                                  │                     │
                                  ├─ /        landing    ├─ GestorConversaciones
                                  └─ /chat/   app web    └─ MongoDB (historial)
```

- **`ServidorChat`**: versión TCP con `ServerSocket` en el puerto `8082` y un hilo
  por cliente. Es la etapa inicial, útil para ver el protocolo sin WebSocket.
- **`ServidorWebSocket`**: transporte definitivo. Reutiliza `Protocolo`,
  `SesionCliente` y `GestorConversaciones` sin cambiar el formato JSON.
- **`GestorConversaciones`**: controla quién está unido a cada conversación y reparte
  cada mensaje a los participantes conectados.
- **Cliente Flutter**: se conecta a `ws://localhost:8080` en local; al servirlo desde
  una URL pública calcula solo `wss://<host>/ws`.

El protocolo usa el campo `evento`: `UNIRSE`, `ENVIAR`, `MENSAJE`, `HISTORIAL`,
`USUARIOS` y `ERROR`. Los tipos de mensaje son `TEXTO`, `IMAGEN`, `VIDEO` y `AUDIO`.
La definición completa está en [docs/diseño-chat.md](docs/diseño-chat.md).

## Estructura

```text
chat/                 servidor Java (Maven, paquete es.udit.chat)
  src/main/java/      clases del servidor y del protocolo
  src/test/java/      pruebas con JUnit 5
  web/index.html      landing (acceso a la app)
  web/chat/           cliente Flutter compilado para la web
  Dockerfile          imagen con Java + nginx para Render
app/                  cliente Flutter (código fuente)
docs/                 diseño del chat
capturas/             imágenes de esta guía
qr/                   código QR de acceso
```

## Puesta en marcha

Necesitas Java 17 o superior y Maven. Flutter solo si quieres modificar el cliente.

### 1. Servidor WebSocket con historial en MongoDB

```bash
cd chat
cp .env.example .env        # rellena MONGODB_URI con tu propia cadena
mvn -DskipTests package dependency:copy-dependencies
java -cp "target/classes:target/dependency/*" es.udit.chat.ServidorWebSocket
```

Escucha en el puerto `8080`. Si no hay `MONGODB_URI`, el servidor no arranca.
El fichero `.env` está ignorado por Git: **nunca** subas la cadena de conexión.

### 2. Servidor TCP (etapa inicial, sin MongoDB)

```bash
cd chat
java -cp "target/classes:target/dependency/*" es.udit.chat.ServidorChat
```

Escucha en el puerto `8082`. Para probarlo, abre `ClienteConsola` en otra terminal
o usa `chat/prueba-websocket.html`.

### 3. Cliente Flutter

```bash
cd app
flutter pub get
flutter run -d chrome --dart-define=SERVIDOR=ws://localhost:8080
```

En el emulador de Android cambia la dirección por `ws://10.0.2.2:8080`.
Para regenerar la web que sirve el servidor:

```bash
cd app
flutter build web --base-href /chat/ --output-dir ../chat/web/chat
```

## Pruebas

```bash
cd chat
mvn test
```

Las pruebas cubren el protocolo JSON, el reparto de mensajes entre conversaciones,
el historial en memoria y la sesión de cada cliente.

## Despliegue

`chat/Dockerfile` compila el servidor con Maven y usa nginx para:

- servir el landing en `/` y la app Flutter en `/chat/`;
- reenviar las conexiones WebSocket de `/ws` al servidor Java en el puerto interno `8081`.

Render indica el puerto público con la variable `PORT`. La URI de MongoDB se pasa
como variable de entorno `MONGODB_URI` en el servicio; no se guarda en el repositorio.
