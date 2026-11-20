-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   05_Funciones.sql — Funciones de Eventia
   Requiere 01_CrearBase.sql y 02_CrearTablas.sql.
   ===================================================================== */
USE Eventia;
GO

/* ---------------------------------------------------------------------
   fn_TotalGastadoCliente
   Dinero que el cliente realmente ha pagado en todas sus reservaciones:
   anticipos, liquidaciones y cargos por daños, menos reembolsos.
   El depósito en garantía no cuenta (se devuelve al recolectar).
   Devuelve 0 si el cliente no tiene pagos.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_TotalGastadoCliente (@id_cliente INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN ISNULL((
        SELECT SUM(CASE p.tipo_pago
                       WHEN 'Reembolso' THEN -p.monto
                       WHEN 'Deposito' THEN 0
                       WHEN 'DevolucionDeposito' THEN 0
                       ELSE p.monto
                   END)
        FROM dbo.Pago        AS p
        JOIN dbo.Reservacion AS r ON r.id_reservacion = p.id_reservacion
        WHERE r.id_cliente = @id_cliente
    ), 0);
END;
GO

/* ---------------------------------------------------------------------
   fn_PatronBusqueda
   Convierte lo que el usuario escribe en el buscador en un patrón LIKE
   "contiene": quita espacios de las orillas y toma % _ [ como texto.
   La usan todos los usp_<Entidad>Listar.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_PatronBusqueda (@filtro NVARCHAR(100))
RETURNS NVARCHAR(320)
AS
BEGIN
    RETURN N'%' + REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@filtro, N''))),
                  N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
END;
GO

/* ---------------------------------------------------------------------
   fn_DisponibleArticulo
   Piezas de un artículo que se pueden rentar entre @desde y @hasta:
       existencia_total - existencia_mantenimiento - pico apartado
   - Apartan inventario las reservaciones cuyo estado tiene aparta_inventario = 1
     y cuyo periodo [fecha_entrega, fecha_recoleccion) se cruza con el rango.
   - Cuenta el artículo suelto (DetalleReservacion) y el que viene dentro de
     paquetes (ReservacionPaquete × PaqueteArticulo).
   - Se resta el PICO: el máximo de piezas fuera al mismo tiempo. Dos eventos
     del rango que no coinciden entre sí pueden usar las mismas piezas.
     El pico siempre ocurre al inicio del rango o al inicio de una reservación.
   - @id_reservacion_excluir deja fuera una reservación (la que se está editando).
   Puede ser negativo si hay sobreventa.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_DisponibleArticulo
(
    @id_articulo            INT,
    @desde                  DATETIME2(0),
    @hasta                  DATETIME2(0),
    @id_reservacion_excluir INT = NULL
)
RETURNS INT
AS
BEGIN
    DECLARE @operativas INT, @pico INT;

    SELECT @operativas = existencia_total - existencia_mantenimiento
    FROM dbo.Articulo
    WHERE id_articulo = @id_articulo;

    WITH apartado AS (
        -- Piezas sueltas
        SELECT r.fecha_entrega, r.fecha_recoleccion, dr.cantidad
        FROM dbo.Reservacion        AS r
        JOIN dbo.EstadoReservacion  AS e  ON e.id_estado_reservacion = r.id_estado_reservacion
        JOIN dbo.DetalleReservacion AS dr ON dr.id_reservacion       = r.id_reservacion
        WHERE e.aparta_inventario = 1
          AND dr.id_articulo = @id_articulo
          AND r.id_reservacion <> ISNULL(@id_reservacion_excluir, 0)
          AND r.fecha_entrega < @hasta AND r.fecha_recoleccion > @desde
        UNION ALL
        -- Piezas dentro de paquetes
        SELECT r.fecha_entrega, r.fecha_recoleccion, rp.cantidad * pa.cantidad
        FROM dbo.Reservacion        AS r
        JOIN dbo.EstadoReservacion  AS e  ON e.id_estado_reservacion = r.id_estado_reservacion
        JOIN dbo.ReservacionPaquete AS rp ON rp.id_reservacion       = r.id_reservacion
        JOIN dbo.PaqueteArticulo    AS pa ON pa.id_paquete           = rp.id_paquete
        WHERE e.aparta_inventario = 1
          AND pa.id_articulo = @id_articulo
          AND r.id_reservacion <> ISNULL(@id_reservacion_excluir, 0)
          AND r.fecha_entrega < @hasta AND r.fecha_recoleccion > @desde
    ),
    instantes AS (
        SELECT @desde AS t
        UNION
        SELECT fecha_entrega FROM apartado WHERE fecha_entrega > @desde
    )
    SELECT @pico = MAX(ocupado)
    FROM (
        SELECT SUM(a.cantidad) AS ocupado
        FROM instantes AS i
        JOIN apartado  AS a ON a.fecha_entrega <= i.t AND a.fecha_recoleccion > i.t
        GROUP BY i.t
    ) AS x;

    RETURN @operativas - ISNULL(@pico, 0);
END;
GO

/* ---------------------------------------------------------------------
   fn_Configuracion
   Valor numérico de un parámetro de Configuracion (ANTICIPO_MIN_PCT,
   DESCUENTO_SIN_AUT_PCT, DEPOSITO_PCT…). NULL si no existe o no es número;
   los SP que lo usan validan el NULL.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_Configuracion (@clave VARCHAR(40))
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN (SELECT TRY_CAST(valor AS DECIMAL(12,2)) FROM dbo.Configuracion WHERE clave = @clave);
END;
GO

/* ---------------------------------------------------------------------
   fn_SaldoReservacion
   Lo que falta pagar de la reservación (total - anticipos - liquidaciones).
   Lee vw_SaldoReservacion para que la regla viva en un solo lugar.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_SaldoReservacion (@id_reservacion INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN (SELECT saldo FROM dbo.vw_SaldoReservacion WHERE id_reservacion = @id_reservacion);
END;
GO

/* ---------------------------------------------------------------------
   fn_DepositoPagado
   Depósito en garantía que la empresa tiene en su poder: lo pagado como
   Deposito menos lo ya devuelto (DevolucionDeposito).
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_DepositoPagado (@id_reservacion INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN ISNULL((SELECT SUM(CASE tipo_pago WHEN 'Deposito' THEN monto ELSE -monto END)
                   FROM dbo.Pago
                   WHERE id_reservacion = @id_reservacion AND tipo_pago IN ('Deposito', 'DevolucionDeposito')), 0);
END;
GO

/* fn_EsGerente: 1 si el usuario está activo y tiene el rol Gerente o Administrador. */
CREATE OR ALTER FUNCTION dbo.fn_EsGerente (@id_usuario INT)
RETURNS BIT
AS
BEGIN
    RETURN IIF(EXISTS (SELECT 1
                       FROM dbo.Usuario    AS u
                       JOIN dbo.UsuarioRol AS ur ON ur.id_usuario = u.id_usuario
                       JOIN dbo.Rol        AS r  ON r.id_rol      = ur.id_rol
                       WHERE u.id_usuario = @id_usuario AND u.activo = 1
                         AND r.nombre IN (N'Gerente', N'Administrador')), 1, 0);
