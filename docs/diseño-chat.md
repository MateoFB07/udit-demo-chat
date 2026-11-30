# Diseño Técnico del Sistema de Chat (PSP y AD) - Equipo 6

- **Proyecto:** UDIT FP - Proyecto Integrado IT 2026/27
- **Equipo:** 2.º DAM - Equipo 6
- **Responsables:** Mateo Fernández Blasco (`MateoFB07`) y Shaghayegh Asghari (`sha2dev56`)
- **Módulo:** Programación de Servicios y Procesos y Acceso a Datos (PSP y AD) - ASIR
- **Versión:** 1.0 (Sprint 1)
- **Archivo:** `docs/diseno-chat.md`

---

## 1. Objetivo y alcance

Definir la **arquitectura concurrente, el protocolo de comunicación JSON y la evolución del transporte** para el servicio de chat en tiempo real de **UDITflix**.

- **Sprint 1 (actual):** Diseño de la arquitectura, diagramas, protocolo de mensajes JSON, concurrencia en Java y gestión de desconexiones. Sin código implementado todavía.
- **Sprint 2:** Implementación del servidor en **Java 21 LTS** (`ServerSocket` TCP en el puerto `8082`) en local con hilos, donde dos clientes de prueba intercambian mensajes sin persistencia en base de datos.
- **Sprint 3:** Despliegue en la nube de ASIR sobre **WebSocket cifrado** (`wss://equipo6.proyecto.udit.es/chat` detrás de Nginx) y persistencia del historial por conversación en **MongoDB** (`puerto 27017`), manteniéndose **MySQL** (`puerto 3306`) separado únicamente para el catálogo.

---

## 2. Arquitectura y participantes del sistema

El servidor de chat corre como un proceso independiente de la API REST (PHP + MySQL `3306` para el catálogo) y utiliza **MongoDB (`27017`)** en el Sprint 3 para guardar y recuperar mensajes.

### 2.1 Participantes

- **Cliente (APP Flutter):** Abre la conexión con el servidor, envía los eventos del usuario y muestra los mensajes en pantalla.
- **`ServidorChat`:** Abre el `ServerSocket` en el puerto `8082`, espera nuevas conexiones y crea un manejador para cada cliente.
- **`ManejadorConexion`:** Atiende a un cliente conectado (uno por conexión, ejecutándose en su propio hilo `Thread`), lee sus tramas JSON y le envía los mensajes que le llegan.
- **`GestorConversaciones`:** Mantiene el registro de quién está conectado en cada conversación y reparte cada mensaje a sus participantes activos.
- **Persistencia (`MongoDB` - Sprint 3, AD):** Guarda y recupera el historial de mensajes por `conversacionId`.

~~~mermaid
flowchart LR
    APP["APP Móvil<br/>(Flutter · DAM)"] -->|"HTTPS / WSS 443"| PX["Proxy Inverso<br/>Nginx (ASIR)"]
    PX -->|"/api/v1 → puerto 8081"| API["API REST PHP<br/>(Catálogo)"]
    API <-->|"Catálogo · 3306"| MYSQL[("MySQL<br/>udit_catalogo")]
    PX -->|"/chat → puerto 8082"| SRV["Servidor Chat Java 21<br/>(Hilos · PSP)"]
    SRV <-->|"Sprint 2"| MEM[("Estado en RAM<br/>(sin historial)")]
    SRV <-->|"Sprint 3 · 27017"| MG[("MongoDB<br/>uditflix_chat (AD)")]
~~~

| Característica | Sprint 2 (Entorno local) | Sprint 3 (Nube ASIR) |
|---|---|---|
| **Dirección de conexión** | `localhost:8082` | `wss://equipo6.proyecto.udit.es/chat` |
| **Protocolo de transporte** | TCP puro (`ServerSocket` / `Socket`) | WebSocket sobre TLS (`wss` terminado en Nginx) |
| **Delimitador de trama** | Un objeto JSON por línea (`\n`, UTF-8) | Un objeto JSON por frame de texto WebSocket |
| **Almacenamiento del chat** | Solo estado en RAM (sin persistencia) | **MongoDB** (`puerto 27017`, base `uditflix_chat`) |
| **Almacenamiento de catálogo** | **MySQL** (`puerto 3306`, separado) | **MySQL** (`puerto 3306`, separado) |

> **Desacoplamiento del transporte:** El protocolo JSON no cambia entre sprints; en el Sprint 3 solo cambia la capa de transporte (`ServerSocket` $\rightarrow$ `WebSocket` mediante librería de *handshake*), manteniendo intacta la lógica de salas y validación.

---

## 3. Modelo de datos del chat

En coherencia con `docs/modelo-chat-ad.md`, el sistema trabaja con tres entidades:

1. **Usuario (`usuarioId`):** Identificado por `usr-<6 cifras>` (ej. `usr-000001`).
2. **Conversación (`conversacionId`):**
   - **Salas de contenido:** `sala-<idContenido>` (ej. `sala-vid-000001`), asociadas a un vídeo, cómic, imagen o juego del catálogo.
   - **Conversaciones directas:** `conv-<6 cifras>` (ej. `conv-000001`).
