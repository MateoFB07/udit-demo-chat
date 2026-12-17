package es.udit.chat;

/**
 * Un mensaje del chat. Es un record: solo guarda datos y no se modifica.
 * El servidor asigna id y enviadoEn (no el cliente), como dice el diseño.
 * En la demo no hay login: emisorId es el nombre con el que se unió el usuario.
 *
 * tipo: TEXTO, IMAGEN, VIDEO o AUDIO.
 * - TEXTO: usa "texto"; el resto de campos de media van a null.
 * - IMAGEN/VIDEO/AUDIO: "contenido" lleva el archivo en base64, con su nombre y mime.
 *   "texto" puede llevar un pie opcional.
 */
public record Mensaje(
        String id,
        String conversacionId,
        String emisorId,
        String tipo,
        String texto,
        String contenido,
        String nombreArchivo,
        String mime,
        String enviadoEn) {

    /** Atajo para crear un mensaje de solo texto (el más común). */
    public static Mensaje deTexto(String id, String conversacionId, String emisorId,
                                  String texto, String enviadoEn) {
        return new Mensaje(id, conversacionId, emisorId, "TEXTO", texto, null, null, null, enviadoEn);
    }
}