END;
GO

/* ---------------------------------------------------------------------
   fn_ReembolsoCancelacion
   Cuánto se devuelve si hoy se cancela la reservación:
   - Pagado (anticipo + liquidación): 100 % con REEMBOLSO_TOTAL_DIAS o más
     de anticipación al evento, 50 % con REEMBOLSO_PARCIAL_DIAS o más,
     0 % con menos (el 50 % es el que describe Configuracion).
   - El depósito en garantía siempre se devuelve completo.
   La usan la pantalla (vista previa) y usp_CancelarReservacion (el que cuenta).
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_ReembolsoCancelacion (@id_reservacion INT)
RETURNS TABLE
AS
RETURN
    SELECT x.dias_para_evento,
           x.pagado,
           x.porcentaje,
           CAST(ROUND(x.pagado * x.porcentaje / 100, 2) AS DECIMAL(12,2)) AS reembolso,
           x.deposito
    FROM (
        SELECT DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), r.fecha_evento) AS dias_para_evento,
               s.pagado,
               CASE WHEN DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), r.fecha_evento) >= dbo.fn_Configuracion('REEMBOLSO_TOTAL_DIAS')   THEN 100
                    WHEN DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), r.fecha_evento) >= dbo.fn_Configuracion('REEMBOLSO_PARCIAL_DIAS') THEN 50
                    ELSE 0 END AS porcentaje,
               dbo.fn_DepositoPagado(r.id_reservacion) AS deposito
        FROM dbo.Reservacion         AS r
        JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion = r.id_reservacion
        WHERE r.id_reservacion = @id_reservacion
    ) AS x;
GO

/* ---------------------------------------------------------------------
   fn_ClasificacionCliente (reporte 5)
   - VIP:       $50,000 o más gastados, o 5 reservaciones o más.
   - Frecuente: 2 reservaciones o más.
   - Nuevo:     lo demás.
   Cuenta reservaciones no canceladas y el dinero de fn_TotalGastadoCliente.
   Los umbrales son constantes aquí porque Configuracion no los tiene.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_ClasificacionCliente (@id_cliente INT)
RETURNS NVARCHAR(10)
AS
BEGIN
    DECLARE @reservaciones INT = (SELECT COUNT(*) FROM dbo.Reservacion
                                  WHERE id_cliente = @id_cliente AND id_estado_reservacion <> 7);
    DECLARE @gastado DECIMAL(12,2) = dbo.fn_TotalGastadoCliente(@id_cliente);
    RETURN CASE WHEN @gastado >= 50000 OR @reservaciones >= 5 THEN N'VIP'
                WHEN @reservaciones >= 2 THEN N'Frecuente'
                ELSE N'Nuevo' END;
END;
GO
