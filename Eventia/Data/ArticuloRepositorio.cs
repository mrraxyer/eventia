using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Artículos (patrón de catálogo + disponibilidad y ajuste de precio).</summary>
    public static class ArticuloRepositorio
    {
        /// <summary>desde/hasta null: sin columna de disponibles (más rápido, para combos).</summary>
        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos, DateTime? desde = null, DateTime? hasta = null) =>
            Db.ConsultarAsync("dbo.usp_ArticuloListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos),
                Db.P("@desde", SqlDbType.DateTime2, desde),
                Db.P("@hasta", SqlDbType.DateTime2, hasta));

        public static async Task<Articulo> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ArticuloObtener", Db.P("@id_articulo", SqlDbType.Int, id))).Rows[0];
            return new Articulo
            {
                IdArticulo = (int)f["id_articulo"],
                IdCategoria = (int)f["id_categoria"],
                Sku = (string)f["sku"],
                Nombre = (string)f["nombre"],
                Descripcion = f["descripcion"] as string,
                PrecioRenta = (decimal)f["precio_renta"],
                CostoReposicion = (decimal)f["costo_reposicion"],
                ExistenciaTotal = (int)f["existencia_total"],
                ExistenciaMantenimiento = (int)f["existencia_mantenimiento"],
                Activo = (bool)f["activo"],
            };
        }

        public static async Task<int> GuardarAsync(Articulo a) => Convert.ToInt32(await Db.EscalarAsync("dbo.usp_ArticuloGuardar",
            Db.P("@id_articulo", SqlDbType.Int, a.IdArticulo == 0 ? (object?)null : a.IdArticulo),
            Db.P("@id_categoria", SqlDbType.Int, a.IdCategoria),
            Db.P("@sku", SqlDbType.VarChar, a.Sku, 30),
            Db.P("@nombre", SqlDbType.NVarChar, a.Nombre, 150),
            Db.P("@descripcion", SqlDbType.NVarChar, a.Descripcion, 300),
            Db.Dinero("@precio_renta", a.PrecioRenta),
            Db.Dinero("@costo_reposicion", a.CostoReposicion),
            Db.P("@existencia_total", SqlDbType.Int, a.ExistenciaTotal),
            Db.P("@existencia_mantenimiento", SqlDbType.Int, a.ExistenciaMantenimiento)));

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_ArticuloCambiarActivo",
                Db.P("@id_articulo", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));

        /// <summary>Solo Gerente o Administrador; el trigger lo registra en Auditoria.</summary>
        public static Task AjustarPrecioAsync(int id, decimal precioNuevo) =>
            Db.EjecutarAsync("dbo.usp_AjustarPrecioArticulo",
                Db.P("@id_articulo", SqlDbType.Int, id),
                Db.Dinero("@precio_nuevo", precioNuevo));
    }
}