3. **Mensaje:**
   - `id`: Identificador único asignado por el servidor (ej. `msg-000123`).
   - `conversacionId`: Conversación a la que pertenece.
   - `emisorId`: Identificador del usuario que lo envía (verificado por el servidor a partir de su conexión).
   - `tipo`: Tipo de contenido (`TEXTO`).
   - `texto`: Contenido del mensaje (entre `1` y `1000` caracteres).
   - `enviadoEn`: Marca temporal en formato **ISO 8601 UTC** (`2026-11-24T16:05:10Z`) asignada por el servidor para garantizar un orden único independiente del reloj de cada móvil.

---

## 4. Protocolo de comunicación (Mensajes JSON)

Todos los mensajes intercambiados siguen una estructura JSON codificada en **UTF-8**, discriminada por el campo obligatorio **`evento`**. Cualquier campo extra no esperado es descartado por el servidor.

### 4.1 Eventos Cliente $\rightarrow$ Servidor

#### A) Unirse a una conversación (`UNIRSE`)
El cliente lo envía al conectarse para entrar en una conversación y recibir sus mensajes.

~~~json
{
  "evento": "UNIRSE",
  "conversacionId": "sala-vid-000001",
  "usuarioId": "usr-000001"
}
~~~

#### B) Enviar un mensaje (`ENVIAR`)
El cliente envía un mensaje de texto a una conversación en la que participa.

~~~json
{
  "evento": "ENVIAR",
  "conversacionId": "sala-vid-000001",
  "texto": "¡Qué buena iluminación tiene esta escena!"
}
~~~

---

### 4.2 Eventos Servidor $\rightarrow$ Cliente

#### A) Confirmación de entrada (`UNIDO`)
El servidor confirma al cliente que ha entrado correctamente en la conversación.

~~~json
{
  "evento": "UNIDO",
  "conversacionId": "sala-vid-000001"
}
~~~

#### B) Confirmación de envío (`CONFIRMACION`)
Confirma al emisor que el mensaje se recibió y procesó. El campo `entregadoA` indica a cuántos participantes conectados se les ha entregado en ese instante.

~~~json
{
  "evento": "CONFIRMACION",
  "mensajeId": "msg-000123",
  "entregadoA": 1
}
~~~

#### C) Entrega de mensaje (`MENSAJE`)
El servidor asigna `id` y `enviadoEn` (UTC) y entrega el objeto `mensaje` completo a los participantes conectados de esa conversación.

~~~json
{
  "evento": "MENSAJE",
  "mensaje": {
    "id": "msg-000123",
    "conversacionId": "sala-vid-000001",
    "emisorId": "usr-000001",
    "tipo": "TEXTO",
    "texto": "¡Qué buena iluminación tiene esta escena!",
    "enviadoEn": "2026-11-24T16:05:10Z"
  }
}
~~~

#### D) Notificación de error (`ERROR`)
Respuesta enviada únicamente al cliente que provocó el fallo.

~~~json
{
  "evento": "ERROR",
  "codigo": "NO_PARTICIPANTE",
  "mensaje": "No perteneces a la conversación sala-vid-000001"
}
~~~

| Código de error | Motivo |
|---|---|
| `FORMATO_INVALIDO` | El JSON está mal formado o falta el campo `evento`. |
| `MENSAJE_INVALIDO` | El campo `texto` está vacío o supera los `1000` caracteres. |
| `NO_PARTICIPANTE` | El usuario intenta escribir en una conversación a la que no pertenece. |
| `CONVERSACION_NO_EXISTE` | El `conversacionId` indicado no corresponde a ninguna conversación válida. |
| `ERROR_INTERNO` | Fallo inesperado en el servidor durante el procesamiento o guardado. |

---

## 5. Recorrido de un mensaje (Diagrama de secuencia)

1. El cliente envía `ENVIAR` con `conversacionId` y `texto`.
2. El servidor valida el formato JSON, que `texto` tenga entre `1` y `1000` caracteres y que el usuario pertenezca a la conversación.
3. El servidor asigna `id` único y `enviadoEn` en UTC.
4. En Sprint 3, guarda el mensaje en MongoDB (`uditflix_chat`).
5. El servidor busca los participantes conectados en `GestorConversaciones`, envía `MENSAJE` a los destinatarios activos y responde `CONFIRMACION` al emisor indicando `entregadoA`.

