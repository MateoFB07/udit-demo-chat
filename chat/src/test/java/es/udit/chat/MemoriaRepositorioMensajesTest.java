package es.udit.chat;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.util.List;
import org.junit.jupiter.api.Test;

class MemoriaRepositorioMensajesTest {

    @Test
    void devuelveSoloLosUltimosDeLaConversacionEnOrdenDeEnvio() {
        MemoriaRepositorioMensajes repositorio = new MemoriaRepositorioMensajes();
        Mensaje primero = mensaje("1", "con-general");
        Mensaje segundo = mensaje("2", "con-general");
        Mensaje tercero = mensaje("3", "con-general");
        repositorio.guardar(primero);
        repositorio.guardar(segundo);
        repositorio.guardar(tercero);
        repositorio.guardar(mensaje("otro", "con-privada"));

        List<Mensaje> historial = repositorio.ultimos("con-general", 2);

        assertEquals(List.of(segundo, tercero), historial);
    }

    private Mensaje mensaje(String id, String conversacionId) {
        return Mensaje.deTexto(id, conversacionId, "ana", "Hola", "2026-12-03T19:00:00Z");
    }
}
