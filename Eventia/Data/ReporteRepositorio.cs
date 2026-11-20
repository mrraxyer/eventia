using System;
using System.Data;
using System.Threading.Tasks;

namespace Eventia.Data
{
    /// <summary>Reportes (solo lectura). Fechas null = sin límite.</summary>
    public static class ReporteRepositorio
    {
        private static Microsoft.Data.SqlClient.SqlParameter Fecha(string nombre, DateTime? valor) =>
            Db.P(nombre, SqlDbType.Date, valor?.Date);

        /// <summary>1. mes, metodo, pagos, ingresos, reembolsos, neto, depositos_recibidos, depositos_devueltos.</summary>
        public static Task<DataTable> IngresosAsync(DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_ReporteIngresos", Fecha("@desde", desde), Fecha("@hasta", hasta));

        /// <summary>2. Top 10 de vw_MasRentados. tipo: "Artículo", "Paquete" o null (ambos).</summary>
        public static Task<DataTable> MasRentadosAsync(string? tipo) =>
            Db.ConsultarSqlAsync(
                @"SELECT TOP (10) tipo, nombre, reservaciones, piezas, ingreso
                  FROM dbo.vw_MasRentados
                  WHERE @tipo IS NULL OR tipo = @tipo
                  ORDER BY reservaciones DESC, piezas DESC;",
                Db.P("@tipo", SqlDbType.NVarChar, tipo, 20));

        /// <summary>3a. Fechas con más reservaciones.</summary>
        public static Task<DataTable> FechasDemandaAsync(DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_ReporteFechasDemanda", Fecha("@desde", desde), Fecha("@hasta", hasta));

        /// <summary>3b. Artículos que llegan a 0 disponibles en el rango (máximo 92 días).</summary>
        public static Task<DataTable> ArticulosAgotadosAsync(DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_ReporteArticulosAgotados", Fecha("@desde", desde), Fecha("@hasta", hasta));

        /// <summary>4. Pérdidas por daños y faltantes por categoría.</summary>
        public static Task<DataTable> PerdidasAsync(DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_ReportePerdidas", Fecha("@desde", desde), Fecha("@hasta", hasta));

        /// <summary>5. Clientes con fn_ClasificacionCliente. clasificacion null = todas.</summary>
        public static Task<DataTable> ClientesAsync(string? clasificacion) =>
            Db.ConsultarAsync("dbo.usp_ReporteClientes", Db.P("@clasificacion", SqlDbType.NVarChar, clasificacion, 10));

        /// <summary>6. Reservaciones registradas, eventos atendidos y pagos cobrados por empleado.</summary>
        public static Task<DataTable> ActividadEmpleadosAsync(DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_ReporteActividadEmpleados", Fecha("@desde", desde), Fecha("@hasta", hasta));
    }
}
