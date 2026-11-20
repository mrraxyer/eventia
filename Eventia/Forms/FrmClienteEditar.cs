using System.Drawing;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>Alta y edición de clientes. En edición agrega la pestaña Historial.</summary>
    public class FrmClienteEditar : FrmEditarBase
    {
        private readonly CampoTexto txtNombre, txtApellidos, txtTelefono, txtCorreo, txtRfc, txtDireccion;
        private readonly DataGridView? gridHistorial;
        private readonly Label? lblTotalGastado;

        public FrmClienteEditar(int? idCliente) : base("cliente", idCliente)
        {
            var datos = AgregarPestana("Datos");
            // Los máximos son los de la tabla Cliente.
            txtNombre    = AgregarCampo(datos, "Nombre", 0, 0, obligatorio: true, maximo: 60);
            txtApellidos = AgregarCampo(datos, "Apellidos", 1, 0, obligatorio: true, maximo: 80);
            txtTelefono  = AgregarCampo(datos, "Teléfono", 0, 1, obligatorio: true, maximo: 10);
            txtCorreo    = AgregarCampo(datos, "Correo", 1, 1, maximo: 100);
            txtRfc       = AgregarCampo(datos, "RFC", 0, 2, maximo: 13);
            txtDireccion = AgregarCampo(datos, "Dirección", 0, 3, maximo: 250, columnas: 2);
            txtTelefono.Placeholder = "10 dígitos";
            txtRfc.Placeholder = "Solo si pide factura";

            if (Modo == ModoEdicion.Edicion)
            {
                var historial = AgregarPestana("Historial");
                historial.Padding = new Padding(24, 12, 24, 0);

                lblTotalGastado = new Label { Dock = DockStyle.Top, Height = 44, Font = Tema.Subtitulo, Text = "Total gastado: …" };
                gridHistorial = new DataGridView { Dock = DockStyle.Fill, ReadOnly = true, AllowUserToAddRows = false, AllowUserToDeleteRows = false };
                EstiloGrid.Aplicar(gridHistorial);
                var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(12, 4, 12, 12) };
                tarjeta.Controls.Add(gridHistorial);
                historial.Controls.Add(tarjeta);
                historial.Controls.Add(lblTotalGastado);
            }
            Dimensionar(4);
        }

        protected override async Task CargarAsync()
        {
            if (Id == null) return; // alta: no hay listas que llenar
            int id = Id.Value;
            var cliente = await ClienteRepositorio.ObtenerPorIdAsync(id);
            txtNombre.Text = cliente.Nombre;
            txtApellidos.Text = cliente.Apellidos;
            txtTelefono.Text = cliente.Telefono;
            txtCorreo.Text = cliente.Correo ?? "";
            txtRfc.Text = cliente.Rfc ?? "";
            txtDireccion.Text = cliente.Direccion ?? "";
            lblTotalGastado!.Text = $"Total gastado: {cliente.TotalGastado:C}   ·   Cliente {await ClienteRepositorio.ClasificacionAsync(id)}";

            gridHistorial!.DataSource = await ClienteRepositorio.HistorialAsync(id);
            var c = gridHistorial.Columns;
            c["folio"].HeaderText = "Folio";
            c["tipo_evento"].HeaderText = "Evento";
            c["fecha_evento"].HeaderText = "Fecha";
            c["fecha_evento"].DefaultCellStyle.Format = "dd/MM/yyyy";
            c["estado"].HeaderText = "Estado";
            foreach (var col in new[] { "total", "saldo" })
            {
                c[col].DefaultCellStyle.Format = "C";
                c[col].DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleRight;
            }
            c["total"].HeaderText = "Total";
            c["saldo"].HeaderText = "Saldo";

            // El diálogo es angosto: relleno compacto, columnas a la medida y Evento toma lo que sobra.
            var compacto = new Padding(6, 0, 6, 0);
            gridHistorial.DefaultCellStyle.Padding = gridHistorial.ColumnHeadersDefaultCellStyle.Padding = compacto;
            foreach (DataGridViewColumn col in c)
                col.AutoSizeMode = col.Name == "tipo_evento" ? DataGridViewAutoSizeColumnMode.Fill : DataGridViewAutoSizeColumnMode.AllCells;
        }

        // Las mismas reglas que usp_ClienteGuardar; aquí solo para avisar antes de ir a la base.
        protected override void Validar()
        {
            string tel = txtTelefono.Text.Trim();
            if (tel.Length > 0 && !Regex.IsMatch(tel, @"^\d{10}$"))
                MarcarError(txtTelefono, "Escribe 10 dígitos, sin espacios ni guiones.");

            string correo = txtCorreo.Text.Trim();
            if (correo.Length > 0 && !Regex.IsMatch(correo, @"^[^@\s]+@[^@\s]+\.[^@\s]+$"))
                MarcarError(txtCorreo, "Revisa el correo; ejemplo: nombre@correo.com");

            int rfc = txtRfc.Text.Trim().Length;
            if (rfc > 0 && rfc != 12 && rfc != 13)
                MarcarError(txtRfc, "El RFC tiene 12 o 13 caracteres.");
        }

        protected override Task<int> GuardarAsync() => ClienteRepositorio.GuardarAsync(new Cliente
        {
            IdCliente = Id ?? 0,
            Nombre = txtNombre.Text,
            Apellidos = txtApellidos.Text,
            Telefono = txtTelefono.Text,
            Correo = txtCorreo.Text,
            Rfc = txtRfc.Text,
            Direccion = txtDireccion.Text,
        });
    }
}
