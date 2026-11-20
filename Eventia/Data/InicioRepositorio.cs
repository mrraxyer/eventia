using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>Datos de la pantalla de Inicio (04_Vistas.sql).</summary>
    public static class InicioRepositorio
    {
        public static async Task<ResumenInicio> ObtenerResumenAsync()
        {
            var t = await Db.ConsultarSqlAsync(
                "SELECT eventos_mes, entregas_semana, saldos_pendientes FROM dbo.vw_ResumenInicio;");
            var f = t.Rows[0]; // la vista siempre devuelve una fila
            return new ResumenInicio
            {
                EventosMes = (int)f["eventos_mes"],
                EntregasSemana = (int)f["entregas_semana"],
                SaldosPendientes = (int)f["saldos_pendientes"],
            };
        }

        public static async Task<List<ProximoEvento>> ObtenerProximosEventosAsync(int cuantos)
        {
            var t = await Db.ConsultarSqlAsync(
                @"SELECT TOP (@cuantos) id_reservacion, folio, cliente, tipo_evento, fecha_evento, id_estado_reservacion, estado_texto
                  FROM dbo.vw_ProximosEventos
                  ORDER BY fecha_evento, fecha_entrega;",
                Db.P("@cuantos", SqlDbType.Int, cuantos));

            return t.Rows.Cast<DataRow>().Select(f => new ProximoEvento
            {
                IdReservacion = (int)f["id_reservacion"],
                Folio = (string)f["folio"],
                Cliente = (string)f["cliente"],
                TipoEvento = (string)f["tipo_evento"],
                FechaEvento = (DateTime)f["fecha_evento"],
                IdEstadoReservacion = (int)f["id_estado_reservacion"],
                EstadoTexto = (string)f["estado_texto"],
            }).ToList();
        }
    }
}
