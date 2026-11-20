using System.Data;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Data;
using Eventia.Forms;

namespace Eventia.Modulos
{
    /// <summary>Sección Clientes. Todo el comportamiento viene de UcCatalogo.</summary>
    public class UcClientes : UcCatalogo
    {
        public UcClientes() : base("Clientes", "al cliente") { }

        protected override string ColumnaId => "id_cliente";
        protected override string ColumnaNombre => "cliente";

        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) =>
            ClienteRepositorio.ListarAsync(filtro, soloActivos);

        protected override FrmEditarBase CrearEditor(int? id) => new FrmClienteEditar(id);

        protected override Task CambiarActivoAsync(int id, bool activo) =>
            ClienteRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["cliente"].HeaderText = "Cliente";
            Grid.Columns["cliente"].FillWeight = 160;
            Grid.Columns["telefono"].HeaderText = "Teléfono";
            Grid.Columns["correo"].HeaderText = "Correo";
            Grid.Columns["correo"].FillWeight = 140;
            Grid.Columns["rfc"].HeaderText = "RFC";
        }
    }
}
