package es.udit.chat;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.google.gson.Gson;
import org.junit.jupiter.api.Test;

class MensajeTest {

    @Test
    void seConvierteAJsonYVuelveIgual() {
        Gson gson = new Gson();
        Mensaje original = Mensaje.deTexto(
                "msg-000001",
                "con-general",
                "ana",
                "Hola",
                "2026-11-30T10:00:00Z");
        String json = gson.toJson(original);
        Mensaje copia = gson.fromJson(json, Mensaje.class);
        assertEquals(original, copia);
    }
}
