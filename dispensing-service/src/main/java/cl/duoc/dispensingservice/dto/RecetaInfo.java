package cl.duoc.dispensingservice.dto;

import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.List;

/**
 * Datos de la receta que dispensing-service necesita para validar y para
 * construir el comprobante de dispensación.
 */
@Data
@NoArgsConstructor
public class RecetaInfo {

    private Long id;
    private String medicoUsername;
    private String pacienteNombre;
    private String sucursal;
    private List<DetalleMedicamentoInfo> medicamentos;
    private String estado;
    private LocalDateTime fechaCreacion;

}
