package cl.duoc.dispensingservice.messaging;

import cl.duoc.dispensingservice.dto.DispensacionMensaje;
import io.awspring.cloud.sqs.operations.SqsTemplate;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

/**
 * Publica cada dispensación en SQS. La cola es la fuente del evento que
 * dispara la Lambda encargada de generar el comprobante PDF en S3.
 *
 * <p>Un fallo de mensajería no debe tumbar la dispensación (el medicamento
 * ya se entregó y la receta ya quedó DISPENSADA): se registra el error y se
 * deja la traza en CloudWatch para reintentar o investigar.</p>
 */
@Service
@RequiredArgsConstructor
@Slf4j
public class DispensacionPublisher {

    private final SqsTemplate sqsTemplate;

    @Value("${aws.sqs.queue-name}")
    private String queueName;

    public void publicar(DispensacionMensaje mensaje) {
        try {
            sqsTemplate.send(to -> to.queue(queueName).payload(mensaje));
            log.info("Dispensacion {} publicada en {} (receta {})",
                    mensaje.getDispensacionId(), queueName, mensaje.getRecetaId());
        } catch (Exception e) {
            log.error("No se pudo publicar la dispensacion {} en {}",
                    mensaje.getDispensacionId(), queueName, e);
        }
    }
}
