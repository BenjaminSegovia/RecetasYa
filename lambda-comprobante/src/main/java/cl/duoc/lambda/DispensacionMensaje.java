package cl.duoc.lambda;

import java.time.LocalDateTime;
import java.util.List;

/**
 * Copia del evento que publica dispensing-service. Se mantiene como clase
 * plana (campos públicos) para que Jackson la deserialice sin depender de
 * Lombok ni de anotaciones extra.
 */
public class DispensacionMensaje {

    public Long dispensacionId;
    public Long recetaId;
    public String farmaceuticoUsername;
    public String medicoUsername;
    public String pacienteNombre;
    public String sucursal;
    public LocalDateTime fechaDispensacion;
    public List<Medicamento> medicamentos;

    public static class Medicamento {
        public String nombreMedicamento;
        public int cantidad;
    }
}
