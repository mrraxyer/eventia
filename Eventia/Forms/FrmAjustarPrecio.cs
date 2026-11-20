using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;

namespace Eventia.Forms
{
    /// <summary>
    /// Cambio del precio de renta (Gerente o Administrador). usp_AjustarPrecioArticulo valida el rol y
    /// tr_Articulo_AuditarPrecio deja el precio anterior y el nuevo en Auditoria.
    /// </summary>
    public class FrmAjustarPrecio : FrmEditarBase
    {
        private readonly int idArticulo;
        private readonly decimal precioActual;
        private readonly CampoNumero numActual, numNuevo;

        public FrmAjustarPrecio(int idArticulo, string nombre, decimal precioActual) : base("precio", idArticulo)
        {
            this.idArticulo = idArticulo;
            this.precioActual = precioActual;
            Titulo = "Ajustar precio: " + nombre;

            var datos = AgregarPestana("Precio");
            numActual = AgregarNumero(datos, "Precio actual ($)", 0, 0, 2, 0, 999999);
            numNuevo = AgregarNumero(datos, "Precio nuevo ($) *", 1, 0, 2, 0, 999999);
            numActual.Valor = numNuevo.Valor = precioActual;
            numActual.Enabled = false;
            BtnGuardar.Text = "Ajustar";
            Dimensionar(1);
        }

        protected override void Validar()
        {
            if (numNuevo.Valor <= 0) MarcarError(numNuevo, "El precio debe ser mayor que cero.");
            else if (numNuevo.Valor == precioActual) MarcarError(numNuevo, "Escribe un precio distinto al actual.");
        }

        // Regla 9: operación crítica. Las reservaciones ya hechas conservan su precio.
        protected override bool Confirmar() => MessageBox.Show(this,
            $"¿Cambiar el precio de renta de {precioActual:C} a {numNuevo.Valor:C}?\n" +
            "Aplica a reservaciones nuevas y queda registrado en auditoría.",
            "Ajustar precio", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        protected override async Task<int> GuardarAsync()
        {
            await ArticuloRepositorio.AjustarPrecioAsync(idArticulo, numNuevo.Valor);
            return idArticulo;
        }
    }
}
