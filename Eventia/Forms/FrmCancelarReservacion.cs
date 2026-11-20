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
    /// Cancelación (Gerente o Administrador, antes de entregar). Muestra el reembolso que calcula
    /// fn_ReembolsoCancelacion antes de aceptar; usp_CancelarReservacion lo vuelve a calcular y lo registra.
    /// </summary>
    public class FrmCancelarReservacion : FrmEditarBase
    {
        private readonly int idReservacion;
        private readonly string folio;
        private readonly Label lblCalculo = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private readonly Label lblDevolver = new Label { AutoSize = true, Font = Tema.Encabezado };
        private readonly CampoLista lstMetodo;
        private readonly CampoTexto txtMotivo;
        private ReembolsoCancelacion? calculo;

        public FrmCancelarReservacion(int idReservacion, string folio) : base("cancelación", null, femenino: true)
        {
            this.idReservacion = idReservacion;
            this.folio = folio;
            Titulo = $"Cancelar {folio}";
            var datos = AgregarPestana("Cancelación");
            lblCalculo.Location = new Point(Celda(0, 0).X - 2, 8);
            lblDevolver.Location = new Point(Celda(0, 0).X - 2, 50);
            datos.Controls.AddRange(new Control[] { lblCalculo, lblDevolver });
            lstMetodo = AgregarLista(datos, "Cómo se devuelve", 0, 1);
            txtMotivo = AgregarCampo(datos, "Motivo", 1, 1, obligatorio: true, maximo: 250);
            BtnGuardar.Text = "Cancelar reservación";
            BtnGuardar.Width = 200;
            BtnCancelar.Text = "Volver";
            Dimensionar(2);
        }

        private decimal TotalDevolver => calculo == null ? 0 : calculo.Reembolso + calculo.Deposito;

        protected override async Task CargarAsync()
        {
            calculo = await ReservacionServicio.CalcularReembolsoAsync(idReservacion);
            lblCalculo.Text = $"Faltan {calculo.DiasParaEvento} días para el evento: se devuelve el {calculo.Porcentaje} % de lo pagado ({calculo.Pagado:C})\n" +
                              $"más el depósito en garantía ({calculo.Deposito:C}).";
            lblDevolver.Text = $"Reembolso total: {TotalDevolver:C}";
            lstMetodo.Cargar(await CatalogoRepositorio.MetodosPago.ListarAsync(null, soloActivos: true), "nombre", "id_metodo_pago");
            lstMetodo.Enabled = TotalDevolver > 0;
        }

        protected override void Validar()
        {
            if (TotalDevolver > 0 && lstMetodo.Valor == null) MarcarError(lstMetodo, "Elige cómo se devuelve el dinero.");
        }

        // Regla 9: operación crítica y sin vuelta atrás; el monto se ve en la pregunta.
        protected override bool Confirmar() => MessageBox.Show(this,
            $"¿Cancelar {folio}?\nSe devolverán {TotalDevolver:C} y se libera el inventario. No se puede deshacer.",
            "Cancelar reservación", MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        protected override async Task<int> GuardarAsync()
        {
            await ReservacionServicio.CancelarAsync(idReservacion, lstMetodo.Valor as int?, txtMotivo.Text);
            return idReservacion;
        }
    }
}
