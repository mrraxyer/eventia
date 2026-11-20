using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Proveedores (patrón de catálogo).</summary>
    public static class ProveedorRepositorio
    {
        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_ProveedorListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<Proveedor> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ProveedorObtener", Db.P("@id_proveedor", SqlDbType.Int, id))).Rows[0];
            return new Proveedor
            {
                IdProveedor = (int)f["id_proveedor"],
                RazonSocial = (string)f["razon_social"],
                Rfc = (string)f["rfc"],
                Contacto = f["contacto"] as string,
                Telefono = (string)f["telefono"],
                Correo = f["correo"] as string,
                Activo = (bool)f["activo"],
            };
        }

        public static async Task<int> GuardarAsync(Proveedor p) => Convert.ToInt32(await Db.EscalarAsync("dbo.usp_ProveedorGuardar",
            Db.P("@id_proveedor", SqlDbType.Int, p.IdProveedor == 0 ? (object?)null : p.IdProveedor),
            Db.P("@razon_social", SqlDbType.NVarChar, p.RazonSocial, 200),
            Db.P("@rfc", SqlDbType.VarChar, p.Rfc, 20),
            Db.P("@contacto", SqlDbType.NVarChar, p.Contacto, 150),
            Db.P("@telefono", SqlDbType.VarChar, p.Telefono, 20),
            Db.P("@correo", SqlDbType.NVarChar, p.Correo, 150)));

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_ProveedorCambiarActivo",
                Db.P("@id_proveedor", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));
    }
}
