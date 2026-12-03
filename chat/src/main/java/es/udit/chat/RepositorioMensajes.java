package es.udit.chat;

import java.util.List;

/** Define dónde se guardan y cómo se consulta el historial de mensajes. */
public interface RepositorioMensajes {

    void guardar(Mensaje mensaje);

    List<Mensaje> ultimos(String conversacionId, int limite);
}
