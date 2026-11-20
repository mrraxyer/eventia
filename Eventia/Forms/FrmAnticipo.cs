using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Registra el anticipo de una reservación Pendiente y la confirma (usp_ConfirmarReservacion: valida el
    /// mínimo de ANTICIPO_MIN_PCT, vuelve a revisar existencias y aparta el inventario).
    /// </summary>
    public class FrmAnticipo : FrmEditarBase
    {
        private readonly int idReservacion;
        private readonly decimal total;
        private readonly CampoLista lstMetodo;
        private readonly CampoNumero numMonto;
        private readonly CampoTexto txtReferencia;
        private readonly Label lblInfo = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private decimal minimo;

        public FrmAnticipo(int idReservacion, string folio, string cliente, decimal total) : base("anticipo", null)
        {
            this.idReservacion = idReservacion;
            this.total = total;
            Titulo = $"Anticipo de {folio}";
            var datos = AgregarPestana("Pago");
            lblInfo.Location = new Point(Celda(0, 0).X - 2, 8);
            lblInfo.Text = $"{cliente}  ·  Total {total:C}";
            datos.Controls.Add(lblInfo);
            lstMetodo = AgregarLista(datos, "Método de pago", 0, 1, obligatorio: true);
            numMonto = AgregarNumero(datos, "Anticipo ($) *", 1, 1, 2, 0, total);
            txtReferencia = AgregarCampo(datos, "Referencia (transferencia o terminal)", 0, 2, maximo: 60, columnas: 2);
            BtnGuardar.Text = "Confirmar";
            Dimensionar(3);
        }

        protected override async Task CargarAsync()
        {
            var config = await ReservacionServicio.ConfiguracionAsync();
            minimo = Math.Round(total * config.AnticipoMinPct / 100, 2);
            numMonto.Valor = minimo;
            lblInfo.Text += $"  ·  Anticipo mínimo {minimo:C} ({config.AnticipoMinPct:0.##} %)";
            lstMetodo.Cargar(await CatalogoRepositorio.MetodosPago.ListarAsync(null, soloActivos: true), "nombre", "id_metodo_pago");
        }

        protected override void Validar()
        {
            if (numMonto.Valor < minimo) MarcarError(numMonto, $"Al menos {minimo:C}.");
        }

        // Regla 9: confirma cobra y aparta inventario.
        protected override bool Confirmar() => MessageBox.Show(this,
            $"¿Registrar un anticipo de {numMonto.Valor:C} y confirmar la reservación?\nSe aparta el inventario para esas fechas.",
            "Confirmar reservación", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        protected override async Task<int> GuardarAsync()
        {
            await ReservacionServicio.ConfirmarAsync(idReservacion, (int)lstMetodo.Valor!, numMonto.Valor, txtReferencia.Text);
            return idReservacion;
        }
    }
}
