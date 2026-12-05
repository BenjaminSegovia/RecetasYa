package cl.duoc.dispensingservice.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * Medicamento tal como lo devuelve receta-service. Se usa para armar el
 * comprobante PDF que genera la Lambda.
 */
@Data
@NoArgsConstructor
@AllArgsConstructor
public class DetalleMedicamentoInfo {

    private String nombreMedicamento;
    private int cantidad;
}
