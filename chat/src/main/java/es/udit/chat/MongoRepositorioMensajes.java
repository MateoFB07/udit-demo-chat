package es.udit.chat;

import com.mongodb.MongoException;
import com.mongodb.MongoClientSettings;
import com.mongodb.ConnectionString;
import com.mongodb.client.MongoClient;
import com.mongodb.client.MongoClients;
import com.mongodb.client.MongoCollection;
import com.mongodb.client.MongoDatabase;
import com.mongodb.client.model.Indexes;
import com.mongodb.client.model.Sorts;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.bson.Document;

/** Guarda los mensajes en la base udit_chat de MongoDB Atlas. */
public class MongoRepositorioMensajes implements RepositorioMensajes, AutoCloseable {

    private static final String BASE_DATOS = "udit_chat";
    private static final String COLECCION = "mensajes";
    private static final int TIMEOUT_SEGUNDOS = 30;

    private final MongoClient cliente;
    private final MongoCollection<Document> mensajes;

    public MongoRepositorioMensajes(String uri) {
        if (uri == null || uri.isBlank()) {
            throw new IllegalArgumentException("La URI de MongoDB no puede estar vacía");
        }

        MongoClientSettings ajustes = MongoClientSettings.builder()
                .applyConnectionString(new ConnectionString(uri))
                .applyToClusterSettings(configuracion ->
                        configuracion.serverSelectionTimeout(TIMEOUT_SEGUNDOS, TimeUnit.SECONDS))
                .applyToSocketSettings(configuracion -> configuracion
                        .connectTimeout(TIMEOUT_SEGUNDOS, TimeUnit.SECONDS)
                        .readTimeout(TIMEOUT_SEGUNDOS, TimeUnit.SECONDS))
                .build();

        cliente = MongoClients.create(ajustes);
        try {
            MongoDatabase baseDatos = cliente.getDatabase(BASE_DATOS);
            baseDatos.runCommand(new Document("ping", 1));
            mensajes = baseDatos.getCollection(COLECCION);
            mensajes.createIndex(Indexes.ascending("conversacionId", "enviadoEn"));
        } catch (MongoException e) {
            cliente.close();
            throw new IllegalStateException(
                    "No se pudo conectar con MongoDB ni preparar el índice de mensajes", e);
        }
        System.out.println("Conectado a MongoDB");
    }

    @Override
    public void guardar(Mensaje mensaje) {
        Document documento = new Document("id", mensaje.id())
                .append("conversacionId", mensaje.conversacionId())
                .append("emisorId", mensaje.emisorId())
                .append("tipo", mensaje.tipo() == null ? Protocolo.TIPO_TEXTO : mensaje.tipo())
                .append("texto", mensaje.texto())
                .append("enviadoEn", Date.from(Instant.parse(mensaje.enviadoEn())));
        // Campos de media: solo se guardan si existen (para no ensuciar mensajes de texto).
        if (mensaje.contenido() != null) {
            documento.append("contenido", mensaje.contenido());
        }
        if (mensaje.nombreArchivo() != null) {
            documento.append("nombreArchivo", mensaje.nombreArchivo());
        }
        if (mensaje.mime() != null) {
            documento.append("mime", mensaje.mime());
        }
        try {
            mensajes.insertOne(documento);
        } catch (MongoException e) {
            throw new RepositorioMensajesException("No se pudo guardar el mensaje", e);
        }
    }

    @Override
    public List<Mensaje> ultimos(String conversacionId, int limite) {
        if (limite < 0) {
            throw new IllegalArgumentException("El límite no puede ser negativo");
        }
        if (limite == 0) {
            return List.of();
        }

        try {
            List<Mensaje> resultado = new ArrayList<>();
            mensajes.find(new Document("conversacionId", conversacionId))
                    .sort(Sorts.descending("enviadoEn"))
                    .limit(limite)
                    .forEach(documento -> resultado.add(convertir(documento)));
            java.util.Collections.reverse(resultado);
            return resultado;
        } catch (MongoException e) {
            throw new RepositorioMensajesException("No se pudo consultar el historial", e);
        }
    }

    private Mensaje convertir(Document documento) {
        Date enviadoEn = documento.getDate("enviadoEn");
        if (enviadoEn == null) {
            throw new RepositorioMensajesException(
                    "Un mensaje guardado no contiene una fecha válida", null);
        }
        String tipo = documento.getString("tipo");
        if (tipo == null) {
            tipo = Protocolo.TIPO_TEXTO; // compatibilidad con mensajes antiguos
        }
        return new Mensaje(
                documento.getString("id"),
                documento.getString("conversacionId"),
                documento.getString("emisorId"),
                tipo,
                documento.getString("texto"),
                documento.getString("contenido"),
                documento.getString("nombreArchivo"),
                documento.getString("mime"),
                enviadoEn.toInstant().toString());
    }

    @Override
    public void close() {
        cliente.close();
    }
}
