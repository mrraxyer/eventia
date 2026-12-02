using System.Data;
using System.Linq;
using System.Threading.Tasks;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Forms
{
    /// <summary>Alta y edición de servicios (DJ, meseros, montaje).</summary>
    public class FrmServicioEditar : FrmEditarBase
    {
        private readonly CampoTexto txtNombre, txtDescripcion;
        private readonly CampoLista lstPuesto, lstUnidad;
        private readonly CampoNumero numPrecio;

        public FrmServicioEditar(int? id) : base("servicio", id)
        {
            var datos = AgregarPestana("Datos");
            txtNombre = AgregarCampo(datos, "Nombre", 0, 0, obligatorio: true, maximo: 60);
            lstPuesto = AgregarLista(datos, "Puesto que lo presta", 1, 0);
            lstUnidad = AgregarLista(datos, "Se cobra por", 0, 1, obligatorio: true);
            numPrecio = AgregarNumero(datos, "Precio ($)", 1, 1, decimales: 2, minimo: 0, maximo: 999999);
            txtDescripcion = AgregarCampo(datos, "Descripción", 0, 2, maximo: 400, columnas: 2);
            Dimensionar(3);
        }

        protected override async Task CargarAsync()
        {
            var unidades = new DataTable();
            unidades.Columns.Add("unidad");
            foreach (var u in ServicioRepositorio.Unidades) unidades.Rows.Add(u);
            lstUnidad.Cargar(unidades, "unidad", "unidad");

            var puestos = await CatalogoRepositorio.Puestos.ListarAsync(null, soloActivos: false);
            Servicio? s = Id == null ? null : await ServicioRepositorio.ObtenerPorIdAsync(Id.Value);
            // Puestos activos y, si el servicio ya tenía uno inactivo, también ese para no perderlo.
            foreach (var f in puestos.Rows.Cast<DataRow>().Where(f => !(bool)f["activo"] && (int)f["id_puesto"] != s?.IdPuesto).ToList())
                puestos.Rows.Remove(f);
            lstPuesto.Cargar(puestos, "nombre", "id_puesto", opcionVacia: "(Sin personal propio)");

            if (s == null)
            {
                lstUnidad.Valor = "evento";
                return;
            }
            txtNombre.Text = s.Nombre;
            txtDescripcion.Text = s.Descripcion ?? "";
            lstPuesto.Valor = s.IdPuesto;
            lstUnidad.Valor = s.Unidad;
            numPrecio.Valor = s.Precio;
        }

        protected override void Validar()
        {
            if (numPrecio.Valor <= 0) MarcarError(numPrecio, "El precio debe ser mayor que cero.");
        }

        protected override Task<int> GuardarAsync() => ServicioRepositorio.GuardarAsync(new Servicio
        {
            IdServicio = Id ?? 0,
            IdPuesto = lstPuesto.Valor as int?,
            Nombre = txtNombre.Text,
            Descripcion = txtDescripcion.Text,
            Unidad = (string)lstUnidad.Valor!,
            Precio = numPrecio.Valor,
        });
    }
}
