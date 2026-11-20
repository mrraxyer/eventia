using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Services
{
    /// <summary>
    /// Reservaciones. Registrar y confirmar tocan varias tablas, así que cada una es UNA llamada a un SP con su
    /// propia transacción (regla 5); el detalle viaja en parámetros de tipo tabla (SqlDbType.Structured).
    /// </summary>
    public static class ReservacionServicio
    {
        public const int TamanoPagina = 50;

        public static async Task<ConfiguracionReservacion> ConfiguracionAsync()
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ConfiguracionReservacion")).Rows[0];
            return new ConfiguracionReservacion
            {
                AnticipoMinPct = f["anticipo_min_pct"] as decimal? ?? 0,
                DescuentoSinAutPct = f["descuento_sin_aut_pct"] as decimal? ?? 0,
                DepositoPct = f["deposito_pct"] as decimal? ?? 0,
                DiasMaxAnticipacion = (int)(f["dias_max_anticipacion"] as decimal? ?? 365),
            };
        }

        /// <summary>
        /// Una página de reservaciones (todos los filtros son opcionales). La columna total_filas trae el total
        /// sin paginar.
        /// </summary>
        public static Task<DataTable> ListarAsync(string? filtro, int? idEstado, DateTime? desde, DateTime? hasta, int? idTipoEvento, int pagina) =>
            Db.ConsultarAsync("dbo.usp_ReservacionListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@id_estado", SqlDbType.Int, idEstado),
                Db.P("@desde", SqlDbType.Date, desde?.Date),
                Db.P("@hasta", SqlDbType.Date, hasta?.Date),
                Db.P("@id_tipo_evento", SqlDbType.Int, idTipoEvento),
                Db.P("@pagina", SqlDbType.Int, pagina),
                Db.P("@tamano", SqlDbType.Int, TamanoPagina));

        /// <summary>id_paquete, paquete, precio, disponibles (cuántos paquetes completos caben en el rango).</summary>
        public static Task<DataTable> PaquetesAsync(DateTime desde, DateTime hasta) =>
            Db.ConsultarAsync("dbo.usp_PaqueteListarParaReservacion",
                Db.P("@desde", SqlDbType.DateTime2, desde), Db.P("@hasta", SqlDbType.DateTime2, hasta));

        /// <summary>id_servicio, servicio, precio, disponibles (personal libre del puesto; NULL si no requiere).</summary>
        public static Task<DataTable> ServiciosAsync(DateTime desde, DateTime hasta) =>
            Db.ConsultarAsync("dbo.usp_ServicioListarParaReservacion",
                Db.P("@desde", SqlDbType.DateTime2, desde), Db.P("@hasta", SqlDbType.DateTime2, hasta));

        /// <summary>Valida al gerente que autoriza un descuento; devuelve su id_usuario (THROW 50150 si no procede).</summary>
        public static async Task<int> AutorizarDescuentoAsync(string nombreUsuario, string contrasena)
        {
            var t = await Db.ConsultarAsync("dbo.usp_AutorizarDescuento",
                Db.P("@nombre_usuario", SqlDbType.VarChar, nombreUsuario, 30),
                Db.P("@contrasena", SqlDbType.NVarChar, contrasena, 128));
            return (int)t.Rows[0]["id_usuario"];
        }

        /// <summary>
        /// Registra la reservación con UNA llamada a usp_RegistrarReservacion. Las tablas van en el orden de
        /// columnas de su tipo: tt_DetalleArticulo (id_articulo, cantidad), tt_DetallePaquete (id_paquete, cantidad),
        /// tt_DetalleServicio (id_servicio, cantidad decimal).
        /// </summary>
        public static async Task<(int id, string folio)> RegistrarAsync(NuevaReservacion r, DataTable articulos, DataTable paquetes, DataTable servicios)
        {
            var t = await Db.ConsultarAsync("dbo.usp_RegistrarReservacion",
                Db.P("@id_cliente", SqlDbType.Int, r.IdCliente),
                Db.P("@id_tipo_evento", SqlDbType.Int, r.IdTipoEvento),
                Db.P("@id_zona_entrega", SqlDbType.Int, r.IdZonaEntrega),
                Db.P("@fecha_evento", SqlDbType.Date, r.FechaEvento.Date),
                Db.P("@fecha_entrega", SqlDbType.DateTime2, r.FechaEntrega),
                Db.P("@fecha_recoleccion", SqlDbType.DateTime2, r.FechaRecoleccion),
                Db.P("@direccion_evento", SqlDbType.NVarChar, r.DireccionEvento, 300),
                Db.P("@num_invitados", SqlDbType.Int, r.NumInvitados),
                new Microsoft.Data.SqlClient.SqlParameter("@descuento_pct", SqlDbType.Decimal) { Precision = 5, Scale = 2, Value = r.DescuentoPct },
                Db.P("@id_usuario_autoriza", SqlDbType.Int, r.IdUsuarioAutoriza),
                Db.P("@notas", SqlDbType.NVarChar, r.Notas, 600),
                Db.Tabla("@articulos", "dbo.tt_DetalleArticulo", articulos),
                Db.Tabla("@paquetes", "dbo.tt_DetallePaquete", paquetes),
                Db.Tabla("@servicios", "dbo.tt_DetalleServicio", servicios));
            return ((int)t.Rows[0]["id_reservacion"], (string)t.Rows[0]["folio"]);
        }

        // ---- Flujo después de registrar (cada método es un SP con su propia transacción) ----

        /// <summary>Estados con id fijo (CLAUDE.md).</summary>
        public const int Pendiente = 1, Confirmada = 2, Liquidada = 3, Entregada = 4, Recolectada = 5, Cerrada = 6, Cancelada = 7;

        public static async Task<ReservacionDetalle> ObtenerAsync(int idReservacion)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_ReservacionObtener", Db.P("@id_reservacion", SqlDbType.Int, idReservacion))).Rows[0];
            return new ReservacionDetalle
            {
                IdReservacion = (int)f["id_reservacion"],
                Folio = (string)f["folio"],
                Cliente = (string)f["cliente"],
                Telefono = (string)f["telefono"],
                TipoEvento = (string)f["tipo_evento"],
                Zona = (string)f["zona"],
                FechaEvento = (DateTime)f["fecha_evento"],
                FechaEntrega = (DateTime)f["fecha_entrega"],
                FechaRecoleccion = (DateTime)f["fecha_recoleccion"],
                DireccionEvento = (string)f["direccion_evento"],
                IdEstado = (int)f["id_estado_reservacion"],
                Estado = (string)f["estado"],
                Total = (decimal)f["total"],
                Pagado = (decimal)f["pagado"],
                Saldo = (decimal)f["saldo"],
                DepositoGarantia = (decimal)f["deposito_garantia"],
                DepositoPagado = (decimal)f["deposito_pagado"],
                Cargos = (decimal)f["cargos"],
                Vehiculo = f["vehiculo"] as string,
            };
        }

        /// <summary>Saldo vigente con la función escalar fn_SaldoReservacion (la misma regla que usan los SP).</summary>
        public static async Task<decimal> SaldoAsync(int idReservacion)
        {
            var t = await Db.ConsultarSqlAsync("SELECT dbo.fn_SaldoReservacion(@id_reservacion) AS saldo;",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion));
            return t.Rows[0]["saldo"] as decimal? ?? 0;
        }

        /// <summary>fecha_pago, tipo_pago, metodo, monto, referencia.</summary>
        public static Task<DataTable> PagosAsync(int idReservacion) =>
            Db.ConsultarAsync("dbo.usp_ReservacionPagos", Db.P("@id_reservacion", SqlDbType.Int, idReservacion));

        /// <summary>tipo: Anticipo (confirma), Liquidacion o Deposito. El SP valida que corresponda al estado y que no se pague de más.</summary>
        public static Task RegistrarPagoAsync(int idReservacion, string tipo, int idMetodoPago, decimal monto, string? referencia) =>
            Db.EjecutarAsync("dbo.usp_RegistrarPago",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.P("@tipo_pago", SqlDbType.VarChar, tipo, 20),
                Db.P("@id_metodo_pago", SqlDbType.Int, idMetodoPago),
                Importe("@monto", monto),
                Db.P("@referencia", SqlDbType.NVarChar, referencia, 100));

        public static Task LiquidarAsync(int idReservacion) =>
            Db.EjecutarAsync("dbo.usp_LiquidarReservacion", Db.P("@id_reservacion", SqlDbType.Int, idReservacion));

        /// <summary>vista: 1 Por entregar, 2 En evento, 3 Por recolectar.</summary>
        public static Task<DataTable> EntregasAsync(int vista) =>
            Db.ConsultarAsync("dbo.usp_EntregaListar", Db.P("@vista", SqlDbType.TinyInt, vista));

        /// <summary>id_vehiculo, vehiculo, ocupado_en (folio o NULL).</summary>
        public static Task<DataTable> VehiculosParaEntregaAsync(int idReservacion) =>
            Db.ConsultarAsync("dbo.usp_VehiculoListarParaEntrega", Db.P("@id_reservacion", SqlDbType.Int, idReservacion));

        /// <summary>id_empleado, empleado, puesto, ocupado_en (folio o NULL).</summary>
        public static Task<DataTable> EmpleadosParaEntregaAsync(int idReservacion) =>
            Db.ConsultarAsync("dbo.usp_EmpleadoListarParaEntrega", Db.P("@id_reservacion", SqlDbType.Int, idReservacion));

        /// <param name="personal">tt_Personal: id_empleado (int), tarea (string).</param>
        public static Task EntregarAsync(int idReservacion, int idVehiculo, DataTable personal) =>
            Db.EjecutarAsync("dbo.usp_EntregarReservacion",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.P("@id_vehiculo", SqlDbType.Int, idVehiculo),
                Db.Tabla("@personal", "dbo.tt_Personal", personal));

        /// <summary>id_articulo, sku, articulo, entregada, costo_reposicion.</summary>
        public static Task<DataTable> ArticulosEntregadosAsync(int idReservacion) =>
            Db.ConsultarAsync("dbo.usp_ReservacionArticulosEntregados", Db.P("@id_reservacion", SqlDbType.Int, idReservacion));

        /// <param name="conteo">tt_Conteo: id_articulo, cantidad_buena, cantidad_danada (int).</param>
        /// <returns>Total de cargos que calculó el SP.</returns>
        public static async Task<decimal> RegistrarRecoleccionAsync(int idReservacion, DataTable conteo, string? observaciones) =>
            Convert.ToDecimal(await Db.EscalarAsync("dbo.usp_RegistrarRecoleccion",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.Tabla("@conteo", "dbo.tt_Conteo", conteo),
                Db.P("@observaciones", SqlDbType.NVarChar, observaciones, 600)));

        /// <summary>Cierra: descuenta cargos del depósito y registra devolución o cobro. Devuelve (devolución, cobro restante).</summary>
        public static async Task<(decimal devolucion, decimal cobro)> CerrarAsync(int idReservacion, int idMetodoPago, string? referencia)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_CerrarReservacion",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.P("@id_metodo_pago", SqlDbType.Int, idMetodoPago),
                Db.P("@referencia", SqlDbType.NVarChar, referencia, 100))).Rows[0];
            return ((decimal)f["devolucion"], (decimal)f["cobro_restante"]);
        }

        public static async Task<ReembolsoCancelacion> CalcularReembolsoAsync(int idReservacion)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_CalcularReembolso", Db.P("@id_reservacion", SqlDbType.Int, idReservacion))).Rows[0];
            return new ReembolsoCancelacion
            {
                DiasParaEvento = (int)f["dias_para_evento"],
                Pagado = (decimal)f["pagado"],
                Porcentaje = (int)f["porcentaje"],
                Reembolso = (decimal)f["reembolso"],
                Deposito = (decimal)f["deposito"],
            };
        }

        /// <summary>Solo Gerente o Administrador. idMetodoPago puede ser null si no hay nada que devolver.</summary>
        public static Task CancelarAsync(int idReservacion, int? idMetodoPago, string motivo) =>
            Db.EjecutarAsync("dbo.usp_CancelarReservacion",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.P("@id_metodo_pago", SqlDbType.Int, idMetodoPago),
                Db.P("@motivo", SqlDbType.NVarChar, motivo, 300));

        private static Microsoft.Data.SqlClient.SqlParameter Importe(string nombre, decimal valor) =>
            new Microsoft.Data.SqlClient.SqlParameter(nombre, SqlDbType.Decimal) { Precision = 12, Scale = 2, Value = valor };

        /// <summary>Registra el anticipo y pasa la reservación a Confirmada (usp_ConfirmarReservacion).</summary>
        public static Task ConfirmarAsync(int idReservacion, int idMetodoPago, decimal monto, string? referencia) =>
            Db.EjecutarAsync("dbo.usp_ConfirmarReservacion",
                Db.P("@id_reservacion", SqlDbType.Int, idReservacion),
                Db.P("@id_metodo_pago", SqlDbType.Int, idMetodoPago),
                new Microsoft.Data.SqlClient.SqlParameter("@monto", SqlDbType.Decimal) { Precision = 12, Scale = 2, Value = monto },
                Db.P("@referencia", SqlDbType.NVarChar, referencia, 100));
    }
}
