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
    /// Reservaciones: filtros combinados (texto, estado, rango de fecha del evento, tipo de evento), chip de estado
    /// por fila y paginación de 50 en 50 (la hace el SP con OFFSET/FETCH).
    /// </summary>
    public class UcReservaciones : UserControl
    {
        private readonly CampoTexto txtBuscar = new CampoTexto();
        private readonly CampoLista lstEstado = new CampoLista();
        private readonly CampoLista lstTipo = new CampoLista();
        private readonly DateTimePicker dtpDesde = new DateTimePicker();
        private readonly DateTimePicker dtpHasta = new DateTimePicker();
        private readonly DataGridView grid = new DataGridView();
        private readonly BotonPill btnNueva = new BotonPill { Text = "Nueva reservación" };
        private readonly BotonPill btnAnticipo = new BotonPill { Text = "Registrar anticipo", Variante = VarianteBoton.Blanco };
        private readonly BotonPill btnCancelar = new BotonPill { Text = "Cancelar", Variante = VarianteBoton.Blanco, Visible = Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador") };
        private readonly BotonPill btnAnterior = new BotonPill { Text = "Anterior", Variante = VarianteBoton.Blanco };
        private readonly BotonPill btnSiguiente = new BotonPill { Text = "Siguiente", Variante = VarianteBoton.Blanco };
        private readonly Label lblPagina = new Label { AutoSize = true, ForeColor = Tema.Gris, Margin = new Padding(12, 12, 12, 0) };
        private readonly Timer temporizador = new Timer { Interval = 350 };
        private int pagina = 1, paginas = 1, version;
        private bool listo;

        public UcReservaciones()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;
            Padding = new Padding(20);

            var titulo = new Label { Text = "Reservaciones", Font = Tema.Encabezado, AutoSize = true, Anchor = AnchorStyles.Left };
            var encabezado = new TableLayoutPanel { Dock = DockStyle.Top, Height = 56, ColumnCount = 4, RowCount = 1 };
            encabezado.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            for (int i = 0; i < 3; i++) encabezado.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            foreach (var b in new[] { btnNueva, btnAnticipo, btnCancelar })
            {
                b.Size = new Size(TextRenderer.MeasureText(b.Text, Tema.TextoMedio).Width + 44, 40);
                b.Margin = new Padding(8, 0, 0, 0);
            }
            encabezado.Controls.Add(titulo, 0, 0);
            encabezado.Controls.Add(btnNueva, 1, 0);
            encabezado.Controls.Add(btnAnticipo, 2, 0);
            encabezado.Controls.Add(btnCancelar, 3, 0);

            // Filtros: bajan de línea si la ventana es angosta.
            txtBuscar.Placeholder = "Folio, cliente o teléfono…";
            txtBuscar.Icono = Recursos.Imagen("buscar.png");
            txtBuscar.AccessibleName = "Buscar";
            txtBuscar.Size = new Size(240, 44);
            lstEstado.Size = lstTipo.Size = new Size(170, 44);
            lstEstado.AccessibleName = lstEstado.Lista.AccessibleName = "Estado";
            lstTipo.AccessibleName = lstTipo.Lista.AccessibleName = "Tipo de evento";
            foreach (var dtp in new[] { dtpDesde, dtpHasta })
            {
                dtp.Format = DateTimePickerFormat.Custom;
                dtp.CustomFormat = "dd/MM/yyyy";
                dtp.ShowCheckBox = true; // sin palomita = sin límite
                dtp.Checked = false;
                dtp.Width = 140;
                dtp.Margin = new Padding(0, 10, 12, 0);
            }
            dtpDesde.AccessibleName = "Eventos desde";
            dtpHasta.AccessibleName = "Eventos hasta";
            var filtros = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = true, Padding = new Padding(0, 4, 0, 8) };
            foreach (var c in new Control[] { txtBuscar, lstEstado, lstTipo }) c.Margin = new Padding(0, 0, 12, 8);
            filtros.Controls.AddRange(new Control[]
            {
                txtBuscar, lstEstado, lstTipo,
                new Label { Text = "Evento del", AutoSize = true, Margin = new Padding(0, 14, 6, 0) }, dtpDesde,
                new Label { Text = "al", AutoSize = true, Margin = new Padding(0, 14, 6, 0) }, dtpHasta,
            });

            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.MultiSelect = false;
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(grid);

            btnAnterior.Size = btnSiguiente.Size = new Size(110, 36);
            var paginador = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 52, Padding = new Padding(0, 12, 0, 0) };
            paginador.Controls.AddRange(new Control[] { btnAnterior, lblPagina, btnSiguiente });

            Controls.Add(tarjeta);
            Controls.Add(paginador);
            Controls.Add(filtros);
            Controls.Add(encabezado);

            temporizador.Tick += async (_, _) => { temporizador.Stop(); await RecargarAsync(primeraPagina: true); };
            txtBuscar.TextChanged += (_, _) => { temporizador.Stop(); temporizador.Start(); };
            foreach (var l in new[] { lstEstado, lstTipo })
                l.Lista.SelectedIndexChanged += async (_, _) => { if (listo) await RecargarAsync(primeraPagina: true); };
            foreach (var d in new[] { dtpDesde, dtpHasta })
                d.ValueChanged += async (_, _) => { if (listo) await RecargarAsync(primeraPagina: true); };
            btnAnterior.Click += async (_, _) => { pagina--; await RecargarAsync(); };
            btnSiguiente.Click += async (_, _) => { pagina++; await RecargarAsync(); };
            EstiloGrid.AlCambiarFila(grid, ActualizarBotones);
            grid.CellPainting += PintarChip;
            btnNueva.Click += async (_, _) => await NuevaAsync();
            btnAnticipo.Click += async (_, _) => await AnticipoAsync();
            btnCancelar.Click += async (_, _) => await CancelarAsync();
        }

        private DataRowView? FilaActual => grid.CurrentRow?.DataBoundItem as DataRowView;

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            try
            {
                // Aquí y no en el constructor: el ComboBox necesita estar en un formulario para llenarse.
                var estados = new DataTable();
                estados.Columns.Add("texto");
                estados.Columns.Add("valor", typeof(int));
                string[] nombres = { "Pendiente", "Confirmada", "Liquidada", "Entregada", "Recolectada", "Cerrada", "Cancelada" };
                for (int i = 0; i < nombres.Length; i++) estados.Rows.Add(nombres[i], i + 1); // id fijos (CLAUDE.md)
                lstEstado.Cargar(estados, "texto", "valor", opcionVacia: "Todos los estados");
                lstTipo.Cargar(await CatalogoRepositorio.TiposEvento.ListarAsync(null, soloActivos: false), "nombre", "id_tipo_evento", opcionVacia: "Todos los tipos");
            }
            catch (Exception ex)
            {
                Avisar(ErrorSql.Mensaje(ex));
            }
            listo = true;
            await RecargarAsync(primeraPagina: true);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) temporizador.Dispose();
            base.Dispose(disposing);
        }

        private async Task RecargarAsync(bool primeraPagina = false, int? idSeleccionar = null)
        {
            if (primeraPagina) pagina = 1;
            int miVersion = ++version;
            idSeleccionar ??= FilaActual?["id_reservacion"] as int?;
            DataTable datos;
            try
            {
                datos = await ReservacionServicio.ListarAsync(txtBuscar.Text.Trim(), lstEstado.Valor as int?,
                    dtpDesde.Checked ? dtpDesde.Value : (DateTime?)null, dtpHasta.Checked ? dtpHasta.Value : (DateTime?)null,
                    lstTipo.Valor as int?, pagina);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && miVersion == version) Avisar(ErrorSql.Mensaje(ex));
                return;
            }
            if (IsDisposed || miVersion != version) return;

            int totalFilas = datos.Rows.Count > 0 ? (int)datos.Rows[0]["total_filas"] : 0;
            paginas = Math.Max(1, (totalFilas + ReservacionServicio.TamanoPagina - 1) / ReservacionServicio.TamanoPagina);
            lblPagina.Text = totalFilas == 0 ? "Sin reservaciones con esos filtros" : $"Página {pagina} de {paginas}  ·  {totalFilas} reservaciones";

            bool primeraVez = grid.DataSource == null;
            grid.DataSource = datos;
            if (primeraVez) ConfigurarColumnas();
            if (grid.CurrentCell == null && grid.Rows.Count > 0) grid.CurrentCell = grid.Rows[0].Cells["folio"];
            foreach (DataGridViewRow fila in grid.Rows)
                if (fila.DataBoundItem is DataRowView f && (int)f["id_reservacion"] == idSeleccionar)
                    grid.CurrentCell = fila.Cells["folio"];
            ActualizarBotones();
        }

        private void ConfigurarColumnas()
        {
            foreach (var oculta in new[] { "id_reservacion", "id_estado_reservacion", "total_filas" })
                grid.Columns[oculta].Visible = false;
            grid.Columns["folio"].HeaderText = "Folio";
            grid.Columns["folio"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
            grid.Columns["cliente"].HeaderText = "Cliente";
            grid.Columns["cliente"].FillWeight = 170;
            grid.Columns["tipo_evento"].HeaderText = "Evento";
            grid.Columns["fecha_evento"].HeaderText = "Fecha";
            grid.Columns["fecha_evento"].DefaultCellStyle.Format = "dd/MM/yyyy";
            grid.Columns["fecha_evento"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
            grid.Columns["estado"].HeaderText = "Estado";
            grid.Columns["estado"].AutoSizeMode = DataGridViewAutoSizeColumnMode.None;
            grid.Columns["estado"].Width = 140;
            EstiloGrid.Dinero(grid.Columns["total"], "Total");
            EstiloGrid.Dinero(grid.Columns["saldo"], "Saldo");
        }

        // La columna Estado se dibuja como ChipEstado (lima para Confirmada).
        private void PintarChip(object sender, DataGridViewCellPaintingEventArgs e)
        {
            if (e.RowIndex < 0 || grid.Columns[e.ColumnIndex].Name != "estado" || !(grid.Rows[e.RowIndex].DataBoundItem is DataRowView f)) return;
            e.PaintBackground(e.CellBounds, true);
            var area = new Rectangle(e.CellBounds.X + 10, e.CellBounds.Y, e.CellBounds.Width - 16, e.CellBounds.Height);
            ChipEstado.Dibujar(e.Graphics, area, (string)f["estado"], ChipEstado.EstiloPara((int)f["id_estado_reservacion"]), Tema.Pequeno, ajustarAlTexto: true);
            e.Handled = true;
        }

        private void ActualizarBotones()
        {
            btnAnticipo.Enabled = FilaActual?["id_estado_reservacion"] is int estado && estado == 1; // Pendiente
            btnCancelar.Enabled = FilaActual?["id_estado_reservacion"] is int e && e <= 3;   // antes de entregar
            btnAnterior.Enabled = pagina > 1;
            btnSiguiente.Enabled = pagina < paginas;
        }

        private async Task NuevaAsync()
        {
            using (var frm = new FrmReservacionEditar())
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await RecargarAsync(primeraPagina: true, idSeleccionar: frm.IdGuardado); // regla 11
        }

        private async Task AnticipoAsync()
        {
            if (!(FilaActual is DataRowView f)) return;
            using (var frm = new FrmAnticipo((int)f["id_reservacion"], (string)f["folio"], (string)f["cliente"], (decimal)f["total"]))
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await RecargarAsync(idSeleccionar: frm.IdGuardado);
        }

        // Regla 9: FrmCancelarReservacion muestra el reembolso y pide confirmación antes de cancelar.
        private async Task CancelarAsync()
        {
            if (!(FilaActual is DataRowView f)) return;
            using (var frm = new FrmCancelarReservacion((int)f["id_reservacion"], (string)f["folio"]))
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await RecargarAsync(idSeleccionar: frm.IdGuardado);
        }

        private void Avisar(string mensaje) =>
            MessageBox.Show(FindForm(), mensaje, "Reservaciones", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
}
