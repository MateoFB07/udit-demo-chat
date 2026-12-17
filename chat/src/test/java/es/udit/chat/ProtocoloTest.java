package es.udit.chat;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

/**
 * Cada prueba comprueba UNA regla del protocolo.
 */
class ProtocoloTest {

    @Test
    void detectaElEventoDeUnMensajeCorrecto() throws Exception {
        String json = "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"ana\"}";
        assertEquals("UNIRSE", Protocolo.leerEvento(json));
    }

    @Test
    void unJsonMalFormadoDaFormatoInvalido() {
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEvento("esto no es json {"));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }

    @Test
    void siFaltaElCampoEventoDaFormatoInvalido() {
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEvento("{\"texto\":\"hola\"}"));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }

    @Test
    void leeUnUnirseCorrecto() throws Exception {
        String json = "{\"evento\":\"UNIRSE\",\"conversacionId\":\"con-general\",\"usuarioId\":\"ana\"}";
        Protocolo.Unirse unirse = Protocolo.leerUnirse(json);
        assertEquals("con-general", unirse.conversacionId());
        assertEquals("ana", unirse.usuarioId());
    }

    @Test
    void unEnviarConTextoVacioDaMensajeInvalido() {
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"texto\":\"   \"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.MENSAJE_INVALIDO, e.getCodigo());
    }

    @Test
    void unEnviarConTextoDemasiadoLargoDaMensajeInvalido() {
        String textoLargo = "a".repeat(Protocolo.MAX_TEXTO + 1); // 1001 caracteres
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"texto\":\"" + textoLargo + "\"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.MENSAJE_INVALIDO, e.getCodigo());
    }

    @Test
    void elMensajeDelServidorLlevaSuEventoYVaEnUnaSolaLinea() throws Exception {
        Mensaje mensaje = Mensaje.deTexto(
                "msg-000001", "con-general", "ana", "Hola", "2026-11-30T10:00:00Z");

        String json = Protocolo.mensajeJson(mensaje);

        assertEquals("MENSAJE", Protocolo.leerEvento(json));
        assertFalse(json.contains("\n"), "El JSON debe ir en una sola línea");
    }

    @Test
    void elErrorDelServidorLlevaSuEventoYSuCodigo() throws Exception {
        String json = Protocolo.errorJson("NO_PARTICIPANTE", "No perteneces a la conversación");

        assertEquals("ERROR", Protocolo.leerEvento(json));
        assertTrue(json.contains("NO_PARTICIPANTE"));
    }

    @Test
    void leeUnEnviarDeImagenConContenido() throws Exception {
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\","
                + "\"tipo\":\"IMAGEN\",\"contenido\":\"AAAABBBB\",\"nombreArchivo\":\"foto.png\",\"mime\":\"image/png\"}";
        Protocolo.Enviar enviar = Protocolo.leerEnviar(json);
        assertEquals("IMAGEN", enviar.tipo());
        assertEquals("AAAABBBB", enviar.contenido());
        assertEquals("foto.png", enviar.nombreArchivo());
    }

    @Test
    void unaImagenSinContenidoDaMensajeInvalido() {
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"tipo\":\"IMAGEN\"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.MENSAJE_INVALIDO, e.getCodigo());
    }

    @Test
    void unTipoDesconocidoDaFormatoInvalido() {
        String json = "{\"evento\":\"ENVIAR\",\"conversacionId\":\"con-general\",\"tipo\":\"EXEC\"}";
        ProtocoloException e = assertThrows(ProtocoloException.class,
                () -> Protocolo.leerEnviar(json));
        assertEquals(Protocolo.FORMATO_INVALIDO, e.getCodigo());
    }
}
