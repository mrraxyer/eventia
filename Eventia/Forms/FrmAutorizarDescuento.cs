using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Un Gerente o Administrador escribe su usuario y contraseña para autorizar un descuento mayor al permitido.
    /// IdGuardado queda con su id_usuario (usp_AutorizarDescuento); la reservación lo guarda en id_usuario_autoriza.
    /// </summary>
    public class FrmAutorizarDescuento : FrmEditarBase
    {
        private readonly CampoTexto txtUsuario, txtContrasena;

        public FrmAutorizarDescuento(decimal descuento, decimal limite) : base("autorización", null, femenino: true)
        {
            Titulo = "Autorizar descuento";
            var datos = AgregarPestana("Gerente");
            var explicacion = new Label
            {
                Text = $"Un descuento de {descuento:0.##} % pasa el {limite:0.##} % permitido sin autorización.\nPide a un gerente que escriba su usuario y contraseña.",
                AutoSize = true,
                ForeColor = Tema.Gris,
                Location = new Point(Celda(0, 0).X - 2, 8),
            };
            datos.Controls.Add(explicacion);
            txtUsuario = AgregarCampo(datos, "Usuario del gerente", 0, 1, obligatorio: true, maximo: 30);
            txtContrasena = AgregarCampo(datos, "Contraseña", 1, 1, obligatorio: true, maximo: 128);
            txtUsuario.Icono = Recursos.Imagen("usuario.png");
            txtContrasena.Icono = Recursos.Imagen("candado.png");
            txtContrasena.EsContrasena = true;
            BtnGuardar.Text = "Autorizar";
            Dimensionar(2);
        }

        protected override Task<int> GuardarAsync() =>
            ReservacionServicio.AutorizarDescuentoAsync(txtUsuario.Text.Trim(), txtContrasena.Text);
    }
}
