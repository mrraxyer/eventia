using System;
using System.Data;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Sección Inventario: Artículos y Paquetes. Ventas solo consulta (CLAUDE.md › tabla de secciones);
    /// Almacén, Gerente y Administrador editan. Ajustar precio: solo Gerente y Administrador.
    /// </summary>
    public class UcInventario : UcPestanas
    {
        public UcInventario() : base("Inventario")
        {
            bool soloConsulta = !(Sesion.TieneRol("Almacén") || Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador"));
            AgregarPestana("Artículos", () => new UcArticulos { SoloLectura = soloConsulta });
            AgregarPestana("Paquetes", () => new UcPaquetes { SoloLectura = soloConsulta });
        }
    }

    /// <summary>Artículos con su disponibilidad en el rango de fechas elegido (fn_DisponibleArticulo).</summary>
    public class UcArticulos : UcCatalogo
    {
        /// <summary>Se resalta un artículo cuando le queda esta fracción o menos de sus piezas operativas.</summary>
        private const decimal UmbralPocaDisponibilidad = 0.20m;

        private readonly DateTimePicker dtpDesde = new DateTimePicker();
        private readonly DateTimePicker dtpHasta = new DateTimePicker();

        public UcArticulos() : base("", "el artículo")
        {
            foreach (var dtp in new[] { dtpDesde, dtpHasta })
            {
                dtp.Format = DateTimePickerFormat.Custom;
                dtp.CustomFormat = "dd/MM/yyyy";
                dtp.Width = 120;
                dtp.Margin = new Padding(0, 4, 8, 0);
                dtp.ValueChanged += async (_, _) => await CambioDeFechasAsync();
            }
            // Por omisión, la próxima semana: lo que Almacén necesita para preparar entregas.
            dtpDesde.Value = DateTime.Today;
            dtpHasta.Value = DateTime.Today.AddDays(7);
            dtpDesde.AccessibleName = "Disponibilidad desde";
            dtpHasta.AccessibleName = "Disponibilidad hasta";

            var rango = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Height = 32 };
            rango.Controls.Add(new Label { Text = "Disponibles del", AutoSize = true, Margin = new Padding(0, 8, 6, 0) });
            rango.Controls.Add(dtpDesde);
            rango.Controls.Add(new Label { Text = "al", AutoSize = true, Margin = new Padding(0, 8, 6, 0) });
            rango.Controls.Add(dtpHasta);
            rango.Controls.Add(new Label { Text = "En rojo: 20 % o menos disponible", AutoSize = true, ForeColor = Tema.Error, Font = Tema.Pequeno, Margin = new Padding(8, 9, 0, 0) });
            AgregarFiltro(rango);

            if (Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador"))
                AgregarBoton("Ajustar precio", AjustarPrecioAsync);
        }

        protected override string ColumnaId => "id_articulo";
        protected override string ColumnaNombre => "nombre";

        // El rango incluye el día final completo: del 20 al 21 = desde el 20 a las 0:00 hasta el 22 a las 0:00.
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) =>
            ArticuloRepositorio.ListarAsync(filtro, soloActivos, dtpDesde.Value.Date, dtpHasta.Value.Date.AddDays(1));

        protected override FrmEditarBase CrearEditor(int? id) => new FrmArticuloEditar(id);

        protected override Task CambiarActivoAsync(int id, bool activo) => ArticuloRepositorio.CambiarActivoAsync(id, activo);

        private async Task CambioDeFechasAsync()
        {
            if (dtpHasta.Value.Date < dtpDesde.Value.Date)
            {
                dtpHasta.Value = dtpDesde.Value.Date; // vuelve a disparar ValueChanged con un rango válido
                return;
            }
            if (IsHandleCreated) await RecargarAsync();
        }

        private Task AjustarPrecioAsync(DataRowView fila)
        {
            using (var frm = new FrmAjustarPrecio((int)fila["id_articulo"], (string)fila["nombre"], (decimal)fila["precio_renta"]))
                frm.ShowDialog(FindForm());
            return Task.CompletedTask;
        }

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["sku"].HeaderText = "SKU";
            Grid.Columns["sku"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
            Grid.Columns["nombre"].HeaderText = "Artículo";
            Grid.Columns["nombre"].FillWeight = 180;
            Grid.Columns["categoria"].HeaderText = "Categoría";
            EstiloGrid.Dinero(Grid.Columns["precio_renta"], "Renta");
            Grid.Columns["costo_reposicion"].Visible = false;
            EstiloGrid.Cantidad(Grid.Columns["existencia_total"], "Exist.");
            Grid.Columns["existencia_total"].ToolTipText = "Existencia total";
            EstiloGrid.Cantidad(Grid.Columns["existencia_mantenimiento"], "Mant.");
            Grid.Columns["existencia_mantenimiento"].ToolTipText = "Piezas en mantenimiento";
            EstiloGrid.Cantidad(Grid.Columns["disponibles"], "Disponibles");
        }

        protected override void FormatearCelda(DataRowView fila, DataGridViewCellFormattingEventArgs e)
        {
            if (Grid.Columns[e.ColumnIndex].Name != "disponibles" || fila["disponibles"] is DBNull) return;
            int operativas = (int)fila["existencia_total"] - (int)fila["existencia_mantenimiento"];
            int disponibles = (int)fila["disponibles"];
            if (disponibles <= operativas * UmbralPocaDisponibilidad)
            {
                e.CellStyle.ForeColor = e.CellStyle.SelectionForeColor = Tema.Error;
                e.CellStyle.Font = Tema.TextoMedio;
            }
        }
    }

    /// <summary>Paquetes: compara su precio contra la suma de sus artículos rentados por separado.</summary>
    public class UcPaquetes : UcCatalogo
    {
        public UcPaquetes() : base("", "el paquete") { }

        protected override string ColumnaId => "id_paquete";
        protected override string ColumnaNombre => "nombre";
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => PaqueteRepositorio.ListarAsync(filtro, soloActivos);
        protected override FrmEditarBase CrearEditor(int? id) => new FrmPaqueteEditar(id);
        protected override Task CambiarActivoAsync(int id, bool activo) => PaqueteRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["nombre"].HeaderText = "Paquete";
            Grid.Columns["nombre"].FillWeight = 160;
            Grid.Columns["tipo_evento"].HeaderText = "Tipo de evento";
            EstiloGrid.Dinero(Grid.Columns["suma_sueltos"], "Por separado");
            EstiloGrid.Dinero(Grid.Columns["precio"], "Precio paquete");
            EstiloGrid.Dinero(Grid.Columns["ahorro"], "Ahorro");
        }

        // Un paquete que no sale más barato que sus artículos sueltos se marca en rojo.
        protected override void FormatearCelda(DataRowView fila, DataGridViewCellFormattingEventArgs e)
        {
            string col = Grid.Columns[e.ColumnIndex].Name;
            if ((col == "ahorro" || col == "precio") && (decimal)fila["ahorro"] <= 0)
            {
                e.CellStyle.ForeColor = e.CellStyle.SelectionForeColor = Tema.Error;
                e.CellStyle.Font = Tema.TextoMedio;
            }
        }
    }
}
