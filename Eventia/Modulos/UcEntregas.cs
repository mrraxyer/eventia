using System;
using System.Data;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Entregas: "Por entregar" (Liquidadas: asignar camioneta y personal), "En evento" (Entregadas) y
    /// "Por recolectar" (Entregadas cuya recolección es hoy o ya pasó: captura del conteo).
    /// Ventas solo consulta (CLAUDE.md › tabla de secciones).
    /// </summary>
    public class UcEntregas : UcPestanas
    {
        public UcEntregas() : base("Entregas")
        {
            bool consulta = !(Sesion.TieneRol("Almacén") || Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador"));
            AgregarPestana("Por entregar", () => new UcListaEntregas(1, consulta ? null : "Entregar"));
            AgregarPestana("En evento", () => new UcListaEntregas(2, null));
            AgregarPestana("Por recolectar", () => new UcListaEntregas(3, consulta ? null : "Registrar recolección"));
        }
    }

    /// <summary>Lista de una pestaña de Entregas con su acción (o sin ella, solo consulta).</summary>
    public class UcListaEntregas : UserControl
    {
        private readonly int vista;
        private readonly DataGridView grid = new DataGridView();
        private readonly BotonPill? btnAccion;
        private readonly Label lblVacio = new Label { AutoSize = true, ForeColor = Tema.Gris, Location = new Point(16, 56), Visible = false };

        public UcListaEntregas() : this(1, null) { }

        public UcListaEntregas(int vista, string? accion)
        {
            this.vista = vista;
            BackColor = Tema.Pergamino;
            Font = Tema.Texto;

            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.MultiSelect = false;
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(grid);
            tarjeta.Controls.Add(lblVacio);
            lblVacio.BringToFront();
            lblVacio.Text = vista == 1 ? "No hay reservaciones liquidadas por entregar."
                          : vista == 2 ? "No hay eventos en curso." : "No hay recolecciones pendientes para hoy.";

            var barra = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 52, FlowDirection = FlowDirection.RightToLeft };
            if (accion != null)
            {
                btnAccion = new BotonPill { Text = accion, Size = new Size(TextRenderer.MeasureText(accion, Tema.TextoMedio).Width + 44, 40), Margin = Padding.Empty };
                btnAccion.Click += async (_, _) => await AccionAsync();
                barra.Controls.Add(btnAccion);
                grid.CellDoubleClick += async (_, e) => { if (e.RowIndex >= 0) await AccionAsync(); };
            }
            var actualizar = new BotonPill { Text = "Actualizar", Variante = VarianteBoton.Blanco, Size = new Size(120, 40), Margin = new Padding(0, 0, 8, 0) };
            actualizar.Click += async (_, _) => await RecargarAsync();
            barra.Controls.Add(actualizar);

            Controls.Add(tarjeta);
            Controls.Add(barra);
            EstiloGrid.AlCambiarFila(grid, () => { if (btnAccion != null) btnAccion.Enabled = grid.CurrentRow != null; });
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            await RecargarAsync();
        }

        private async Task RecargarAsync()
        {
            DataTable datos;
            try
            {
                datos = await ReservacionServicio.EntregasAsync(vista);
            }
            catch (Exception ex)
            {
                if (!IsDisposed) MessageBox.Show(FindForm(), ErrorSql.Mensaje(ex), "Entregas", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            if (IsDisposed) return;

            bool primeraVez = grid.DataSource == null;
            grid.DataSource = datos;
            if (primeraVez)
            {
                grid.Columns["id_reservacion"].Visible = false;
                grid.Columns["telefono"].Visible = false;
                grid.Columns["folio"].HeaderText = "Folio";
                grid.Columns["folio"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
                grid.Columns["cliente"].HeaderText = "Cliente";
                grid.Columns["direccion_evento"].HeaderText = "Dirección";
                grid.Columns["direccion_evento"].FillWeight = 160;
                grid.Columns["zona"].HeaderText = "Zona";
                foreach (var c in new[] { "fecha_entrega", "fecha_recoleccion" })
                {
                    grid.Columns[c].DefaultCellStyle.Format = "dd/MM HH:mm";
                    grid.Columns[c].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
                }
                grid.Columns["fecha_entrega"].HeaderText = "Entrega";
                grid.Columns["fecha_recoleccion"].HeaderText = "Recolección";
                grid.Columns["vehiculo"].HeaderText = "Camioneta";
                grid.Columns["vehiculo"].Visible = vista != 1;
                EstiloGrid.Cantidad(grid.Columns["personal"], "Personal");
                grid.Columns["personal"].Visible = vista != 1;
            }
            lblVacio.Visible = datos.Rows.Count == 0;
            if (grid.CurrentCell == null && grid.Rows.Count > 0) grid.CurrentCell = grid.Rows[0].Cells["folio"];
            if (btnAccion != null) btnAccion.Enabled = grid.CurrentRow != null;
        }

        private async Task AccionAsync()
        {
            if (btnAccion == null || !(grid.CurrentRow?.DataBoundItem is DataRowView f)) return;
            int id = (int)f["id_reservacion"];
            string folio = (string)f["folio"];
            string detalle = $"{f["cliente"]}  ·  {f["direccion_evento"]}  ·  entrega {(DateTime)f["fecha_entrega"]:dd/MM HH:mm}, recolección {(DateTime)f["fecha_recoleccion"]:dd/MM HH:mm}";
            using (FrmEditarBase frm = vista == 1 ? new FrmEntregar(id, folio, detalle) : (FrmEditarBase)new FrmRecoleccion(id, folio, detalle))
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await RecargarAsync(); // regla 11: la reservación pasa a la siguiente pestaña
        }
    }
}
