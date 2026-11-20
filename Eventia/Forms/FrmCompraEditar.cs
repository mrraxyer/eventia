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
    /// Nueva compra (proveedor + detalle) o consulta de una existente. Al guardar, usp_RegistrarCompra
    /// recibe el detalle como tipo tabla y hace todo en una transacción. El total que se ve aquí es solo
    /// informativo: el que vale lo calcula el SP.
    /// </summary>
    public class FrmCompraEditar : FrmEditarBase
    {
        private readonly CampoLista lstProveedor;
        private readonly CheckBox chkRecibida = new CheckBox { Text = "Ya llegó: sumar existencias al guardar", AutoSize = true };
        private readonly Label lblInfo = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private readonly EditorDetalle detalle = new EditorDetalle("Costo", precioEditable: true);
        private readonly Label lblTotal = new Label { AutoSize = true, Font = Tema.Subtitulo };

        public FrmCompraEditar(int? id) : base("compra", id, femenino: true)
        {
            var datos = AgregarPestana("Datos");
            lstProveedor = AgregarLista(datos, "Proveedor", 0, 0, obligatorio: true);

            var derecha = Celda(1, 0);
            chkRecibida.Location = new Point(derecha.X, derecha.Y + 32);
            lblInfo.Location = new Point(derecha.X, derecha.Y + 22);
            detalle.Bounds = Celda(0, 1, columnas: 2, filas: 4);
            var pie = Celda(0, 5, columnas: 2);
            lblTotal.Location = new Point(pie.X - 2, pie.Y - 8);
            datos.Controls.AddRange(new Control[] { chkRecibida, lblInfo, detalle, lblTotal });
            RegistrarCampo(detalle.Articulo, detalle.ErrorArticulo);

            detalle.Cambio += (_, _) => lblTotal.Text = "Total: " + detalle.Total.ToString("C");
            lstProveedor.Lista.SelectedIndexChanged += async (_, _) => await CargarArticulosAsync();
            lblTotal.Text = "Total: " + 0m.ToString("C");
            Dimensionar(6);
        }

        protected override async Task CargarAsync()
        {
            if (Id == null)
            {
                lstProveedor.Cargar(await ProveedorRepositorio.ListarAsync(null, soloActivos: true), "razon_social", "id_proveedor");
                return;
            }

            // Consulta: una compra registrada no se edita; se recibe o se cancela desde la lista.
            var compra = await CompraServicio.ObtenerPorIdAsync(Id.Value);
            Titulo = $"Compra {compra.Folio}";
            var proveedor = new System.Data.DataTable();
            proveedor.Columns.Add("id_proveedor", typeof(int));
            proveedor.Columns.Add("razon_social");
            proveedor.Rows.Add(compra.IdProveedor, compra.Proveedor);
            lstProveedor.Cargar(proveedor, "razon_social", "id_proveedor");
            lstProveedor.Valor = compra.IdProveedor;

            chkRecibida.Visible = false;
            lblInfo.Text = $"{compra.Estado} · {compra.FechaCompra:dd/MM/yyyy HH:mm}\nRegistró: {compra.Registro}";
            detalle.CargarLineas(await CompraServicio.DetalleAsync(Id.Value), "costo_unitario");
            detalle.SoloLectura();
            lblTotal.Text = "Total: " + compra.Total.ToString("C");
            SoloLectura();
        }

        // Costos sugeridos según el proveedor elegido (ProveedorArticulo o costo de reposición).
        private async Task CargarArticulosAsync()
        {
            if (Id != null || !(lstProveedor.Valor is int idProveedor)) return;
            try
            {
                detalle.CargarCatalogo(await CompraServicio.ArticulosParaAsync(idProveedor), "articulo", "costo_sugerido");
            }
            catch (System.Exception ex)
            {
                MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        protected override void Validar()
        {
            if (detalle.Lineas.Rows.Count == 0) MarcarError(detalle.Articulo, "Agrega al menos un artículo a la compra.");
        }

        protected override bool Confirmar() => !chkRecibida.Checked || MessageBox.Show(this,
            "La compra se guardará como Recibida y sus artículos se sumarán a las existencias.\n¿Continuar?",
            "Registrar compra", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;

        protected override Task<int> GuardarAsync() =>
            CompraServicio.RegistrarAsync((int)lstProveedor.Valor!, detalle.ParaTipoTabla(conPrecio: true), chkRecibida.Checked);
    }
}
