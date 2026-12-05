package cl.duoc.lambda;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.amazonaws.services.lambda.runtime.events.SQSEvent;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;

/**
 * Función Lambda disparada por "dispensacion-queue".
 *
 * <p>Por cada mensaje: deserializa el evento, genera un PDF y lo guarda en
 * {@code s3://$COMPROBANTES_BUCKET/comprobantes/<receta>-<dispensacion>.pdf}.
 * Los logs quedan en CloudWatch automáticamente.</p>
 *
 * <p>No usa variables de entorno para credenciales: en AWS toma el rol IAM
 * de ejecución de Lambda (LabRole en AWS Academy).</p>
 */
public class ComprobanteHandler implements RequestHandler<SQSEvent, String> {

    private final S3Client s3;
    private final ObjectMapper mapper;
    private final String bucket;

    /** Constructor que usa Lambda en tiempo de ejecución. */
    public ComprobanteHandler() {
        this(S3Client.builder()
                        .region(Region.of(System.getenv().getOrDefault("AWS_REGION", "us-east-1")))
                        .build(),
                new ObjectMapper().registerModule(new JavaTimeModule()),
                System.getenv("COMPROBANTES_BUCKET"));
    }

    /** Constructor para pruebas o para reutilizar el cliente. */
    public ComprobanteHandler(S3Client s3, ObjectMapper mapper, String bucket) {
        this.s3 = s3;
        this.mapper = mapper;
        this.bucket = bucket;
    }

    @Override
    public String handleRequest(SQSEvent event, Context context) {
        if (bucket == null || bucket.isBlank()) {
            throw new IllegalStateException("Falta la variable COMPROBANTES_BUCKET");
        }
        if (event == null || event.getRecords() == null || event.getRecords().isEmpty()) {
            log(context, "Evento SQS vacío; no hay comprobantes que generar");
            return "SIN_MENSAJES";
        }

        for (SQSEvent.SQSMessage mensaje : event.getRecords()) {
            try {
                DispensacionMensaje datos = mapper.readValue(
                        mensaje.getBody(), DispensacionMensaje.class);

                byte[] pdf = ComprobantePdf.generar(datos);
                String key = "comprobantes/" + datos.recetaId + "-"
                        + datos.dispensacionId + ".pdf";

                s3.putObject(PutObjectRequest.builder()
                                .bucket(bucket)
                                .key(key)
                                .contentType("application/pdf")
                                .build(),
                        RequestBody.fromBytes(pdf));

                log(context, "Comprobante generado: s3://" + bucket + "/" + key
                        + " (" + pdf.length + " bytes)");
            } catch (Exception e) {
                // Si falla un mensaje, se relanza para que SQS lo reintente
                // y, tras maxReceiveCount, lo derive a la DLQ.
                log(context, "Error generando comprobante: " + e.getMessage());
                throw new RuntimeException("No se pudo procesar el mensaje SQS", e);
            }
        }

        return "OK";
    }

    private void log(Context context, String mensaje) {
        if (context != null && context.getLogger() != null) {
            context.getLogger().log(mensaje);
        } else {
            System.out.println(mensaje);
        }
    }
}
