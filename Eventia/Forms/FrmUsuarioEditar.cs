using System.Data;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Alta y edición de usuarios (solo Administrador). En el alta se escribe la contraseña dos veces; en la edición
    /// no aparece: se cambia con "Restablecer contraseña". La contraseña nunca se lee de la base.
    /// </summary>
    public class FrmUsuarioEditar : FrmEditarBase
    {
        private readonly CampoLista lstEmpleado;
        private readonly CampoTexto txtUsuario;
        private readonly CampoTexto? txtContrasena, txtConfirmar;
        private readonly CheckedListBox lstRoles = new CheckedListBox { CheckOnClick = true, BorderStyle = BorderStyle.None, IntegralHeight = false };
        private readonly CampoMarco marcoRoles = new CampoMarco();
        private readonly Label lblErrorRoles = new Label { AutoSize = true, ForeColor = Tema.Error, Font = Tema.Pequeno };
        private DataTable? roles;

        public FrmUsuarioEditar(int? id) : base("usuario", id)
        {
            var datos = AgregarPestana("Datos");
            lstEmpleado = AgregarLista(datos, "Empleado", 0, 0, obligatorio: true);
            txtUsuario = AgregarCampo(datos, "Nombre de usuario", 1, 0, obligatorio: true, maximo: 30);
            txtUsuario.Placeholder = "minúsculas, sin espacios";
            int filaRoles = 1;
            if (Modo == ModoEdicion.Nuevo)
            {
                txtContrasena = AgregarCampo(datos, "Contraseña", 0, 1, obligatorio: true, maximo: 128);
                txtConfirmar = AgregarCampo(datos, "Confirmar contraseña", 1, 1, obligatorio: true, maximo: 128);
                txtContrasena.EsContrasena = txtConfirmar.EsContrasena = true;
                txtContrasena.Placeholder = "mínimo 8 caracteres";
                filaRoles = 2;
            }

            var celda = Celda(0, filaRoles, columnas: 2, filas: 2);
            datos.Controls.Add(new Label { Text = "Roles *", AutoSize = true, ForeColor = Tema.Gris, Location = new Point(celda.X - 2, celda.Y) });
            marcoRoles.Padding = new Padding(14, 10, 14, 10);
            marcoRoles.Bounds = new Rectangle(celda.X, celda.Y + 22, celda.Width, celda.Height - 30);
            lstRoles.Dock = DockStyle.Fill;
            lstRoles.Font = Tema.Texto;
            lstRoles.AccessibleName = "Roles";
            marcoRoles.Controls.Add(lstRoles);
            lblErrorRoles.Location = new Point(celda.X - 2, celda.Bottom - 4);
            datos.Controls.AddRange(new Control[] { marcoRoles, lblErrorRoles });
            RegistrarCampo(marcoRoles, lblErrorRoles);
            lstRoles.ItemCheck += (_, _) => { marcoRoles.Invalido = false; lblErrorRoles.Text = ""; };
            Dimensionar(filaRoles + 2);
        }

        protected override async Task CargarAsync()
        {
            roles = await UsuarioRepositorio.RolesAsync();
            foreach (DataRow r in roles.Rows) lstRoles.Items.Add($"{r["nombre"]}  ·  {r["descripcion"]}");
            lstEmpleado.Cargar(await UsuarioRepositorio.EmpleadosSinUsuarioAsync(Id), "empleado", "id_empleado");
            if (Id == null) return;

            var u = await UsuarioRepositorio.ObtenerPorIdAsync(Id.Value);
            lstEmpleado.Valor = u.IdEmpleado;
            txtUsuario.Text = u.NombreUsuario;
            for (int i = 0; i < roles.Rows.Count; i++)
                lstRoles.SetItemChecked(i, u.Roles.Contains((int)roles.Rows[i]["id_rol"]));
        }

        protected override void Validar()
        {
            string usuario = txtUsuario.Text.Trim().ToLowerInvariant();
            if (usuario.Length > 0 && (usuario.Length < 4 || usuario.Any(c => !(char.IsDigit(c) || (c >= 'a' && c <= 'z') || c == '.' || c == '_'))))
                MarcarError(txtUsuario, "De 4 a 30: letras sin acentos, números, punto o guion bajo.");
            if (txtContrasena != null && txtConfirmar != null)
            {
                if (txtContrasena.Text.Length > 0 && txtContrasena.Text.Length < 8) MarcarError(txtContrasena, "Mínimo 8 caracteres.");
                else if (txtConfirmar.Text.Length > 0 && txtConfirmar.Text != txtContrasena.Text) MarcarError(txtConfirmar, "No coincide con la contraseña.");
            }
            if (lstRoles.CheckedIndices.Count == 0) MarcarError(marcoRoles, "Marca al menos un rol.");
        }

        protected override Task<int> GuardarAsync() => UsuarioRepositorio.GuardarAsync(new Usuario
        {
            IdUsuario = Id ?? 0,
            IdEmpleado = (int)lstEmpleado.Valor!,
            NombreUsuario = txtUsuario.Text,
            Roles = lstRoles.CheckedIndices.Cast<int>().Select(i => (int)roles!.Rows[i]["id_rol"]).ToList(),
        }, txtContrasena?.Text);
    }

    /// <summary>Nueva contraseña para un usuario (la anterior no se muestra ni se necesita).</summary>
    public class FrmRestablecerContrasena : FrmEditarBase
    {
        private readonly int idUsuario;
        private readonly CampoTexto txtNueva, txtConfirmar;

        public FrmRestablecerContrasena(int idUsuario, string nombreUsuario) : base("contraseña", idUsuario)
        {
            this.idUsuario = idUsuario;
            Titulo = $"Restablecer contraseña de {nombreUsuario}";
            var datos = AgregarPestana("Contraseña");
            txtNueva = AgregarCampo(datos, "Contraseña nueva", 0, 0, obligatorio: true, maximo: 128);
            txtConfirmar = AgregarCampo(datos, "Confirmar", 1, 0, obligatorio: true, maximo: 128);
            txtNueva.EsContrasena = txtConfirmar.EsContrasena = true;
            txtNueva.Placeholder = "mínimo 8 caracteres";
            BtnGuardar.Text = "Restablecer";
            Dimensionar(1);
        }

        protected override void Validar()
        {
            if (txtNueva.Text.Length > 0 && txtNueva.Text.Length < 8) MarcarError(txtNueva, "Mínimo 8 caracteres.");
            else if (txtConfirmar.Text.Length > 0 && txtConfirmar.Text != txtNueva.Text) MarcarError(txtConfirmar, "No coincide.");
        }

        protected override async Task<int> GuardarAsync()
        {
            await UsuarioRepositorio.RestablecerContrasenaAsync(idUsuario, txtNueva.Text);
            MessageBox.Show(this, "Contraseña restablecida. Compártela con el usuario por un medio seguro.", Titulo,
                MessageBoxButtons.OK, MessageBoxIcon.Information);
            return idUsuario;
        }
    }
}
