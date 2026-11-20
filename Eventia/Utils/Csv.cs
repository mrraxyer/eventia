using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Windows.Forms;

namespace Eventia.Utils
{
    /// <summary>Exporta lo que muestra una tabla a CSV (UTF-8 con BOM para que Excel respete los acentos).</summary>
    public static class Csv
    {
        /// <summary>Columnas visibles en su orden, con su encabezado. Números y fechas sin formato de moneda para que Excel los sume.</summary>
        public static void Escribir(DataGridView grid, string ruta)
        {
            var columnas = grid.Columns.Cast<DataGridViewColumn>().Where(c => c.Visible).OrderBy(c => c.DisplayIndex).ToList();
            var sb = new StringBuilder();
            sb.AppendLine(string.Join(",", columnas.Select(c => Campo(c.HeaderText))));
            foreach (DataGridViewRow fila in grid.Rows)
                sb.AppendLine(string.Join(",", columnas.Select(c => Campo(Texto(fila.Cells[c.Index].Value)))));
            File.WriteAllText(ruta, sb.ToString(), new UTF8Encoding(encoderShouldEmitUTF8Identifier: true));
        }

        private static string Texto(object? valor) => valor switch
        {
            null => "",
            DBNull _ => "",
            DateTime d => d.TimeOfDay == TimeSpan.Zero ? d.ToString("yyyy-MM-dd") : d.ToString("yyyy-MM-dd HH:mm"),
            IFormattable n => n.ToString(null, CultureInfo.InvariantCulture),
            _ => valor.ToString() ?? "",
        };

        // Entre comillas si trae coma, comillas o salto de línea (RFC 4180).
        private static string Campo(string texto) =>
            texto.IndexOfAny(new[] { ',', '"', '\n', '\r' }) >= 0 ? "\"" + texto.Replace("\"", "\"\"") + "\"" : texto;
    }
}
