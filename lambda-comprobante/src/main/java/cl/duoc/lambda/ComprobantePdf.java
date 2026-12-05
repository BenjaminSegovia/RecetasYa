package cl.duoc.lambda;

import com.lowagie.text.Document;
import com.lowagie.text.Element;
import com.lowagie.text.Font;
import com.lowagie.text.PageSize;
import com.lowagie.text.Paragraph;
import com.lowagie.text.Phrase;
import com.lowagie.text.pdf.PdfPCell;
import com.lowagie.text.pdf.PdfPTable;
import com.lowagie.text.pdf.PdfWriter;

import java.awt.Color;
import java.io.ByteArrayOutputStream;
import java.time.format.DateTimeFormatter;
import java.util.List;

/**
 * Genera el PDF del comprobante. Se separa del handler para poder probarlo
 * sin AWS: el test solo verifica que el documento se construya.
 */
public final class ComprobantePdf {

    private static final DateTimeFormatter FECHA =
            DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private static final Color VERDE = new Color(0, 102, 102);

    private ComprobantePdf() {
    }

    public static byte[] generar(DispensacionMensaje datos) {
        ByteArrayOutputStream salida = new ByteArrayOutputStream();

        Document documento = new Document(PageSize.A4, 48, 48, 48, 48);
        PdfWriter.getInstance(documento, salida);
        documento.open();

        Font titulo = new Font(Font.HELVETICA, 20, Font.BOLD, VERDE);
        Font subtitulo = new Font(Font.HELVETICA, 10, Font.NORMAL, Color.GRAY);
        Font etiqueta = new Font(Font.HELVETICA, 9, Font.BOLD, Color.DARK_GRAY);
        Font valor = new Font(Font.HELVETICA, 10, Font.NORMAL, Color.BLACK);

        Paragraph marca = new Paragraph("RecetaYA", titulo);
        marca.setAlignment(Element.ALIGN_CENTER);
        documento.add(marca);

        Paragraph encabezado = new Paragraph(
                "Comprobante de dispensación de medicamentos", subtitulo);
        encabezado.setAlignment(Element.ALIGN_CENTER);
        encabezado.setSpacingAfter(18);
        documento.add(encabezado);

        PdfPTable folio = new PdfPTable(2);
        folio.setWidthPercentage(100);
        folio.setWidths(new float[]{1, 2});
        agregarFila(folio, "Folio dispensación", String.valueOf(datos.dispensacionId), etiqueta, valor);
        agregarFila(folio, "Receta N°", String.valueOf(datos.recetaId), etiqueta, valor);
        agregarFila(folio, "Fecha de dispensación",
                datos.fechaDispensacion == null ? "—" : datos.fechaDispensacion.format(FECHA),
                etiqueta, valor);
        agregarFila(folio, "Sucursal", texto(datos.sucursal), etiqueta, valor);
        documento.add(folio);

        documento.add(new Paragraph(" "));

        PdfPTable personas = new PdfPTable(2);
        personas.setWidthPercentage(100);
        personas.setWidths(new float[]{1, 2});
        agregarFila(personas, "Paciente", texto(datos.pacienteNombre), etiqueta, valor);
        agregarFila(personas, "Médico prescriptor", texto(datos.medicoUsername), etiqueta, valor);
        agregarFila(personas, "Farmacéutico", texto(datos.farmaceuticoUsername), etiqueta, valor);
        documento.add(personas);

        documento.add(new Paragraph(" "));
        Paragraph tituloMedicamentos = new Paragraph("Medicamentos dispensados", etiqueta);
        tituloMedicamentos.setSpacingBefore(8);
        tituloMedicamentos.setSpacingAfter(6);
        documento.add(tituloMedicamentos);

        PdfPTable tabla = new PdfPTable(3);
        tabla.setWidthPercentage(100);
        tabla.setWidths(new float[]{3, 1, 1});
        agregarCabecera(tabla, "Medicamento");
        agregarCabecera(tabla, "Cantidad");
        agregarCabecera(tabla, "Estado");

        List<DispensacionMensaje.Medicamento> medicamentos = datos.medicamentos;
        if (medicamentos == null || medicamentos.isEmpty()) {
            PdfPCell vacio = new PdfPCell(new Phrase("Sin detalle de medicamentos", valor));
            vacio.setColspan(3);
            vacio.setPadding(6);
            tabla.addCell(vacio);
        } else {
            for (DispensacionMensaje.Medicamento medicamento : medicamentos) {
                tabla.addCell(new Phrase(texto(medicamento.nombreMedicamento), valor));
                tabla.addCell(new Phrase(String.valueOf(medicamento.cantidad), valor));
                tabla.addCell(new Phrase("Dispensado", valor));
            }
        }
        documento.add(tabla);

        Paragraph pie = new Paragraph(
                "\nDocumento generado automáticamente por RecetaYA. "
                        + "Conserve este comprobante.",
                subtitulo);
        pie.setAlignment(Element.ALIGN_CENTER);
        pie.setSpacingBefore(24);
        documento.add(pie);

        documento.close();
        return salida.toByteArray();
    }

    private static void agregarFila(PdfPTable tabla, String nombre, String dato,
                                    Font etiqueta, Font valor) {
        PdfPCell celdaEtiqueta = new PdfPCell(new Phrase(nombre, etiqueta));
        celdaEtiqueta.setBorder(0);
        celdaEtiqueta.setPadding(4);
        PdfPCell celdaValor = new PdfPCell(new Phrase(dato, valor));
        celdaValor.setBorder(0);
        celdaValor.setPadding(4);
        tabla.addCell(celdaEtiqueta);
        tabla.addCell(celdaValor);
    }

    private static void agregarCabecera(PdfPTable tabla, String texto) {
        PdfPCell celda = new PdfPCell(new Phrase(texto,
                new Font(Font.HELVETICA, 9, Font.BOLD, Color.WHITE)));
        celda.setBackgroundColor(VERDE);
        celda.setPadding(6);
        tabla.addCell(celda);
    }

    private static String texto(String valor) {
        return valor == null || valor.isBlank() ? "—" : valor;
    }
}
