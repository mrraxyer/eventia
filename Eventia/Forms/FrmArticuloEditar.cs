using System.Data;
using System.Linq;
using System.Threading.Tasks;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Forms
{
    /// <summary>
    /// Alta y edición de artículos. En edición, el precio de renta y la existencia total quedan fijos:
    /// el precio cambia con "Ajustar precio" (auditado) y la existencia con compras recibidas.
    /// </summary>
    public class FrmArticuloEditar : FrmEditarBase
    {
        private readonly CampoTexto txtSku, txtNombre, txtDescripcion;
        private readonly CampoLista lstCategoria;
        private readonly CampoNumero numPrecio, numCosto, numExistencia, numMantenimiento;

        public FrmArticuloEditar(int? id) : base("artículo", id)
        {
            bool alta = Modo == ModoEdicion.Nuevo;
            var datos = AgregarPestana("Datos");
            txtSku = AgregarCampo(datos, "SKU", 0, 0, obligatorio: true, maximo: 20);
            lstCategoria = AgregarLista(datos, "Categoría", 1, 0, obligatorio: true);
            txtNombre = AgregarCampo(datos, "Nombre", 0, 1, obligatorio: true, maximo: 100, columnas: 2);
            numPrecio = AgregarNumero(datos, alta ? "Precio de renta ($) *" : "Precio de renta (cambia con Ajustar precio)", 0, 2, 2, 0, 999999);
            numCosto = AgregarNumero(datos, "Costo de reposición ($) *", 1, 2, 2, 0, 999999);
            numExistencia = AgregarNumero(datos, alta ? "Existencia inicial" : "Existencia (crece con compras)", 0, 3, 0, 0, 1000000);
            numMantenimiento = AgregarNumero(datos, "En mantenimiento", 1, 3, 0, 0, 1000000);
            txtDescripcion = AgregarCampo(datos, "Descripción", 0, 4, maximo: 250, columnas: 2);
            numPrecio.Enabled = numExistencia.Enabled = alta;
            Dimensionar(5);
        }

        protected override async Task CargarAsync()
        {
            var categorias = await CatalogoRepositorio.Categorias.ListarAsync(null, soloActivos: false);
            Articulo? a = Id == null ? null : await ArticuloRepositorio.ObtenerPorIdAsync(Id.Value);
            foreach (var f in categorias.Rows.Cast<DataRow>().Where(f => !(bool)f["activo"] && (int)f["id_categoria"] != a?.IdCategoria).ToList())
                categorias.Rows.Remove(f);
            lstCategoria.Cargar(categorias, "nombre", "id_categoria");
            if (a == null) return;

            txtSku.Text = a.Sku;
            txtNombre.Text = a.Nombre;
            txtDescripcion.Text = a.Descripcion ?? "";
            lstCategoria.Valor = a.IdCategoria;
            numPrecio.Valor = a.PrecioRenta;
            numCosto.Valor = a.CostoReposicion;
            numExistencia.Valor = a.ExistenciaTotal;
            numMantenimiento.Valor = a.ExistenciaMantenimiento;
        }

        protected override void Validar()
        {
            if (numPrecio.Enabled && numPrecio.Valor <= 0) MarcarError(numPrecio, "El precio debe ser mayor que cero.");
            if (numCosto.Valor <= 0) MarcarError(numCosto, "El costo debe ser mayor que cero.");
            if (numMantenimiento.Valor > numExistencia.Valor)
                MarcarError(numMantenimiento, "No puede ser mayor que la existencia.");
        }

        protected override Task<int> GuardarAsync() => ArticuloRepositorio.GuardarAsync(new Articulo
        {
            IdArticulo = Id ?? 0,
            IdCategoria = (int)lstCategoria.Valor!,
            Sku = txtSku.Text,
            Nombre = txtNombre.Text,
            Descripcion = txtDescripcion.Text,
            PrecioRenta = numPrecio.Valor,
            CostoReposicion = numCosto.Valor,
            ExistenciaTotal = (int)numExistencia.Valor,
            ExistenciaMantenimiento = (int)numMantenimiento.Valor,
        });
    }
}
