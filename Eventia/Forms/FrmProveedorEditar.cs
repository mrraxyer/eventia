using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Forms
{
    /// <summary>Alta y edición de proveedores.</summary>
    public class FrmProveedorEditar : FrmEditarBase
    {
        private readonly CampoTexto txtRazon, txtRfc, txtContacto, txtTelefono, txtCorreo;

        public FrmProveedorEditar(int? id) : base("proveedor", id)
        {
            var datos = AgregarPestana("Datos");
            txtRazon = AgregarCampo(datos, "Razón social", 0, 0, obligatorio: true, maximo: 120, columnas: 2);
            txtRfc = AgregarCampo(datos, "RFC", 0, 1, obligatorio: true, maximo: 13);
            txtTelefono = AgregarCampo(datos, "Teléfono", 1, 1, obligatorio: true, maximo: 10);
            txtContacto = AgregarCampo(datos, "Contacto", 0, 2, maximo: 100);
            txtCorreo = AgregarCampo(datos, "Correo", 1, 2, maximo: 100);
            txtTelefono.Placeholder = "10 dígitos";
            Dimensionar(3);
        }

        protected override async Task CargarAsync()
        {
            if (Id == null) return;
            var p = await ProveedorRepositorio.ObtenerPorIdAsync(Id.Value);
            txtRazon.Text = p.RazonSocial;
            txtRfc.Text = p.Rfc;
            txtContacto.Text = p.Contacto ?? "";
            txtTelefono.Text = p.Telefono;
            txtCorreo.Text = p.Correo ?? "";
        }

        // Las mismas reglas que usp_ProveedorGuardar; aquí solo para avisar antes de ir a la base.
        protected override void Validar()
        {
            int rfc = txtRfc.Text.Trim().Length;
            if (rfc > 0 && rfc != 12 && rfc != 13) MarcarError(txtRfc, "El RFC tiene 12 o 13 caracteres.");
            string tel = txtTelefono.Text.Trim();
            if (tel.Length > 0 && !Regex.IsMatch(tel, @"^\d{10}$")) MarcarError(txtTelefono, "Escribe 10 dígitos, sin espacios ni guiones.");
            string correo = txtCorreo.Text.Trim();
            if (correo.Length > 0 && !Regex.IsMatch(correo, @"^[^@\s]+@[^@\s]+\.[^@\s]+$")) MarcarError(txtCorreo, "Revisa el correo; ejemplo: nombre@correo.com");
        }

        protected override Task<int> GuardarAsync() => ProveedorRepositorio.GuardarAsync(new Proveedor
        {
            IdProveedor = Id ?? 0,
            RazonSocial = txtRazon.Text,
            Rfc = txtRfc.Text,
            Contacto = txtContacto.Text,
            Telefono = txtTelefono.Text,
            Correo = txtCorreo.Text,
        });
    }
}
