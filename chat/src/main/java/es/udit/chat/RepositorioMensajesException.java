package es.udit.chat;

/** Indica que no se pudo guardar o consultar un mensaje en el repositorio. */
public class RepositorioMensajesException extends RuntimeException {

    public RepositorioMensajesException(String mensaje, Throwable causa) {
        super(mensaje, causa);
    }
}
