using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Clientes (patrón de catálogo: Listar, ObtenerPorId, Guardar, CambiarActivo).</summary>
    public static class ClienteRepositorio
    {
        public static Task<DataTable> ListarAsync(string filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_ClienteListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<Cliente> ObtenerPorIdAsync(int idCliente)
        {
            var t = await Db.ConsultarAsync("dbo.usp_ClienteObtener", Db.P("@id_cliente", SqlDbType.Int, idCliente));
            var f = t.Rows[0]; // el SP lanza 50016 si no existe
            return new Cliente
            {
                IdCliente = (int)f["id_cliente"],
                Nombre = (string)f["nombre"],
                Apellidos = (string)f["apellidos"],
                Telefono = (string)f["telefono"],
                Correo = f["correo"] as string,
                Rfc = f["rfc"] as string,
                Direccion = f["direccion"] as string,
                Activo = (bool)f["activo"],
                TotalGastado = (decimal)f["total_gastado"],
            };
        }

        /// <summary>Alta si IdCliente es 0; edición si no. Devuelve el id guardado.</summary>
        public static async Task<int> GuardarAsync(Cliente c)
        {
            var id = await Db.EscalarAsync("dbo.usp_ClienteGuardar",
                Db.P("@id_cliente", SqlDbType.Int, c.IdCliente == 0 ? (object?)null : c.IdCliente),
                Db.P("@nombre", SqlDbType.NVarChar, c.Nombre, 100),
                Db.P("@apellidos", SqlDbType.NVarChar, c.Apellidos, 100),
                Db.P("@telefono", SqlDbType.VarChar, c.Telefono, 20),
                Db.P("@correo", SqlDbType.NVarChar, c.Correo, 150),
                Db.P("@rfc", SqlDbType.VarChar, c.Rfc, 20),
                Db.P("@direccion", SqlDbType.NVarChar, c.Direccion, 300));
            return Convert.ToInt32(id);
        }

        public static Task CambiarActivoAsync(int idCliente, bool activo) =>
            Db.EjecutarAsync("dbo.usp_ClienteCambiarActivo",
                Db.P("@id_cliente", SqlDbType.Int, idCliente),
                Db.P("@activo", SqlDbType.Bit, activo));

        /// <summary>Nuevo, Frecuente o VIP con la función escalar fn_ClasificacionCliente.</summary>
        public static async Task<string> ClasificacionAsync(int idCliente)
        {
            var t = await Db.ConsultarSqlAsync("SELECT dbo.fn_ClasificacionCliente(@id_cliente) AS clasificacion;",
                Db.P("@id_cliente", SqlDbType.Int, idCliente));
            return (string)t.Rows[0]["clasificacion"];
        }

        /// <summary>Reservaciones del cliente (folio, tipo_evento, fecha_evento, estado, total, saldo).</summary>
        public static Task<DataTable> HistorialAsync(int idCliente) =>
            Db.ConsultarAsync("dbo.usp_ClienteHistorial", Db.P("@id_cliente", SqlDbType.Int, idCliente));
    }
}
