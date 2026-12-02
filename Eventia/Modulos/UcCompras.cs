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
    /// <summary>Sección Compras (Gerente y Administrador): Compras y Proveedores.</summary>
    public class UcCompras : UcPestanas
    {
        public UcCompras() : base("Compras")
        {
            AgregarPestana("Compras", () => new UcComprasLista());
            AgregarPestana("Proveedores", () => new UcProveedores());
        }
    }

    public class UcProveedores : UcCatalogo
    {
        public UcProveedores() : base("", "al proveedor") { }

        protected override string ColumnaId => "id_proveedor";
        protected override string ColumnaNombre => "razon_social";
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => ProveedorRepositorio.ListarAsync(filtro, soloActivos);
        protected override FrmEditarBase CrearEditor(int? id) => new FrmProveedorEditar(id);
        protected override Task CambiarActivoAsync(int id, bool activo) => ProveedorRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["razon_social"].HeaderText = "Razón social";
            Grid.Columns["razon_social"].FillWeight = 170;
            Grid.Columns["rfc"].HeaderText = "RFC";
            Grid.Columns["contacto"].HeaderText = "Contacto";
            Grid.Columns["telefono"].HeaderText = "Teléfono";
            Grid.Columns["correo"].HeaderText = "Correo";
            Grid.Columns["correo"].FillWeight = 140;
        }
    }

    /// <summary>
    /// Compras: misma forma que UcCatalogo (buscador con retraso, tabla, botones que se bloquean al trabajar),
    /// pero con estados en lugar de activo/inactivo: Registrada → Recibida o Cancelada.
    /// </summary>
    public class UcComprasLista : UserControl
    {
        private readonly CampoTexto txtBuscar = new CampoTexto();
        private readonly CampoLista lstEstado = new CampoLista();
        private readonly DataGridView grid = new DataGridView();
        private readonly BotonPill btnNueva = new BotonPill { Text = "Nueva compra" };
        private readonly BotonPill btnVer = new BotonPill { Text = "Ver", Variante = VarianteBoton.Blanco };
        private readonly BotonPill btnRecibir = new BotonPill { Text = "Marcar recibida", Variante = VarianteBoton.Blanco };
        private readonly BotonPill btnCancelar = new BotonPill { Text = "Cancelar compra", Variante = VarianteBoton.Blanco };
        private readonly Timer temporizador = new Timer { Interval = 350 };
        private int version;
        private bool ocupado;

        public UcComprasLista()
        {
            BackColor = Tema.Pergamino;
            Font = Tema.Texto;

            var encabezado = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 56, FlowDirection = FlowDirection.RightToLeft };
            foreach (var b in new[] { btnCancelar, btnRecibir, btnVer, btnNueva })
            {
                b.Size = new Size(TextRenderer.MeasureText(b.Text, Tema.TextoMedio).Width + 44, 40);
                b.Margin = new Padding(8, 0, 0, 0);
                encabezado.Controls.Add(b);
            }

            txtBuscar.Placeholder = "Buscar por folio o proveedor…";
            txtBuscar.Icono = Recursos.Imagen("buscar.png");
            txtBuscar.AccessibleName = "Buscar";
            txtBuscar.Bounds = new Rectangle(0, 4, 320, 44);
            lstEstado.Bounds = new Rectangle(336, 4, 200, 44);
            lstEstado.AccessibleName = lstEstado.Lista.AccessibleName = "Estado";
            var filtros = new Panel { Dock = DockStyle.Top, Height = 64 };
            filtros.Controls.AddRange(new Control[] { txtBuscar, lstEstado });

            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.MultiSelect = false;
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(grid);

            Controls.Add(tarjeta);
            Controls.Add(filtros);
            Controls.Add(encabezado);

            temporizador.Tick += async (_, _) => { temporizador.Stop(); await RecargarAsync(); };
            txtBuscar.TextChanged += (_, _) => { temporizador.Stop(); temporizador.Start(); };
            lstEstado.Lista.SelectedIndexChanged += async (_, _) => { if (grid.DataSource != null) await RecargarAsync(); };
            EstiloGrid.AlCambiarFila(grid, ActualizarBotones);
            grid.CellDoubleClick += (_, e) => { if (e.RowIndex >= 0) Ver(); };
            grid.CellFormatting += (_, e) =>
            {
                if (e.RowIndex >= 0 && grid.Rows[e.RowIndex].DataBoundItem is DataRowView f && (string)f["estado"] == "Cancelada")
                    e.CellStyle.ForeColor = Tema.Gris;
            };
            btnNueva.Click += async (_, _) => await NuevaAsync();
            btnVer.Click += (_, _) => Ver();
            btnRecibir.Click += async (_, _) => await CambiarEstadoAsync(recibir: true);
            btnCancelar.Click += async (_, _) => await CambiarEstadoAsync(recibir: false);
        }

        private DataRowView? FilaActual => grid.CurrentRow?.DataBoundItem as DataRowView;

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            // Aquí y no en el constructor: el ComboBox necesita estar en un formulario para llenarse.
            var estados = new DataTable();
            estados.Columns.Add("texto");
            estados.Columns.Add("valor");
            foreach (var est in new[] { "Registrada", "Recibida", "Cancelada" }) estados.Rows.Add(est, est);
            lstEstado.Cargar(estados, "texto", "valor", opcionVacia: "Todos los estados");
            await RecargarAsync();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) temporizador.Dispose();
            base.Dispose(disposing);
        }

        private async Task RecargarAsync(int? idSeleccionar = null)
        {
            int miVersion = ++version;
            idSeleccionar ??= FilaActual?["id_compra"] as int?;
            DataTable datos;
            try
            {
                datos = await CompraServicio.ListarAsync(txtBuscar.Text.Trim(), lstEstado.Valor as string);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && miVersion == version) Avisar(ErrorSql.Mensaje(ex));
                return;
            }
            if (IsDisposed || miVersion != version) return;

            bool primeraVez = grid.DataSource == null;
            grid.DataSource = datos;
            if (primeraVez)
            {
                grid.Columns["id_compra"].Visible = false;
                grid.Columns["folio"].HeaderText = "Folio";
                grid.Columns["proveedor"].HeaderText = "Proveedor";
                grid.Columns["proveedor"].FillWeight = 180;
                grid.Columns["fecha_compra"].HeaderText = "Fecha";
                grid.Columns["fecha_compra"].DefaultCellStyle.Format = "dd/MM/yyyy HH:mm";
                grid.Columns["estado"].HeaderText = "Estado";
                EstiloGrid.Dinero(grid.Columns["total"], "Total");
            }
            if (grid.CurrentCell == null && grid.Rows.Count > 0) grid.CurrentCell = grid.Rows[0].Cells["folio"];
            foreach (DataGridViewRow fila in grid.Rows)
                if (fila.DataBoundItem is DataRowView f && (int)f["id_compra"] == idSeleccionar)
                    grid.CurrentCell = fila.Cells["folio"];
            ActualizarBotones();
        }

        private void ActualizarBotones()
        {
            string? estado = FilaActual?["estado"] as string;
            btnNueva.Enabled = !ocupado;
            btnVer.Enabled = estado != null && !ocupado;
            btnRecibir.Enabled = btnCancelar.Enabled = estado == "Registrada" && !ocupado;
        }

        private async Task NuevaAsync()
        {
            using (var frm = new FrmCompraEditar(null))
            {
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await RecargarAsync(frm.IdGuardado); // regla 11
            }
        }

        private void Ver()
        {
            if (FilaActual is DataRowView f && !ocupado)
                using (var frm = new FrmCompraEditar((int)f["id_compra"]))
                    frm.ShowDialog(FindForm());
        }

        private async Task CambiarEstadoAsync(bool recibir)
        {
            if (!(FilaActual is DataRowView f) || ocupado) return;
            int id = (int)f["id_compra"];
            string pregunta = recibir
                ? $"¿Marcar la compra {f["folio"]} como recibida?\nSus artículos se suman a las existencias y ya no se podrá cancelar."
                : $"¿Cancelar la compra {f["folio"]}?\nNo mueve inventario y no se puede deshacer.";
            if (MessageBox.Show(FindForm(), pregunta, recibir ? "Recibir compra" : "Cancelar compra",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
                return;

            ocupado = true;
            ActualizarBotones();
            try
            {
                if (recibir) await CompraServicio.RecibirAsync(id);
                else await CompraServicio.CancelarAsync(id);
                await RecargarAsync(id);
            }
            catch (Exception ex)
            {
                Avisar(ErrorSql.Mensaje(ex));
            }
            finally
            {
                ocupado = false;
                if (!IsDisposed) ActualizarBotones();
            }
        }

        private void Avisar(string mensaje) =>
            MessageBox.Show(FindForm(), mensaje, "Compras", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
}
