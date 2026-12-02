using System;
using System.Data;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Models;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Pagos: a la izquierda se busca la reservación (folio, cliente o teléfono); a la derecha su detalle con saldo,
    /// depósito, cargos y pagos, y los procesos que tocan según el estado: registrar pago, liquidar, cerrar y
    /// (Gerente o Administrador) cancelar.
    /// </summary>
    public class UcPagos : UserControl
    {
        private readonly CampoTexto txtBuscar = new CampoTexto();
        private readonly DataGridView gridReservaciones = new DataGridView();
        private readonly DataGridView gridPagos = new DataGridView();
        private readonly Label lblFolio = new Label { AutoSize = true, Font = Tema.Encabezado };
        private readonly ChipEstado chipEstado = new ChipEstado();
        private readonly Label lblDatos = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private readonly Label lblDinero = new Label { AutoSize = true, Font = Tema.TextoMedio };
        private readonly Label lblSaldo = new Label { AutoSize = true, Font = Tema.Subtitulo };
        private readonly BotonPill btnPago = new BotonPill { Text = "Registrar pago" };
        private readonly BotonPill btnLiquidar = new BotonPill { Text = "Liquidar", Variante = VarianteBoton.Lima };
        private readonly BotonPill btnCerrar = new BotonPill { Text = "Cerrar", Variante = VarianteBoton.Lima };
        private readonly BotonPill btnCancelar = new BotonPill { Text = "Cancelar reservación", Variante = VarianteBoton.Blanco };
        private readonly Panel detalle = new Panel { Dock = DockStyle.Fill, Visible = false };
        private readonly Label lblVacio = new Label { Text = "Elige una reservación para ver sus pagos.", AutoSize = true, ForeColor = Tema.Gris, Location = new Point(24, 24) };
        private readonly Timer temporizador = new Timer { Interval = 350 };
        private readonly bool esGerente = Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador");
        private ReservacionDetalle? actual;
        private int versionLista, versionDetalle;
        private bool ocupado;

        public UcPagos()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;
            Padding = new Padding(20);

            var titulo = new Label { Text = "Pagos", Font = Tema.Encabezado, AutoSize = true, Dock = DockStyle.Top };
            var columnas = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, Padding = new Padding(0, 12, 0, 0) };
            columnas.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 42));
            columnas.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 58));

            // Izquierda: buscador y lista.
            txtBuscar.Placeholder = "Folio, cliente o teléfono…";
            txtBuscar.Icono = Recursos.Imagen("buscar.png");
            txtBuscar.AccessibleName = "Buscar reservación";
            txtBuscar.Dock = DockStyle.Top;
            txtBuscar.Height = 44;
            ConfigurarGrid(gridReservaciones);
            var tarjetaLista = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(12, 6, 12, 12) };
            tarjetaLista.Controls.Add(gridReservaciones);
            var izquierda = new Panel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, 12, 0) };
            izquierda.Controls.Add(tarjetaLista);
            izquierda.Controls.Add(new Panel { Dock = DockStyle.Top, Height = 12 });
            izquierda.Controls.Add(txtBuscar);

            // Derecha: detalle.
            var tarjetaDetalle = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(20, 16, 20, 16) };
            ConfigurarGrid(gridPagos);
            var encabezado = new Panel { Dock = DockStyle.Top, Height = 150 };
            lblFolio.Location = new Point(0, 0);
            chipEstado.Location = new Point(200, 6);
            lblDatos.Location = new Point(2, 40);
            lblDinero.Location = new Point(2, 84);
            lblSaldo.Location = new Point(0, 112);
            encabezado.Controls.AddRange(new Control[] { lblFolio, chipEstado, lblDatos, lblDinero, lblSaldo });
            var botones = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 52, Padding = new Padding(0, 12, 0, 0) };
            foreach (var b in new[] { btnPago, btnLiquidar, btnCerrar, btnCancelar })
            {
                b.Size = new Size(TextRenderer.MeasureText(b.Text, Tema.TextoMedio).Width + 40, 40);
                b.Margin = new Padding(0, 0, 8, 0);
                botones.Controls.Add(b);
            }
            btnCancelar.Visible = esGerente;
            detalle.Controls.Add(gridPagos);
            detalle.Controls.Add(new Label { Text = "Pagos registrados", Dock = DockStyle.Top, Height = 26, Font = Tema.TextoMedio });
            detalle.Controls.Add(encabezado);
            detalle.Controls.Add(botones);
            tarjetaDetalle.Controls.Add(detalle);
            tarjetaDetalle.Controls.Add(lblVacio);

            columnas.Controls.Add(izquierda, 0, 0);
            columnas.Controls.Add(tarjetaDetalle, 1, 0);
            Controls.Add(columnas);
            Controls.Add(titulo);

            temporizador.Tick += async (_, _) => { temporizador.Stop(); await BuscarAsync(); };
            txtBuscar.TextChanged += (_, _) => { temporizador.Stop(); temporizador.Start(); };
            EstiloGrid.AlCambiarFila(gridReservaciones, async () => await MostrarSeleccionAsync());
            btnPago.Click += async (_, _) => await AbrirAsync(r => new FrmRegistrarPago(r));
            btnCerrar.Click += async (_, _) => await AbrirAsync(r => new FrmCerrarReservacion(r));
            btnCancelar.Click += async (_, _) => await AbrirAsync(r => new FrmCancelarReservacion(r.IdReservacion, r.Folio));
            btnLiquidar.Click += async (_, _) => await LiquidarAsync();
        }

        private static void ConfigurarGrid(DataGridView g)
        {
            EstiloGrid.Aplicar(g);
            g.Dock = DockStyle.Fill;
            g.ReadOnly = true;
            g.AllowUserToAddRows = g.AllowUserToDeleteRows = false;
            g.MultiSelect = false;
            g.DefaultCellStyle.Padding = g.ColumnHeadersDefaultCellStyle.Padding = new Padding(6, 0, 6, 0);
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            await BuscarAsync();
            txtBuscar.CajaTexto.Focus();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) temporizador.Dispose();
            base.Dispose(disposing);
        }

        private async Task BuscarAsync(int? idSeleccionar = null)
        {
            int version = ++versionLista;
            DataTable datos;
            try
            {
                datos = await ReservacionServicio.ListarAsync(txtBuscar.Text.Trim(), null, null, null, null, 1);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && version == versionLista) Avisar(ErrorSql.Mensaje(ex));
                return;
            }
            if (IsDisposed || version != versionLista) return;

            bool primeraVez = gridReservaciones.DataSource == null;
            gridReservaciones.DataSource = datos;
            if (primeraVez)
            {
                foreach (DataGridViewColumn c in gridReservaciones.Columns)
                    c.Visible = c.Name == "folio" || c.Name == "cliente" || c.Name == "estado" || c.Name == "saldo";
                gridReservaciones.Columns["folio"].HeaderText = "Folio";
                gridReservaciones.Columns["folio"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
                gridReservaciones.Columns["cliente"].HeaderText = "Cliente";
                gridReservaciones.Columns["estado"].HeaderText = "Estado";
                gridReservaciones.Columns["estado"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
                EstiloGrid.Dinero(gridReservaciones.Columns["saldo"], "Saldo");
            }
            if (gridReservaciones.CurrentCell == null && gridReservaciones.Rows.Count > 0)
                gridReservaciones.CurrentCell = gridReservaciones.Rows[0].Cells["folio"];
            if (idSeleccionar != null)
                foreach (DataGridViewRow fila in gridReservaciones.Rows)
                    if (fila.DataBoundItem is DataRowView f && (int)f["id_reservacion"] == idSeleccionar)
                        gridReservaciones.CurrentCell = fila.Cells["folio"];
            await MostrarSeleccionAsync();
        }

        private async Task MostrarSeleccionAsync()
        {
            if (!(gridReservaciones.CurrentRow?.DataBoundItem is DataRowView f))
            {
                detalle.Visible = false;
                lblVacio.Visible = true;
                return;
            }
            int version = ++versionDetalle;
            int id = (int)f["id_reservacion"];
            ReservacionDetalle r;
            DataTable pagos;
            try
            {
                r = await ReservacionServicio.ObtenerAsync(id);
                pagos = await ReservacionServicio.PagosAsync(id);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && version == versionDetalle) Avisar(ErrorSql.Mensaje(ex));
                return;
            }
            if (IsDisposed || version != versionDetalle) return;

            actual = r;
            lblFolio.Text = r.Folio;
            chipEstado.Text = r.Estado;
            chipEstado.Estilo = ChipEstado.EstiloPara(r.IdEstado);
            chipEstado.Left = lblFolio.Right + 12;
            lblDatos.Text = $"{r.Cliente}  ·  {r.Telefono}\n{r.TipoEvento} el {r.FechaEvento:dd/MM/yyyy}  ·  {r.Zona}" + (r.Vehiculo == null ? "" : $"  ·  camioneta {r.Vehiculo}");
            lblDinero.Text = $"Total {r.Total:C}   ·   Pagado {r.Pagado:C}   ·   Depósito {r.DepositoPagado:C} de {r.DepositoGarantia:C}" +
                             (r.Cargos > 0 ? $"   ·   Cargos {r.Cargos:C}" : "");
            lblSaldo.Text = r.Saldo > 0 ? $"Saldo pendiente {r.Saldo:C}" : "Sin saldo pendiente";
            lblSaldo.ForeColor = r.Saldo > 0 ? Tema.Error : Tema.Tinta;

            gridPagos.DataSource = pagos;
            gridPagos.Columns["fecha_pago"].HeaderText = "Fecha";
            gridPagos.Columns["fecha_pago"].DefaultCellStyle.Format = "dd/MM/yyyy HH:mm";
            gridPagos.Columns["fecha_pago"].AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
            gridPagos.Columns["tipo_pago"].HeaderText = "Tipo";
            gridPagos.Columns["metodo"].HeaderText = "Método";
            EstiloGrid.Dinero(gridPagos.Columns["monto"], "Monto");
            gridPagos.Columns["referencia"].HeaderText = "Referencia";

            detalle.Visible = true;
            lblVacio.Visible = false;
            ActualizarBotones();
        }

        // Cada botón solo se activa en el estado en que su SP lo permite.
        private void ActualizarBotones()
        {
            var r = actual;
            int e = r?.IdEstado ?? 0;
            btnPago.Enabled = !ocupado && r != null && (e == ReservacionServicio.Pendiente
                || (e == ReservacionServicio.Confirmada && (r.Saldo > 0 || r.DepositoPendiente > 0))
                || (e == ReservacionServicio.Liquidada && r.DepositoPendiente > 0));
            btnLiquidar.Enabled = !ocupado && e == ReservacionServicio.Confirmada && r!.Saldo <= 0 && r.DepositoPendiente <= 0;
            btnCerrar.Enabled = !ocupado && e == ReservacionServicio.Recolectada;
            btnCancelar.Enabled = !ocupado && e >= ReservacionServicio.Pendiente && e <= ReservacionServicio.Liquidada;
        }

        private async Task AbrirAsync(Func<ReservacionDetalle, FrmEditarBase> crear)
        {
            if (actual == null) return;
            using (var frm = crear(actual))
                if (frm.ShowDialog(FindForm()) == DialogResult.OK)
                    await BuscarAsync(actual.IdReservacion); // regla 11
        }

        private async Task LiquidarAsync()
        {
            if (actual == null || ocupado) return;
            if (MessageBox.Show(FindForm(), $"¿Marcar {actual.Folio} como Liquidada? Queda lista para entregar.", "Liquidar",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
                return;
            ocupado = true;
            ActualizarBotones();
            try
            {
                await ReservacionServicio.LiquidarAsync(actual.IdReservacion);
                await BuscarAsync(actual.IdReservacion);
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
            MessageBox.Show(FindForm(), mensaje, "Pagos", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
}
