using System.Data;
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
    /// Pago de una reservación. Solo ofrece los tipos que corresponden al estado (usp_RegistrarPago lo vuelve a
    /// validar): Pendiente → Anticipo (confirma); Confirmada → Liquidación o Depósito; Liquidada → Depósito.
    /// El monto sugerido es lo pendiente de ese tipo.
    /// </summary>
    public class FrmRegistrarPago : FrmEditarBase
    {
        private readonly ReservacionDetalle r;
        private readonly CampoLista lstTipo, lstMetodo;
        private readonly CampoNumero numMonto;
        private readonly CampoTexto txtReferencia;
        private decimal anticipoMinimo, saldo;

        public FrmRegistrarPago(ReservacionDetalle reservacion) : base("pago", null)
        {
            r = reservacion;
            Titulo = $"Pago de {r.Folio}";
            var datos = AgregarPestana("Pago");
            datos.Controls.Add(new Label
            {
                Text = $"{r.Cliente}  ·  {r.Estado}\nSaldo {r.Saldo:C}  ·  Depósito pendiente {r.DepositoPendiente:C}",
                AutoSize = true, ForeColor = Tema.Gris, Location = new Point(Celda(0, 0).X - 2, 8),
            });
            lstTipo = AgregarLista(datos, "Tipo de pago", 0, 1, obligatorio: true);
            lstMetodo = AgregarLista(datos, "Método de pago", 1, 1, obligatorio: true);
            numMonto = AgregarNumero(datos, "Monto ($) *", 0, 2, 2, 0, 9999999);
            txtReferencia = AgregarCampo(datos, "Referencia", 1, 2, maximo: 60);
            lstTipo.Lista.SelectedIndexChanged += (_, _) => SugerirMonto();
            Dimensionar(3);
        }

        protected override async Task CargarAsync()
        {
            var tipos = new DataTable();
            tipos.Columns.Add("texto");
            tipos.Columns.Add("valor");
            if (r.IdEstado == ReservacionServicio.Pendiente) tipos.Rows.Add("Anticipo (confirma la reservación)", "Anticipo");
            if (r.IdEstado == ReservacionServicio.Confirmada && r.Saldo > 0) tipos.Rows.Add("Liquidación del saldo", "Liquidacion");
            if ((r.IdEstado == ReservacionServicio.Confirmada || r.IdEstado == ReservacionServicio.Liquidada) && r.DepositoPendiente > 0)
                tipos.Rows.Add("Depósito en garantía", "Deposito");

            // Saldo al momento de abrir (otro usuario pudo cobrar desde que se cargó la lista).
            saldo = await ReservacionServicio.SaldoAsync(r.IdReservacion);
            if (r.IdEstado == ReservacionServicio.Pendiente)
                anticipoMinimo = System.Math.Round(r.Total * (await ReservacionServicio.ConfiguracionAsync()).AnticipoMinPct / 100, 2);
            lstMetodo.Cargar(await CatalogoRepositorio.MetodosPago.ListarAsync(null, soloActivos: true), "nombre", "id_metodo_pago");
            lstTipo.Cargar(tipos, "texto", "valor");
            if (tipos.Rows.Count > 0) lstTipo.Valor = tipos.Rows[0]["valor"];
            SugerirMonto();
        }

        private void SugerirMonto()
        {
            switch (lstTipo.Valor as string)
            {
                case "Anticipo": numMonto.Valor = anticipoMinimo; break;
                case "Liquidacion": numMonto.Valor = saldo; break;
                case "Deposito": numMonto.Valor = r.DepositoPendiente; break;
            }
        }

        protected override void Validar()
        {
            if (numMonto.Valor <= 0) MarcarError(numMonto, "Debe ser mayor que cero.");
            else if ((lstTipo.Valor as string) == "Liquidacion" && numMonto.Valor > saldo) MarcarError(numMonto, $"Máximo {saldo:C} (el saldo).");
            else if ((lstTipo.Valor as string) == "Deposito" && numMonto.Valor > r.DepositoPendiente) MarcarError(numMonto, $"Máximo {r.DepositoPendiente:C}.");
            else if ((lstTipo.Valor as string) == "Anticipo" && numMonto.Valor < anticipoMinimo) MarcarError(numMonto, $"Al menos {anticipoMinimo:C}.");
        }

        protected override async Task<int> GuardarAsync()
        {
            await ReservacionServicio.RegistrarPagoAsync(r.IdReservacion, (string)lstTipo.Valor!, (int)lstMetodo.Valor!, numMonto.Valor, txtReferencia.Text);
            return r.IdReservacion;
        }
    }
}
