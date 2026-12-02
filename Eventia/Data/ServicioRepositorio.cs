using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Servicios (patrón de catálogo).</summary>
    public static class ServicioRepositorio
    {
        /// <summary>Valores permitidos por CK_Servicio_unidad.</summary>
        public static readonly string[] Unidades = { "evento", "hora", "persona", "dia" };

        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_ServicioListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<Servicio> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ServicioObtener", Db.P("@id_servicio", SqlDbType.Int, id))).Rows[0];
            return new Servicio
            {
                IdServicio = (int)f["id_servicio"],
                IdPuesto = f["id_puesto"] as int?,
                Nombre = (string)f["nombre"],
                Descripcion = f["descripcion"] as string,
                Unidad = (string)f["unidad"],
                Precio = (decimal)f["precio"],
                Activo = (bool)f["activo"],
            };
        }

        public static async Task<int> GuardarAsync(Servicio s) => Convert.ToInt32(await Db.EscalarAsync("dbo.usp_ServicioGuardar",
            Db.P("@id_servicio", SqlDbType.Int, s.IdServicio == 0 ? (object?)null : s.IdServicio),
            Db.P("@id_puesto", SqlDbType.Int, s.IdPuesto),
            Db.P("@nombre", SqlDbType.NVarChar, s.Nombre, 100),
            Db.P("@descripcion", SqlDbType.NVarChar, s.Descripcion, 500),
            Db.P("@unidad", SqlDbType.NVarChar, s.Unidad, 20),
            Db.Dinero("@precio", s.Precio)));

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_ServicioCambiarActivo",
                Db.P("@id_servicio", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));
    }
}
