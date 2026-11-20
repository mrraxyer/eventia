using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Paquetes (patrón de catálogo + detalle PaqueteArticulo).</summary>
    public static class PaqueteRepositorio
    {
        /// <summary>Incluye suma_sueltos, precio y ahorro para comparar.</summary>
        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_PaqueteListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<Paquete> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_PaqueteObtener", Db.P("@id_paquete", SqlDbType.Int, id))).Rows[0];
            return new Paquete
            {
                IdPaquete = (int)f["id_paquete"],
                IdTipoEvento = f["id_tipo_evento"] as int?,
                Nombre = (string)f["nombre"],
                Descripcion = f["descripcion"] as string,
                Precio = (decimal)f["precio"],
                Activo = (bool)f["activo"],
            };
        }

        /// <summary>id_articulo, articulo, cantidad, precio_renta.</summary>
        public static Task<DataTable> ArticulosAsync(int idPaquete) =>
            Db.ConsultarAsync("dbo.usp_PaqueteArticulos", Db.P("@id_paquete", SqlDbType.Int, idPaquete));

        /// <summary>Guarda encabezado y contenido completo en una transacción (usp_PaqueteGuardar).</summary>
        /// <param name="articulos">Columnas id_articulo (int) y cantidad (int), en ese orden (tt_PaqueteArticulo).</param>
        public static async Task<int> GuardarAsync(Paquete p, DataTable articulos) => Convert.ToInt32(await Db.EscalarAsync("dbo.usp_PaqueteGuardar",
            Db.P("@id_paquete", SqlDbType.Int, p.IdPaquete == 0 ? (object?)null : p.IdPaquete),
            Db.P("@id_tipo_evento", SqlDbType.Int, p.IdTipoEvento),
            Db.P("@nombre", SqlDbType.NVarChar, p.Nombre, 150),
            Db.P("@descripcion", SqlDbType.NVarChar, p.Descripcion, 300),
            Db.Dinero("@precio", p.Precio),
            Db.Tabla("@articulos", "dbo.tt_PaqueteArticulo", articulos)));

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_PaqueteCambiarActivo",
                Db.P("@id_paquete", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));
    }
}
