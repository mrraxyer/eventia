using System;
using System.Windows.Forms;

namespace Eventia.Utils
{
    /// <summary>Estilo único para todas las tablas. Llamar antes de asignar DataSource (RowTemplate solo afecta filas nuevas).</summary>
    public static class EstiloGrid
    {
        public static void Aplicar(DataGridView grid)
        {
            grid.BackgroundColor = Tema.Blanco;
            grid.BorderStyle = BorderStyle.None;
            grid.CellBorderStyle = DataGridViewCellBorderStyle.SingleHorizontal;
            grid.GridColor = Tema.Borde;
            grid.RowHeadersVisible = false;
            grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
            grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
            grid.AllowUserToResizeRows = false;

            grid.EnableHeadersVisualStyles = false;
            grid.ColumnHeadersBorderStyle = DataGridViewHeaderBorderStyle.None;
            grid.ColumnHeadersHeightSizeMode = DataGridViewColumnHeadersHeightSizeMode.DisableResizing;
            grid.ColumnHeadersHeight = 40;
            var encabezado = grid.ColumnHeadersDefaultCellStyle;
            encabezado.BackColor = Tema.Blanco;
            encabezado.ForeColor = Tema.Gris;
            encabezado.SelectionBackColor = Tema.Blanco; // sin resaltado al seleccionar la columna
            encabezado.SelectionForeColor = Tema.Gris;
            encabezado.Font = Tema.TextoMedio;
            encabezado.Padding = new Padding(12, 0, 12, 0);
            encabezado.WrapMode = DataGridViewTriState.False;

            grid.RowTemplate.Height = 40;
            var celda = grid.DefaultCellStyle;
            celda.BackColor = Tema.Blanco;
            celda.ForeColor = Tema.Tinta;
            celda.SelectionBackColor = Tema.Lima;
            celda.SelectionForeColor = Tema.Tinta;
            celda.Font = Tema.Texto;
            celda.Padding = new Padding(12, 0, 12, 0);
            grid.AlternatingRowsDefaultCellStyle.BackColor = Tema.Blanco;
        }

        /// <summary>Columna de importe: $1,234.50 alineado a la derecha.</summary>
        public static void Dinero(DataGridViewColumn columna, string encabezado) => Derecha(columna, encabezado, "C");

        /// <summary>Columna de cantidad entera: 1,234 alineado a la derecha.</summary>
        /// <summary>
        /// Ejecuta <paramref name="accion"/> cuando cambia la fila actual o se vuelven a enlazar los datos, pero después
        /// de que el grid termina. Si la acción desactiva u oculta el control que tiene el foco, Windows pasa el foco al
        /// grid a medio cambio y eso lanza "llamada reentrante a SetCurrentCellAddressCore".
        /// </summary>
        public static void AlCambiarFila(DataGridView grid, Action accion)
        {
            void Diferir(object? _, EventArgs __)
            {
                if (grid.IsHandleCreated) grid.BeginInvoke(accion);
                else accion();
            }
            grid.CurrentCellChanged += Diferir;
            grid.DataBindingComplete += Diferir;
        }

        public static void Cantidad(DataGridViewColumn columna, string encabezado) => Derecha(columna, encabezado, "N0");

        private static void Derecha(DataGridViewColumn columna, string encabezado, string formato)
        {
            columna.HeaderText = encabezado;
            columna.DefaultCellStyle.Format = formato;
            columna.DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleRight;
            columna.HeaderCell.Style.Alignment = DataGridViewContentAlignment.MiddleRight;
            columna.AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells; // a la medida; el texto toma el resto
        }
    }
}
