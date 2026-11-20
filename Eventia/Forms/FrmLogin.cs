using System;
using System.Windows.Forms;
using Eventia.Data;
using Eventia.Utils;

namespace Eventia.Forms
{
    public partial class FrmLogin : Form
    {
        public FrmLogin()
        {
            InitializeComponent();
            AplicarTema();
            VentanaOscura.Aplicar(this);
        }

        private void AplicarTema()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;

            panelIzquierdo.BackColor = Tema.Lima;
            lblLema.Font = Tema.Encabezado;
            lblDescripcion.Font = Tema.Texto;

            panelLogo.ColorRelleno = Tema.Lima;
            lblMarca.Font = Tema.Titulo;
            lblTitulo.Font = Tema.Subtitulo;
            foreach (var gris in new[] { lblInstruccion, lblUsuario, lblContrasena, lblPie })
                gris.ForeColor = Tema.Gris;

            // Si falta alguna imagen, su espacio queda vacío.
            picIlustracion.Image = Recursos.Imagen("ilustracion_login.png");
            picLogo.Image = Recursos.Imagen("logo.png");
            txtUsuario.Icono = Recursos.Imagen("usuario.png");
            txtContrasena.Icono = Recursos.Imagen("candado.png");
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            txtUsuario.CajaTexto.Focus();
        }

        // AcceptButton = btnEntrar: Enter en la contraseña (o en el usuario) también llega aquí.
        private async void btnEntrar_Click(object sender, EventArgs e)
        {
            if (!btnEntrar.Enabled) return;

            string usuario = txtUsuario.Text.Trim();
            string contrasena = txtContrasena.Text;
            if (usuario.Length == 0) { Avisar("Escribe tu usuario.", txtUsuario); return; }
            if (contrasena.Length == 0) { Avisar("Escribe tu contraseña.", txtContrasena); return; }

            btnEntrar.Enabled = false;
            btnEntrar.Text = "Entrando…";
            try
            {
                await UsuarioRepositorio.IniciarSesionAsync(usuario, contrasena);
            }
            catch (Exception ex)
            {
                txtContrasena.Text = "";
                Avisar(ErrorSql.Mensaje(ex), txtContrasena);
                return;
            }
            finally
            {
                btnEntrar.Text = "Entrar";
                btnEntrar.Enabled = true;
            }

            AbrirPrincipal();
        }

        private void AbrirPrincipal()
        {
            var principal = new FrmPrincipal();
            principal.FormClosed += (_, _) =>
            {
                if (principal.CerroSesion)
                {
                    Limpiar();
                    Show();
                    Activate();
                }
                else
                {
                    Close(); // cerrar la ventana principal con la X termina la app
                }
            };
            principal.Show();
            Hide();
        }

        private void Limpiar()
        {
            Sesion.Cerrar();
            txtUsuario.Text = "";
            txtContrasena.Text = "";
            txtContrasena.EsContrasena = true; // vuelve a ocultar si se dejó visible con el ojo
            txtUsuario.CajaTexto.Focus();
        }

        private void Avisar(string mensaje, Controls.CampoTexto campo)
        {
            MessageBox.Show(this, mensaje, "Iniciar sesión", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            campo.CajaTexto.Focus();
        }
    }
}
