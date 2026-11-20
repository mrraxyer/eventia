using System;
using System.Collections.Generic;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>Pantalla de Inicio (dash.jpeg). Datos de vw_ResumenInicio y vw_ProximosEventos.</summary>
    public partial class UcInicio : UserControl
    {
        private const int MaxEventos = 5;
        private const int AltoFila = 43;
        private const string SeccionReservaciones = "Reservaciones";
        private readonly Navegador? navegador;

        // Solo para el diseñador de Visual Studio.
        public UcInicio()
        {
            InitializeComponent();
            AplicarTema();
        }

        public UcInicio(Navegador navegador) : this()
        {
            this.navegador = navegador;
            // Almacén no tiene Reservaciones: sin destino, los botones no se muestran.
            bool puedeReservar = navegador.Existe(SeccionReservaciones);
            btnNuevaReservacion.Visible = btnCalendario.Visible = puedeReservar;
            if (!puedeReservar) panelBienvenida.Height = 200;
            AjustarAlto();
        }

        private void AplicarTema()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;

            panelBienvenida.ColorRelleno = Tema.Lima;
            lblSaludo.Font = Tema.Texto;
            lblMarca.Font = Tema.Numero;
            lblDescripcion.Font = Tema.Texto;
            picIlustracion.Image = Recursos.Imagen("ilustracion_inicio.png");

            foreach (var tarjeta in new[] { tarjetaEventos, tarjetaEntregas, tarjetaSaldos })
                tarjeta.Font = Tema.Encabezado;

            lblProximos.Font = Tema.TextoMedio;
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (navegador == null) return; // en el diseñador no hay base de datos
            await CargarAsync();
        }

        private async Task CargarAsync()
        {
            ResumenInicio resumen;
            List<ProximoEvento> eventos;
            try
            {
                var tResumen = InicioRepositorio.ObtenerResumenAsync();
                var tEventos = InicioRepositorio.ObtenerProximosEventosAsync(MaxEventos);
                await Task.WhenAll(tResumen, tEventos);
                resumen = tResumen.Result;
                eventos = tEventos.Result;
            }
            catch (Exception ex)
            {
                if (IsDisposed) return;
                MessageBox.Show(this, ErrorSql.Mensaje(ex), "Inicio", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            if (IsDisposed) return; // el usuario cambió de sección mientras cargaba

            tarjetaEventos.Valor = resumen.EventosMes.ToString();
            tarjetaEntregas.Valor = resumen.EntregasSemana.ToString();
            tarjetaSaldos.Valor = resumen.SaldosPendientes.ToString();
            MostrarEventos(eventos);
        }

        private void MostrarEventos(List<ProximoEvento> eventos)
        {
            tablaEventos.SuspendLayout();
            tablaEventos.Controls.Clear();
            tablaEventos.RowStyles.Clear();
            tablaEventos.RowCount = 0;

            if (eventos.Count == 0)
            {
                AgregarFila(new Label { Text = "No hay eventos próximos.", ForeColor = Tema.Gris, AutoSize = true, Anchor = AnchorStyles.Left });
            }
            foreach (var ev in eventos)
            {
                AgregarFila(
                    new Label { Text = $"{ev.Cliente} · {ev.TipoEvento}", AutoSize = true, AutoEllipsis = true, Anchor = AnchorStyles.Left, Margin = new Padding(0) },
                    new Label { Text = ev.FechaEvento.ToString("dd/MM"), ForeColor = Tema.Gris, AutoSize = true, Anchor = AnchorStyles.Right, Margin = new Padding(12, 0, 10, 0) },
                    new ChipEstado { Text = ev.EstadoTexto, Estilo = ChipEstado.EstiloPara(ev.EstadoTexto), Anchor = AnchorStyles.Right, Margin = new Padding(0) });
            }
            tablaEventos.ResumeLayout();
            AjustarAlto();
        }

        // La lista crece con sus filas y la pantalla completa se desplaza si no cabe:
        // AutoScrollMinSize agranda el área donde se acomodan los paneles con Dock = Top.
        private void AjustarAlto()
        {
            panelEventos.Height = panelEventos.Padding.Vertical + lblProximos.Height + Math.Max(1, tablaEventos.RowCount) * AltoFila;
            AutoScrollMinSize = new Size(0, Padding.Vertical + panelBienvenida.Height + tablaIndicadores.Height + panelEventos.Height);
        }

        private void AgregarFila(params Control[] celdas)
        {
            int fila = tablaEventos.RowCount++;
            tablaEventos.RowStyles.Add(new RowStyle(SizeType.Absolute, AltoFila));
            for (int col = 0; col < celdas.Length; col++)
                tablaEventos.Controls.Add(celdas[col], col, fila);
        }

        // Divisor arriba de cada fila, como en la captura.
        private void tablaEventos_CellPaint(object sender, TableLayoutCellPaintEventArgs e)
        {
            using (var pen = new Pen(Tema.Borde))
                e.Graphics.DrawLine(pen, e.CellBounds.Left, e.CellBounds.Top, e.CellBounds.Right, e.CellBounds.Top);
        }

        // Se navega después del clic: Navegador libera esta pantalla y no debe hacerlo dentro de su propio evento.
        private void IrAReservaciones() => BeginInvoke((Action)(() => navegador?.Ir(SeccionReservaciones)));

        // El mismo diálogo que en Reservaciones; al guardar se recargan los indicadores (regla 11).
        private async void btnNuevaReservacion_Click(object sender, EventArgs e)
        {
            using (var frm = new Forms.FrmReservacionEditar())
                if (frm.ShowDialog(FindForm()) == DialogResult.OK && !IsDisposed)
                    await CargarAsync();
        }
        private void btnCalendario_Click(object sender, EventArgs e) => IrAReservaciones();
    }
}
