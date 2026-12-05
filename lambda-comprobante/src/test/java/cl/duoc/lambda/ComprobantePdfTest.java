package cl.duoc.lambda;

import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ComprobantePdfTest {

    @Test
    void generaUnPdfValidoConLosDatosDeLaDispensacion() {
        DispensacionMensaje datos = new DispensacionMensaje();
        datos.dispensacionId = 10L;
        datos.recetaId = 1L;
        datos.farmaceuticoUsername = "farma1";
        datos.medicoUsername = "medico1";
        datos.pacienteNombre = "Paciente de Prueba";
        datos.sucursal = "Santiago Centro";
        datos.fechaDispensacion = LocalDateTime.of(2026, 12, 5, 12, 30);

        DispensacionMensaje.Medicamento medicamento = new DispensacionMensaje.Medicamento();
        medicamento.nombreMedicamento = "Ibuprofeno 400mg";
        medicamento.cantidad = 2;
        datos.medicamentos = List.of(medicamento);

        byte[] pdf = ComprobantePdf.generar(datos);

        assertTrue(pdf.length > 1_000, "El PDF debería tener contenido");
        assertEquals("%PDF", new String(pdf, 0, 4));
    }
}
