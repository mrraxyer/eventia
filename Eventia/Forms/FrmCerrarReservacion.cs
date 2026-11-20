using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Cierre de una reservación Recolectada: los cargos de la recolección se descuentan del depósito; lo que sobre
    /// se devuelve y lo que falte se cobra (usp_CerrarReservacion). Aquí solo se muestra la cuenta antes de aceptar.
    /// </summary>
    public class FrmCerrarReservacion : FrmEditarBase
    {
        private readonly ReservacionDetalle r;
        private readonly CampoLista lstMetodo;
        private readonly CampoTexto txtReferencia;
        private readonly decimal devolucion, cobro;

        public FrmCerrarReservacion(ReservacionDetalle reservacion) : base("cierre", null)
        {
            r = reservacion;
            devolucion = Math.Max(0, r.DepositoPagado - r.Cargos);
            cobro = Math.Max(0, r.Cargos - r.DepositoPagado);
            Titulo = $"Cerrar {r.Folio}";
            var datos = AgregarPestana("Cierre");
            datos.Controls.Add(new Label
            {
                Text = $"Cargos de recolección {r.Cargos:C}   −   depósito {r.DepositoPagado:C}",
                AutoSize = true, ForeColor = Tema.Gris, Location = new Point(Celda(0, 0).X - 2, 8),
            });
            datos.Controls.Add(new Label
            {
                Text = cobro > 0 ? $"Cobrar al cliente: {cobro:C}" : $"Devolver al cliente: {devolucion:C}",
                AutoSize = true, Font = Tema.Encabezado, ForeColor = cobro > 0 ? Tema.Error : Tema.Tinta,
                Location = new Point(Celda(0, 0).X - 2, 34),
            });
            lstMetodo = AgregarLista(datos, cobro > 0 ? "Método con que paga" : "Método de la devolución", 0, 1, obligatorio: true);
            txtReferencia = AgregarCampo(datos, "Referencia", 1, 1, maximo: 60);
            BtnGuardar.Text = "Cerrar";
            Dimensionar(2);
        }

        protected override async Task CargarAsync() =>
            lstMetodo.Cargar(await CatalogoRepositorio.MetodosPago.ListarAsync(null, soloActivos: true), "nombre", "id_metodo_pago");

        protected override bool Confirmar() => MessageBox.Show(this,
            (cobro > 0 ? $"Se cobrarán {cobro:C} al cliente" : $"Se devolverán {devolucion:C} al cliente") +
            " y la reservación quedará Cerrada. ¿Continuar?",
            "Cerrar reservación", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        protected override async Task<int> GuardarAsync()
        {
            await ReservacionServicio.CerrarAsync(r.IdReservacion, (int)lstMetodo.Valor!, txtReferencia.Text);
            return r.IdReservacion;
        }
    }
}
