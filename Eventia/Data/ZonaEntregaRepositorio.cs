using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Zonas de entrega (patrón de catálogo).</summary>
    public static class ZonaEntregaRepositorio
    {
        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_ZonaEntregaListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<ZonaEntrega> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ZonaEntregaObtener", Db.P("@id_zona_entrega", SqlDbType.Int, id))).Rows[0];
            return new ZonaEntrega
            {
                IdZonaEntrega = (int)f["id_zona_entrega"],
                Nombre = (string)f["nombre"],
                CostoFlete = (decimal)f["costo_flete"],
                Activo = (bool)f["activo"],
            };
        }

        public static async Task<int> GuardarAsync(ZonaEntrega z) => Convert.ToInt32(await Db.EscalarAsync("dbo.usp_ZonaEntregaGuardar",
            Db.P("@id_zona_entrega", SqlDbType.Int, z.IdZonaEntrega == 0 ? (object?)null : z.IdZonaEntrega),
            Db.P("@nombre", SqlDbType.NVarChar, z.Nombre, 100),
            Db.Dinero("@costo_flete", z.CostoFlete)));

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_ZonaEntregaCambiarActivo",
                Db.P("@id_zona_entrega", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));
    }
}
