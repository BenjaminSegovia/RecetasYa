package cl.duoc.dispensingservice.dto;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.List;

/**
 * Evento que dispensing-service publica en "dispensacion-queue".
 *
 * <p>La función Lambda {@code comprobante} lo consume, genera un PDF con
 * estos datos y lo guarda en S3. El mensaje es autocontenido a propósito:
 * la Lambda no necesita consultar las bases de datos ni otros servicios.</p>
 */
@Data
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class DispensacionMensaje {

    private Long dispensacionId;
    private Long recetaId;
    private String farmaceuticoUsername;
    private String medicoUsername;
    private String pacienteNombre;
    private String sucursal;
    private LocalDateTime fechaDispensacion;
    private List<DetalleMedicamentoInfo> medicamentos;
}
