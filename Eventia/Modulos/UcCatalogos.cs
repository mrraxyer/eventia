using System.Data;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>Sección Catálogos (Gerente y Administrador): una pestaña por catálogo, cada una con el patrón UcCatalogo.</summary>
    public class UcCatalogos : UcPestanas
    {
        public UcCatalogos() : base("Catálogos")
        {
            AgregarPestana("Categorías", () => new UcCatalogoSimple(CatalogoRepositorio.Categorias, "la categoría", "categoría", conDescripcion: true));
            AgregarPestana("Tipos de evento", () => new UcCatalogoSimple(CatalogoRepositorio.TiposEvento, "el tipo de evento", "tipo de evento"));
            AgregarPestana("Zonas de entrega", () => new UcZonasEntrega());
            AgregarPestana("Servicios", () => new UcServicios());
            AgregarPestana("Métodos de pago", () => new UcCatalogoSimple(CatalogoRepositorio.MetodosPago, "el método de pago", "método de pago"));
            AgregarPestana("Puestos", () => new UcCatalogoSimple(CatalogoRepositorio.Puestos, "el puesto", "puesto"));
        }
    }

    /// <summary>Lista de un catálogo de solo nombre (más descripción en Categorías).</summary>
    public class UcCatalogoSimple : UcCatalogo
    {
        private readonly CatalogoRepositorio repositorio;
        private readonly string singular;
        private readonly bool conDescripcion;

        public UcCatalogoSimple() : this(CatalogoRepositorio.Categorias, "el registro", "registro") { }

        public UcCatalogoSimple(CatalogoRepositorio repositorio, string entidad, string singular, bool conDescripcion = false)
            : base("", entidad)
        {
            this.repositorio = repositorio;
            this.singular = singular;
            this.conDescripcion = conDescripcion;
        }

        protected override string ColumnaId => repositorio.ColumnaId;
        protected override string ColumnaNombre => "nombre";

        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => repositorio.ListarAsync(filtro, soloActivos);

        protected override FrmEditarBase CrearEditor(int? id) => new FrmCatalogoSimpleEditar(repositorio, singular, conDescripcion, id);

        protected override Task CambiarActivoAsync(int id, bool activo) => repositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["nombre"].HeaderText = "Nombre";
            Grid.Columns["descripcion"].HeaderText = "Descripción";
            Grid.Columns["descripcion"].Visible = conDescripcion;
        }
    }

    public class UcZonasEntrega : UcCatalogo
    {
        public UcZonasEntrega() : base("", "la zona de entrega") { }

        protected override string ColumnaId => "id_zona_entrega";
        protected override string ColumnaNombre => "nombre";
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => ZonaEntregaRepositorio.ListarAsync(filtro, soloActivos);
        protected override FrmEditarBase CrearEditor(int? id) => new FrmZonaEntregaEditar(id);
        protected override Task CambiarActivoAsync(int id, bool activo) => ZonaEntregaRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["nombre"].HeaderText = "Zona";
            EstiloGrid.Dinero(Grid.Columns["costo_flete"], "Costo de flete");
        }
    }

    public class UcServicios : UcCatalogo
    {
        public UcServicios() : base("", "el servicio") { }

        protected override string ColumnaId => "id_servicio";
        protected override string ColumnaNombre => "nombre";
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => ServicioRepositorio.ListarAsync(filtro, soloActivos);
        protected override FrmEditarBase CrearEditor(int? id) => new FrmServicioEditar(id);
        protected override Task CambiarActivoAsync(int id, bool activo) => ServicioRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["nombre"].HeaderText = "Servicio";
            Grid.Columns["nombre"].FillWeight = 160;
            Grid.Columns["puesto"].HeaderText = "Puesto";
            Grid.Columns["unidad"].HeaderText = "Unidad";
            EstiloGrid.Dinero(Grid.Columns["precio"], "Precio");
        }
    }
}
