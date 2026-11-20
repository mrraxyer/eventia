using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Services
{
    /// <summary>
    /// Compras a proveedores. Registrar y recibir modifican varias tablas (Compra, DetalleCompra, Articulo),
    /// así que cada operación es un SP con su propia transacción (regla 5); la app no abre transacciones.
    /// </summary>
    public static class CompraServicio
    {
        /// <summary>estado null = todas.</summary>
        public static Task<DataTable> ListarAsync(string? filtro, string? estado) =>
            Db.ConsultarAsync("dbo.usp_CompraListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@estado", SqlDbType.VarChar, estado, 12));

        public static async Task<Compra> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_CompraObtener", Db.P("@id_compra", SqlDbType.Int, id))).Rows[0];
            return new Compra
            {
                IdCompra = (int)f["id_compra"],
                Folio = (string)f["folio"],
                IdProveedor = (int)f["id_proveedor"],
                Proveedor = (string)f["proveedor"],
                FechaCompra = (DateTime)f["fecha_compra"],
                Estado = (string)f["estado"],
                Total = (decimal)f["total"],
                Registro = (string)f["registro"],
            };
        }

        /// <summary>id_articulo, articulo, cantidad, costo_unitario, importe.</summary>
        public static Task<DataTable> DetalleAsync(int idCompra) =>
            Db.ConsultarAsync("dbo.usp_CompraDetalle", Db.P("@id_compra", SqlDbType.Int, idCompra));

        /// <summary>Artículos activos con el costo pactado con el proveedor (o el de reposición).</summary>
        public static Task<DataTable> ArticulosParaAsync(int idProveedor) =>
            Db.ConsultarAsync("dbo.usp_ArticuloListarParaCompra", Db.P("@id_proveedor", SqlDbType.Int, idProveedor));

        /// <summary>
        /// Registra la compra con su detalle (tt_DetalleCompra: id_articulo, cantidad, costo_unitario).
        /// recibida = true suma existencias en la misma transacción. Devuelve el id de la compra.
        /// </summary>
        public static async Task<int> RegistrarAsync(int idProveedor, DataTable detalle, bool recibida)
        {
            var t = await Db.ConsultarAsync("dbo.usp_RegistrarCompra",
                Db.P("@id_proveedor", SqlDbType.Int, idProveedor),
                Db.Tabla("@detalle", "dbo.tt_DetalleCompra", detalle),
                Db.P("@recibida", SqlDbType.Bit, recibida));
            return (int)t.Rows[0]["id_compra"];
        }

        public static Task RecibirAsync(int idCompra) =>
            Db.EjecutarAsync("dbo.usp_RecibirCompra", Db.P("@id_compra", SqlDbType.Int, idCompra));

        public static Task CancelarAsync(int idCompra) =>
            Db.EjecutarAsync("dbo.usp_CancelarCompra", Db.P("@id_compra", SqlDbType.Int, idCompra));
    }
}
