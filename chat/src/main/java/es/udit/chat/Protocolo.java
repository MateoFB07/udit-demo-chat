package es.udit.chat;

import com.google.gson.Gson;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;

/**
 * Traduce entre el texto JSON que viaja por la red y los objetos Java.
 * No sabe nada de sockets ni de hilos: solo del formato de los mensajes.
 * Todos sus métodos son estáticos porque no guarda estado (es una "caja de herramientas").
 */
public final class Protocolo {

    // --- Nombres de los eventos (el campo "evento" del JSON) ---
    public static final String UNIRSE = "UNIRSE";
    public static final String ENVIAR = "ENVIAR";
    public static final String MENSAJE = "MENSAJE";
    public static final String HISTORIAL = "HISTORIAL";
    public static final String USUARIOS = "USUARIOS";
    public static final String ERROR = "ERROR";

    // --- Tipos de mensaje admitidos ---
    public static final String TIPO_TEXTO = "TEXTO";
    public static final String TIPO_IMAGEN = "IMAGEN";
    public static final String TIPO_VIDEO = "VIDEO";
    public static final String TIPO_AUDIO = "AUDIO";

    // --- Códigos de error (los mismos que en docs/diseno-chat.md, apartado 4.4) ---
    public static final String FORMATO_INVALIDO = "FORMATO_INVALIDO";
    public static final String MENSAJE_INVALIDO = "MENSAJE_INVALIDO";
    public static final String NO_PARTICIPANTE = "NO_PARTICIPANTE";
    public static final String ERROR_INTERNO = "ERROR_INTERNO";

    /** Longitud máxima del texto de un mensaje. */
    public static final int MAX_TEXTO = 1000;

    /**
     * Límites de tamaño del contenido (base64) para que la demo no se cuelgue.
     * Son aproximados (el base64 ocupa ~4/3 del tamaño real del archivo).
     */
    public static final int MAX_IMAGEN = 2_800_000; // ~2 MB de imagen
    public static final int MAX_AUDIO = 7_000_000;   // ~5 MB de audio
    public static final int MAX_VIDEO = 14_000_000;  // ~10 MB de vídeo

    // Un solo Gson para toda la clase: es seguro compartirlo entre hilos.
    private static final Gson GSON = new Gson();

    private Protocolo() {
        // Constructor privado: no tiene sentido crear objetos de esta clase.
    }

    // ------------------------------------------------------------------
    // Eventos que ENVÍA EL CLIENTE.
    // ------------------------------------------------------------------

    public record Unirse(String conversacionId, String usuarioId) { }

    /**
     * Datos de un ENVIAR. "tipo" indica qué se envía (TEXTO por defecto).
     * Para media, "contenido" lleva el archivo en base64.
     */
    public record Enviar(String conversacionId, String tipo, String texto,
                         String contenido, String nombreArchivo, String mime) { }

    // ------------------------------------------------------------------
    // LEER: de texto JSON a objetos Java
    // ------------------------------------------------------------------

    /** Devuelve el valor del campo "evento". */
    public static String leerEvento(String json) throws ProtocoloException {
        if (json == null || json.isBlank()) {
            throw new ProtocoloException(FORMATO_INVALIDO, "Mensaje vacío");
        }
        try {
            JsonElement raiz = JsonParser.parseString(json);
            if (!raiz.isJsonObject()) {
                throw new ProtocoloException(FORMATO_INVALIDO, "El mensaje no es un objeto JSON");
            }
            JsonElement evento = raiz.getAsJsonObject().get("evento");
            if (evento == null || !evento.isJsonPrimitive()) {
                throw new ProtocoloException(FORMATO_INVALIDO, "Falta el campo evento");
            }
            return evento.getAsString();
        } catch (JsonParseException e) {
            throw new ProtocoloException(FORMATO_INVALIDO, "JSON mal formado");
        }
    }

    /** Convierte el JSON de un evento UNIRSE y comprueba que trae sus datos. */
    public static Unirse leerUnirse(String json) throws ProtocoloException {
        Unirse unirse = convertir(json, Unirse.class);
        if (estaVacio(unirse.conversacionId()) || estaVacio(unirse.usuarioId())) {
            throw new ProtocoloException(FORMATO_INVALIDO, "Faltan conversacionId o usuarioId");
        }
        return unirse;
    }

