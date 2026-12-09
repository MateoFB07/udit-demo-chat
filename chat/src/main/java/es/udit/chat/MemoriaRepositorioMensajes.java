package es.udit.chat;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentMap;

/** Repositorio sencillo para las pruebas y para el servidor TCP local. */
public class MemoriaRepositorioMensajes implements RepositorioMensajes {

    private final ConcurrentMap<String, List<Mensaje>> mensajesPorConversacion =
            new ConcurrentHashMap<>();

    @Override
    public void guardar(Mensaje mensaje) {
        List<Mensaje> mensajes = mensajesPorConversacion.computeIfAbsent(
                mensaje.conversacionId(), id -> new ArrayList<>());
        synchronized (mensajes) {
            mensajes.add(mensaje);
        }
    }

    @Override
    public List<Mensaje> ultimos(String conversacionId, int limite) {
        if (limite < 0) {
            throw new IllegalArgumentException("El límite no puede ser negativo");
        }
        List<Mensaje> mensajes = mensajesPorConversacion.get(conversacionId);
        if (mensajes == null || limite == 0) {
            return List.of();
        }

        synchronized (mensajes) {
            int inicio = Math.max(0, mensajes.size() - limite);
            return List.copyOf(mensajes.subList(inicio, mensajes.size()));
        }
    }
}