~~~mermaid
sequenceDiagram
    actor C1 as Cliente 1 (MateoFB07)
    actor C2 as Cliente 2 (sha2dev56)
    participant S as Servidor Chat (Java :8082)
    participant DB as Persistencia (MongoDB · Sprint 3)

    C1->>S: {"evento":"UNIRSE","conversacionId":"sala-vid-000001","usuarioId":"usr-000001"}
    S-->>C1: {"evento":"UNIDO","conversacionId":"sala-vid-000001"}

    C2->>S: {"evento":"UNIRSE","conversacionId":"sala-vid-000001","usuarioId":"usr-000002"}
    S-->>C2: {"evento":"UNIDO","conversacionId":"sala-vid-000001"}

    C1->>S: {"evento":"ENVIAR","conversacionId":"sala-vid-000001","texto":"Hola"}
    S->>S: Validar (1..1000 chars) + asignar id y enviadoEn (UTC)
    S->>DB: Guardar mensaje (Sprint 3)
    S-->>C2: {"evento":"MENSAJE","mensaje":{"id":"msg-000123",...}}
    S-->>C1: {"evento":"CONFIRMACION","mensajeId":"msg-000123","entregadoA":1}
~~~

---

## 6. Concurrencia y sincronización en Java (PSP)

Para atender a varios clientes simultáneos sin bloqueos ni condiciones de carrera:

- **Modelo de hilos:** `ServidorChat` acepta conexiones en el puerto `8082` y lanza un hilo (`Thread`) con una instancia de `ManejadorConexion` por cada cliente conectado (en Sprint 2 un hilo por conexión; si crecieran las conexiones, se valorará un `ExecutorService`).
- **Estructuras y datos compartidos:**

| Dato compartido | Riesgo de concurrencia | Solución propuesta |
|---|---|---|
| Mapa de conversaciones y usuarios conectados (`GestorConversaciones`) | Dos hilos modifican o leen la sala a la vez (`ConcurrentModificationException`) | `ConcurrentHashMap<String, Set<ManejadorConexion>>` con `ConcurrentHashMap.newKeySet()` |
| Escritura en el `OutputStream` / `PrintWriter` de un cliente | Dos hilos envían tramas a la vez al mismo cliente y mezclan los bytes | Sincronizar (`synchronized`) el método de envío dentro de cada `ManejadorConexion` |
| Generación del `id` de mensaje (`msg-000123`) | Dos hilos generan el mismo identificador simultáneamente | `AtomicLong` (o `UUID`) |

- **Limpieza al desconectar:** Si un cliente cierra la app o pierde conexión (`IOException` o `readLine() == null`), el bloque `finally` de `ManejadorConexion` lo da de baja en `GestorConversaciones` y cierra su `Socket` y flujos (`BufferedReader` / `PrintWriter`).

---

## 7. Gestión de usuarios desconectados

Cuando un participante de la conversación no está conectado en el momento de enviar un mensaje, el comportamiento evoluciona por sprint:

- **Sprint 2 (Opción A - Informar):** No hay base de datos de mensajes todavía. El servidor procesa el envío y responde al emisor con `CONFIRMACION` indicando `"entregadoA": 0` para que la app sepa que el destinatario no estaba en línea.
- **Sprint 3 (Opción B - Guardar y entregar después):** El servidor guarda el mensaje en **MongoDB (`uditflix_chat`)** igualmente y responde `CONFIRMACION` (`"entregadoA": 0`). Cuando el usuario vuelve a conectarse y abre la conversación, la app recupera los mensajes pendientes desde el historial.

---

## 8. Validación, seguridad y buenas prácticas

- **Validación de entrada:** `texto` obligatorio entre `1` y `1000` caracteres; solo pueden escribir los usuarios unidos a esa conversación y se descarta cualquier campo JSON no previsto.
- **Identidad del emisor:** El servidor asigna `emisorId` a partir de la sesión asociada a esa conexión. *(Limitación conocida del Sprint 1/2: al no haber autenticación todavía, el `usuarioId` recibido en `UNIRSE` se acepta directamente hasta integrar el login en el Sprint 3).*
- **Transporte seguro:** El puerto `8082` solo escucha en red interna; el tráfico externo pasa cifrado (`wss://`) a través del proxy inverso Nginx de ASIR en el puerto `443`.
- **Privacidad en logs:** Los registros del servidor trazan eventos de conexión, desconexión y errores de protocolo, **nunca** el contenido de los mensajes privados.

---

## 9. Checklist de entrega (Sprint 1)

- [x] Participantes identificados (`Cliente`, `ServidorChat`, `ManejadorConexion`, `GestorConversaciones`).
- [x] Modelo de datos definido (`Usuario`, `Conversación` y `Mensaje`).
- [x] Protocolo JSON cerrado con eventos (`UNIRSE`, `ENVIAR`, `UNIDO`, `CONFIRMACION`, `MENSAJE`, `ERROR`) y códigos de error exactos.
- [x] Recorrido completo del mensaje documentado con validación, confirmación y diagrama de secuencia.
- [x] Concurrencia en Java especificada (`Thread`, `ConcurrentHashMap`, envío sincronizado y `AtomicLong`).
- [x] Estrategia de desconexión definida (Opción A en Sprint 2, Opción B con historial en Sprint 3).
- [x] Alineado con `docs/acuerdo-tecnico.md`, `docs/api-spec.md` y `docs/modelo-chat-ad.md`.