using System.Threading.Tasks;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Forms
{
    /// <summary>Alta y edición de Categoría, Tipo de evento, Método de pago o Puesto.</summary>
    public class FrmCatalogoSimpleEditar : FrmEditarBase
    {
        private readonly CatalogoRepositorio repositorio;
        private readonly CampoTexto txtNombre;
        private readonly CampoTexto? txtDescripcion;

        public FrmCatalogoSimpleEditar(CatalogoRepositorio repositorio, string singular, bool conDescripcion, int? id)
            : base(singular, id, femenino: singular.EndsWith("a"))
        {
            this.repositorio = repositorio;
            var datos = AgregarPestana("Datos");
            // Máximo 40 cabe en todas las tablas (Puesto y MetodoPago); las demás aceptan 60.
            txtNombre = AgregarCampo(datos, "Nombre", 0, 0, obligatorio: true, maximo: 40, columnas: 2);
            if (conDescripcion) txtDescripcion = AgregarCampo(datos, "Descripción", 0, 1, maximo: 200, columnas: 2);
            Dimensionar(conDescripcion ? 2 : 1);
        }

        protected override async Task CargarAsync()
        {
            if (Id == null) return;
            var c = await repositorio.ObtenerPorIdAsync(Id.Value);
            txtNombre.Text = c.Nombre;
            if (txtDescripcion != null) txtDescripcion.Text = c.Descripcion ?? "";
        }

        protected override Task<int> GuardarAsync() => repositorio.GuardarAsync(new CatalogoSimple
        {
            Id = Id ?? 0,
            Nombre = txtNombre.Text,
            Descripcion = txtDescripcion?.Text,
        });
    }
}
