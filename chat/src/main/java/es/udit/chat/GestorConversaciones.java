package es.udit.chat;

import java.time.Instant;
import java.util.Map;
import java.util.Set;
import java.util.List;
import java.util.Objects;
import java.util.concurrent.ConcurrentHashMap;
import java.util.UUID;
import java.util.stream.Collectors;

/**
 * Guarda quién está en cada conversación y reparte los mensajes.
 *
 * ES UN OBJETO COMPARTIDO: lo usan a la vez todos los hilos del servidor
 * (uno por cliente). Por eso usa estructuras seguras para varios hilos.
 */
public class GestorConversaciones {

    private static final int HISTORIAL_MAXIMO = 50;

    // conversacionId -> conjunto de clientes unidos a ella.
    private final Map<String, Set<CanalCliente>> conversaciones = new ConcurrentHashMap<>();

    // Quién está conectado: canal -> nombre de usuario. Sirve para la lista USUARIOS.
    private final Map<CanalCliente, String> nombres = new ConcurrentHashMap<>();

    private final RepositorioMensajes repositorio;

    public GestorConversaciones() {
        this(new MemoriaRepositorioMensajes());
    }

    public GestorConversaciones(RepositorioMensajes repositorio) {
        this.repositorio = Objects.requireNonNull(repositorio);
    }

    /** Añade un cliente a una conversación (la crea si no existía). */
    public void unir(String conversacionId, CanalCliente canal) {
        unir(conversacionId, canal, "anonimo");
    }

    /** Añade un cliente a una conversación y registra su nombre para presencia. */
    public void unir(String conversacionId, CanalCliente canal, String usuarioId) {
        nombres.put(canal, usuarioId);
        conversaciones
                .computeIfAbsent(conversacionId, id -> ConcurrentHashMap.newKeySet())
                .add(canal);
        avisarUsuarios(conversacionId);
    }

    /** Saca a un cliente de una conversación. */
    public void salir(String conversacionId, CanalCliente canal) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos != null) {
            unidos.remove(canal);
            avisarUsuarios(conversacionId);
        }
    }

    /** Saca a un cliente de TODAS las conversaciones (cuando se desconecta). */
    public void salirDeTodas(CanalCliente canal) {
        for (Map.Entry<String, Set<CanalCliente>> entrada : conversaciones.entrySet()) {
            boolean estaba = entrada.getValue().remove(canal);
            if (estaba) {
                avisarUsuarios(entrada.getKey());
            }
        }
        nombres.remove(canal);
    }

    /** ¿Está este cliente en la conversación? Sirve para el error NO_PARTICIPANTE. */
    public boolean estaUnido(String conversacionId, CanalCliente canal) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        return unidos != null && unidos.contains(canal);
    }

    /** Devuelve los últimos mensajes de una conversación en orden cronológico. */
    public List<Mensaje> ultimos(String conversacionId) {
        return repositorio.ultimos(conversacionId, HISTORIAL_MAXIMO);
    }

    /** Lista de nombres conectados en una conversación (sin repetir, ordenada). */
    public List<String> usuariosEn(String conversacionId) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos == null) {
            return List.of();
        }
        return unidos.stream()
                .map(canal -> nombres.getOrDefault(canal, "anonimo"))
                .distinct()
                .sorted()
                .collect(Collectors.toList());
    }

    /** Avisa a los unidos a una conversación de quiénes están conectados. */
    public void avisarUsuarios(String conversacionId) {
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos == null) {
            return;
        }
        String json = Protocolo.usuariosJson(conversacionId, usuariosEn(conversacionId));
        for (CanalCliente canal : unidos) {
            try {
                canal.enviar(json);
            } catch (RuntimeException e) {
                System.err.println("No se pudo enviar la lista de usuarios: " + e.getMessage());
            }
        }
    }

    /** Comprueba si un usuario forma parte de un id de conversación privada. */
    private boolean esParticipantePrivado(String conversacionId, String usuarioId) {
        // Formato: priv::<usuarioA>::<usuarioB> (orden alfabético)
        String prefijo = "priv::";
        if (!conversacionId.startsWith(prefijo)) {
            return false;
        }
        String resto = conversacionId.substring(prefijo.length());
        String[] partes = resto.split("::", -1);
        if (partes.length != 2) {
            return false;
        }
        return usuarioId.equals(partes[0]) || usuarioId.equals(partes[1]);
    }

    /**
     * Crea un mensaje de TEXTO y lo reparte. El SERVIDOR pone el id y la fecha.
     */
    public Mensaje publicar(String conversacionId, String emisorId, String texto) {
        return publicar(conversacionId, emisorId, Protocolo.TIPO_TEXTO, texto, null, null, null);
    }

    /**
     * Crea el mensaje (de cualquier tipo) y lo reparte a los destinatarios.
     * El SERVIDOR pone el id y la fecha, no el cliente.
     */
    public Mensaje publicar(String conversacionId, String emisorId, String tipo,
                            String texto, String contenido, String nombreArchivo, String mime) {
        Mensaje mensaje = new Mensaje(
                UUID.randomUUID().toString(),
                conversacionId,
                emisorId,
                tipo,
                texto,
                contenido,
                nombreArchivo,
                mime,
                Instant.now().toString());

        try {
            repositorio.guardar(mensaje);
        } catch (RepositorioMensajesException e) {
            System.err.println("No se pudo guardar el mensaje; el chat continúa en tiempo real.");
        }

        String json = Protocolo.mensajeJson(mensaje);

        // Destinatarios: los unidos a la conversación.
        Set<CanalCliente> destino = new java.util.HashSet<>();
        Set<CanalCliente> unidos = conversaciones.get(conversacionId);
        if (unidos != null) {
            destino.addAll(unidos);
        }
        // Si es un chat privado, también entregamos a los dos usuarios aunque no se
        // hayan unido aún, para que puedan recibirlo.
        if (conversacionId != null && conversacionId.startsWith("priv::")) {
            for (Map.Entry<CanalCliente, String> entrada : nombres.entrySet()) {
                String nombre = entrada.getValue();
                if (nombre != null && esParticipantePrivado(conversacionId, nombre)) {
                    destino.add(entrada.getKey());
                }
            }
        }

        for (CanalCliente canal : destino) {
            try {
                canal.enviar(json);
            } catch (RuntimeException e) {
                System.err.println("No se pudo enviar a un cliente: " + e.getMessage());
            }
        }
        return mensaje;
    }
}
