using System.Data;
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
    /// Paquete con su contenido (PaqueteArticulo). Muestra lo que costarían los artículos por separado
    /// y avisa si el paquete no sale más barato. Se guarda todo en una transacción (usp_PaqueteGuardar).
    /// </summary>
    public class FrmPaqueteEditar : FrmEditarBase
    {
        private readonly CampoTexto txtNombre, txtDescripcion;
        private readonly CampoLista lstTipoEvento;
        private readonly CampoNumero numPrecio;
        private readonly EditorDetalle detalle = new EditorDetalle("Renta", precioEditable: false);
        private readonly Label lblComparacion = new Label { AutoSize = true, Font = Tema.TextoMedio };
        private readonly Label lblAviso = new Label { AutoSize = true, ForeColor = Tema.Error };

        public FrmPaqueteEditar(int? id) : base("paquete", id)
        {
            var datos = AgregarPestana("Datos");
            txtNombre = AgregarCampo(datos, "Nombre", 0, 0, obligatorio: true, maximo: 80);
            lstTipoEvento = AgregarLista(datos, "Tipo de evento", 1, 0);
            numPrecio = AgregarNumero(datos, "Precio del paquete ($) *", 0, 1, 2, 0, 999999);
            txtDescripcion = AgregarCampo(datos, "Descripción", 1, 1, maximo: 250);

            var celda = Celda(0, 2, columnas: 2, filas: 4);
            detalle.Bounds = celda;
            var comparacion = Celda(0, 6, columnas: 2);
            lblComparacion.Location = new System.Drawing.Point(comparacion.X - 2, comparacion.Y - 8);
            lblAviso.Location = new System.Drawing.Point(comparacion.X - 2, comparacion.Y + 16);
            datos.Controls.AddRange(new Control[] { detalle, lblComparacion, lblAviso });
            RegistrarCampo(detalle.Articulo, detalle.ErrorArticulo);

            detalle.Cambio += (_, _) => Comparar();
            numPrecio.Numero.ValueChanged += (_, _) => Comparar();
            Dimensionar(7);
            Comparar();
        }

        protected override async Task CargarAsync()
        {
            var tipos = await CatalogoRepositorio.TiposEvento.ListarAsync(null, soloActivos: false);
            var articulos = await ArticuloRepositorio.ListarAsync(null, soloActivos: true);
            articulos.Columns.Add("texto", typeof(string), "sku + ' · ' + nombre");
            detalle.CargarCatalogo(articulos, "texto", "precio_renta");

            Paquete? p = Id == null ? null : await PaqueteRepositorio.ObtenerPorIdAsync(Id.Value);
            foreach (var f in tipos.Rows.Cast<DataRow>().Where(f => !(bool)f["activo"] && (int)f["id_tipo_evento"] != p?.IdTipoEvento).ToList())
                tipos.Rows.Remove(f);
            lstTipoEvento.Cargar(tipos, "nombre", "id_tipo_evento", opcionVacia: "(Cualquier evento)");
            if (p == null) return;

            txtNombre.Text = p.Nombre;
            txtDescripcion.Text = p.Descripcion ?? "";
            lstTipoEvento.Valor = p.IdTipoEvento;
            numPrecio.Valor = p.Precio;
            detalle.CargarLineas(await PaqueteRepositorio.ArticulosAsync(Id!.Value), "precio_renta");
        }

        private void Comparar()
        {
            decimal sueltos = detalle.Total, precio = numPrecio.Valor;
            lblComparacion.Text = $"Por separado: {sueltos:C}   ·   Paquete: {precio:C}   ·   Ahorro: {sueltos - precio:C}";
            lblAviso.Text = detalle.Lineas.Rows.Count > 0 && precio >= sueltos
                ? "Este paquete no sale más barato que rentar sus artículos por separado."
                : "";
        }

        protected override void Validar()
        {
            if (numPrecio.Valor <= 0) MarcarError(numPrecio, "El precio debe ser mayor que cero.");
            if (detalle.Lineas.Rows.Count == 0) MarcarError(detalle.Articulo, "Agrega al menos un artículo al paquete.");
        }

        protected override Task<int> GuardarAsync() => PaqueteRepositorio.GuardarAsync(new Paquete
        {
            IdPaquete = Id ?? 0,
            IdTipoEvento = lstTipoEvento.Valor as int?,
            Nombre = txtNombre.Text,
            Descripcion = txtDescripcion.Text,
            Precio = numPrecio.Valor,
        }, detalle.ParaTipoTabla(conPrecio: false));
    }
}