    /** Convierte el JSON de un evento ENVIAR y lo valida según su tipo. */
    public static Enviar leerEnviar(String json) throws ProtocoloException {
        Enviar enviar = convertir(json, Enviar.class);
        if (estaVacio(enviar.conversacionId())) {
            throw new ProtocoloException(FORMATO_INVALIDO, "Falta conversacionId");
        }

        // Si no indica tipo, asumimos TEXTO (compatibilidad con clientes antiguos).
        String tipo = estaVacio(enviar.tipo()) ? TIPO_TEXTO : enviar.tipo().trim().toUpperCase();

        if (TIPO_TEXTO.equals(tipo)) {
            if (estaVacio(enviar.texto()) || enviar.texto().length() > MAX_TEXTO) {
                throw new ProtocoloException(MENSAJE_INVALIDO,
                        "El texto debe tener entre 1 y " + MAX_TEXTO + " caracteres");
            }
            // Normalizamos el tipo a TEXTO.
            return new Enviar(enviar.conversacionId(), TIPO_TEXTO, enviar.texto(),
                    null, null, null);
        }

        if (TIPO_IMAGEN.equals(tipo) || TIPO_VIDEO.equals(tipo) || TIPO_AUDIO.equals(tipo)) {
            if (estaVacio(enviar.contenido())) {
                throw new ProtocoloException(MENSAJE_INVALIDO,
                        "El mensaje de tipo " + tipo + " debe incluir contenido");
            }
            int maximo = maximoPara(tipo);
            if (enviar.contenido().length() > maximo) {
                throw new ProtocoloException(MENSAJE_INVALIDO,
                        "El archivo es demasiado grande para la demo");
            }
            String texto = enviar.texto() == null ? "" : enviar.texto();
            if (texto.length() > MAX_TEXTO) {
                throw new ProtocoloException(MENSAJE_INVALIDO,
                        "El texto debe tener como máximo " + MAX_TEXTO + " caracteres");
            }
            String nombre = estaVacio(enviar.nombreArchivo()) ? "archivo" : enviar.nombreArchivo();
            String mime = estaVacio(enviar.mime()) ? mimePorDefecto(tipo) : enviar.mime();
            return new Enviar(enviar.conversacionId(), tipo, texto,
                    enviar.contenido(), nombre, mime);
        }

        throw new ProtocoloException(FORMATO_INVALIDO, "Tipo de mensaje desconocido: " + tipo);
    }

    private static int maximoPara(String tipo) {
        return switch (tipo) {
            case TIPO_IMAGEN -> MAX_IMAGEN;
            case TIPO_AUDIO -> MAX_AUDIO;
            case TIPO_VIDEO -> MAX_VIDEO;
            default -> MAX_TEXTO;
        };
    }

    private static String mimePorDefecto(String tipo) {
        return switch (tipo) {
            case TIPO_IMAGEN -> "image/*";
            case TIPO_AUDIO -> "audio/*";
            case TIPO_VIDEO -> "video/*";
            default -> "application/octet-stream";
        };
    }

    // ------------------------------------------------------------------
    // ESCRIBIR: de objetos Java a texto JSON (lo que ENVÍA EL SERVIDOR)
    // ------------------------------------------------------------------

    /** Construye {"evento":"MENSAJE","mensaje":{...}} listo para enviar. */
    public static String mensajeJson(Mensaje mensaje) {
        JsonObject objeto = new JsonObject();
        objeto.addProperty("evento", MENSAJE);
        objeto.add("mensaje", mensajeAJson(mensaje));
        return GSON.toJson(objeto);
    }

    /** Convierte un Mensaje a JSON, incluyendo solo los campos que tiene valor. */
    private static JsonObject mensajeAJson(Mensaje mensaje) {
        JsonObject m = new JsonObject();
        m.addProperty("id", mensaje.id());
        m.addProperty("conversacionId", mensaje.conversacionId());
        m.addProperty("emisorId", mensaje.emisorId());
        m.addProperty("tipo", mensaje.tipo() == null ? TIPO_TEXTO : mensaje.tipo());
        m.addProperty("texto", mensaje.texto() == null ? "" : mensaje.texto());
        if (mensaje.contenido() != null) {
            m.addProperty("contenido", mensaje.contenido());
        }
        if (mensaje.nombreArchivo() != null) {
            m.addProperty("nombreArchivo", mensaje.nombreArchivo());
        }
        if (mensaje.mime() != null) {
            m.addProperty("mime", mensaje.mime());
        }
        m.addProperty("enviadoEn", mensaje.enviadoEn());
        return m;
    }

    /** Construye el evento HISTORIAL para una conversación. */
    public static String historialJson(String conversacionId, java.util.List<Mensaje> mensajes) {
        JsonObject objeto = new JsonObject();
        objeto.addProperty("evento", HISTORIAL);
        objeto.addProperty("conversacionId", conversacionId);
        // Construimos la lista a mano para controlar los campos (sin nulls innecesarios).
        com.google.gson.JsonArray array = new com.google.gson.JsonArray();
        for (Mensaje mensaje : mensajes) {
            array.add(mensajeAJson(mensaje));
        }
        objeto.add("mensajes", array);
        return GSON.toJson(objeto);
    }

    /** Construye {"evento":"ERROR","codigo":"...","mensaje":"..."} listo para enviar. */
    public static String errorJson(String codigo, String mensaje) {
        JsonObject objeto = new JsonObject();
        objeto.addProperty("evento", ERROR);
        objeto.addProperty("codigo", codigo);
        objeto.addProperty("mensaje", mensaje);
        return GSON.toJson(objeto);
    }

    /** Lista de usuarios conectados en una conversación (para presencia). */
    public static String usuariosJson(String conversacionId, java.util.List<String> usuarios) {
        JsonObject objeto = new JsonObject();
        objeto.addProperty("evento", USUARIOS);
        objeto.addProperty("conversacionId", conversacionId);
        objeto.add("usuarios", GSON.toJsonTree(usuarios));
        return GSON.toJson(objeto);
    }

    // ------------------------------------------------------------------
    // Métodos auxiliares (privados: solo los usa esta clase)
    // ------------------------------------------------------------------

    private static <T> T convertir(String json, Class<T> clase) throws ProtocoloException {
        try {
            T objeto = GSON.fromJson(json, clase);
            if (objeto == null) {
                throw new ProtocoloException(FORMATO_INVALIDO, "Mensaje vacío");
            }
            return objeto;
        } catch (JsonParseException e) {
            throw new ProtocoloException(FORMATO_INVALIDO, "JSON mal formado");
        }
    }

    private static boolean estaVacio(String texto) {
        return texto == null || texto.isBlank();
    }
}
