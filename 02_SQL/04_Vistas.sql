-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   04_Vistas.sql — Vistas de consulta de Eventia
   Requiere 01_CrearBase.sql y 02_CrearTablas.sql. Los permisos SELECT están en 10_Seguridad.sql.
   ===================================================================== */
USE Eventia;
GO

/* ---------------------------------------------------------------------
   vw_SaldoReservacion
   Cuánto se ha pagado y cuánto falta de cada reservación. Base de las
   demás vistas para que el saldo se calcule en un solo lugar.
   - Solo cuentan Anticipo y Liquidacion: el depósito en garantía y los
     cargos por daños no forman parte del total de la reservación.
   - Una reservación Cancelada ya no debe nada: su saldo es 0.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_SaldoReservacion
AS
SELECT r.id_reservacion,
       r.total,
       CAST(ISNULL(p.pagado, 0) AS DECIMAL(12,2))           AS pagado,
       CAST(IIF(r.id_estado_reservacion = 7, 0, r.total - ISNULL(p.pagado, 0)) AS DECIMAL(12,2)) AS saldo
FROM dbo.Reservacion AS r
OUTER APPLY (
    SELECT SUM(pg.monto) AS pagado
    FROM dbo.Pago AS pg
    WHERE pg.id_reservacion = r.id_reservacion
      AND pg.tipo_pago IN ('Anticipo', 'Liquidacion')
) AS p;
GO

/* ---------------------------------------------------------------------
   vw_ResumenInicio
   Una sola fila con los indicadores de la pantalla de Inicio:
   - eventos_mes:       reservaciones no canceladas cuyo evento cae en el mes actual.
   - entregas_semana:   reservaciones no canceladas que se entregan esta semana
                        (lunes a domingo, sin depender de SET DATEFIRST).
   - saldos_pendientes: reservaciones vivas (ni Cancelada ni Cerrada, es_final = 0)
                        a las que todavía les falta dinero.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_ResumenInicio
AS
WITH limites AS (
    SELECT DATEFROMPARTS(YEAR(h.hoy), MONTH(h.hoy), 1)                    AS inicio_mes,
           -- 1900-01-01 fue lunes: el residuo da los días desde el lunes.
           DATEADD(DAY, -(DATEDIFF(DAY, '19000101', h.hoy) % 7), h.hoy) AS inicio_semana
    FROM (SELECT CAST(SYSDATETIME() AS DATE) AS hoy) AS h
)
SELECT
    (SELECT COUNT(*)
     FROM dbo.Reservacion AS r
     WHERE r.id_estado_reservacion <> 7
       AND r.fecha_evento >= l.inicio_mes
       AND r.fecha_evento <  DATEADD(MONTH, 1, l.inicio_mes))    AS eventos_mes,
    (SELECT COUNT(*)
     FROM dbo.Reservacion AS r
     WHERE r.id_estado_reservacion <> 7
       AND r.fecha_entrega >= l.inicio_semana
       AND r.fecha_entrega <  DATEADD(DAY, 7, l.inicio_semana)) AS entregas_semana,
    (SELECT COUNT(*)
     FROM dbo.Reservacion AS r
     JOIN dbo.EstadoReservacion  AS e ON e.id_estado_reservacion = r.id_estado_reservacion
     JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion = r.id_reservacion
     WHERE e.es_final = 0
       AND s.saldo > 0)                                          AS saldos_pendientes
FROM limites AS l;
GO

/* ---------------------------------------------------------------------
   vw_ProximosEventos
   Eventos de hoy en adelante que no están cancelados, con el texto del
   chip de estado para la pantalla de Inicio.
   - estado_texto es el nombre del estado, salvo una Confirmada a la que
     le falta dinero y se entrega en 2 días o menos: ahí dice
     "Saldo pendiente" para que Ventas la cobre antes de entregar.
   Sin ORDER BY (una vista no lo garantiza): la app ordena por fecha_evento.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_ProximosEventos
AS
SELECT r.id_reservacion,
       r.folio,
       c.nombre + N' ' + c.apellidos AS cliente,
       t.nombre                      AS tipo_evento,
       r.fecha_evento,
       r.fecha_entrega,
       r.id_estado_reservacion,
       s.saldo,
       CASE
           WHEN r.id_estado_reservacion = 2
            AND s.saldo > 0
            AND DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), r.fecha_entrega) <= 2
               THEN N'Saldo pendiente'
           ELSE e.nombre
       END AS estado_texto
FROM dbo.Reservacion          AS r
JOIN dbo.Cliente              AS c ON c.id_cliente            = r.id_cliente
JOIN dbo.TipoEvento           AS t ON t.id_tipo_evento        = r.id_tipo_evento
JOIN dbo.EstadoReservacion    AS e ON e.id_estado_reservacion = r.id_estado_reservacion
JOIN dbo.vw_SaldoReservacion  AS s ON s.id_reservacion        = r.id_reservacion
WHERE r.id_estado_reservacion <> 7
  AND r.fecha_evento >= CAST(SYSDATETIME() AS DATE);
GO

/* ---------------------------------------------------------------------
   vw_MasRentados (reporte 2)
   Artículos y paquetes con cuántas reservaciones no canceladas los
   incluyen, cuántas piezas se rentaron y cuánto dejaron. El top 10 lo
   saca la consulta: SELECT TOP (10) ... ORDER BY reservaciones DESC.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_MasRentados
AS
SELECT N'Artículo' AS tipo, a.nombre,
       COUNT(DISTINCT d.id_reservacion) AS reservaciones,
       SUM(d.cantidad) AS piezas,
       SUM(d.importe) AS ingreso
FROM dbo.DetalleReservacion AS d
JOIN dbo.Articulo           AS a ON a.id_articulo    = d.id_articulo
JOIN dbo.Reservacion        AS r ON r.id_reservacion = d.id_reservacion
WHERE r.id_estado_reservacion <> 7
GROUP BY a.nombre
UNION ALL
SELECT N'Paquete', p.nombre,
       COUNT(DISTINCT rp.id_reservacion),
       SUM(rp.cantidad),
       SUM(rp.importe)
FROM dbo.ReservacionPaquete AS rp
JOIN dbo.Paquete            AS p ON p.id_paquete     = rp.id_paquete
JOIN dbo.Reservacion        AS r ON r.id_reservacion = rp.id_reservacion
WHERE r.id_estado_reservacion <> 7
GROUP BY p.nombre;
GO

/* ---------------------------------------------------------------------
   vw_InventarioDisponible
   Piezas de cada artículo activo en este momento: existencia, mantenimiento,
   apartadas (sueltas y dentro de paquetes) y disponibles.
   Para otras fechas se usa fn_DisponibleArticulo, con el mismo criterio: al
   pasar fecha_recoleccion las piezas cuentan como disponibles, aunque la
   reservación siga Entregada y falte recolectarlas.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_InventarioDisponible
AS
WITH vigentes AS (
    SELECT r.id_reservacion
    FROM dbo.Reservacion       AS r
    JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r.id_estado_reservacion
    WHERE e.aparta_inventario = 1
      AND r.fecha_entrega <= SYSDATETIME() AND r.fecha_recoleccion > SYSDATETIME()
), apartado AS (
    SELECT d.id_articulo, d.cantidad
    FROM vigentes AS v
    JOIN dbo.DetalleReservacion AS d ON d.id_reservacion = v.id_reservacion
    UNION ALL
    SELECT pa.id_articulo, rp.cantidad * pa.cantidad
    FROM vigentes AS v
    JOIN dbo.ReservacionPaquete AS rp ON rp.id_reservacion = v.id_reservacion
    JOIN dbo.PaqueteArticulo    AS pa ON pa.id_paquete     = rp.id_paquete
)
SELECT a.id_articulo, a.sku, a.nombre AS articulo, c.nombre AS categoria, a.precio_renta,
       a.existencia_total, a.existencia_mantenimiento,
       ISNULL(x.apartadas, 0) AS apartadas,
       a.existencia_total - a.existencia_mantenimiento - ISNULL(x.apartadas, 0) AS disponibles
FROM dbo.Articulo  AS a
JOIN dbo.Categoria AS c ON c.id_categoria = a.id_categoria
LEFT JOIN (SELECT id_articulo, SUM(cantidad) AS apartadas FROM apartado GROUP BY id_articulo) AS x ON x.id_articulo = a.id_articulo
WHERE a.activo = 1;
GO

/* ---------------------------------------------------------------------
   vw_PagosPorReservacion
   Una fila por reservación (también sin pagos) con lo cobrado y devuelto
   por tipo de pago. El saldo sale de vw_SaldoReservacion.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_PagosPorReservacion
AS
SELECT r.id_reservacion, r.folio, c.nombre + N' ' + c.apellidos AS cliente, e.nombre AS estado,
       COUNT(p.id_pago) AS num_pagos,
       SUM(CASE WHEN p.tipo_pago = 'Anticipo'           THEN p.monto ELSE 0 END) AS anticipos,
       SUM(CASE WHEN p.tipo_pago = 'Liquidacion'        THEN p.monto ELSE 0 END) AS liquidaciones,
       SUM(CASE WHEN p.tipo_pago = 'Deposito'           THEN p.monto ELSE 0 END) AS depositos,
       SUM(CASE WHEN p.tipo_pago = 'Cargo'              THEN p.monto ELSE 0 END) AS cargos,
       SUM(CASE WHEN p.tipo_pago = 'Reembolso'          THEN p.monto ELSE 0 END) AS reembolsos,
       SUM(CASE WHEN p.tipo_pago = 'DevolucionDeposito' THEN p.monto ELSE 0 END) AS depositos_devueltos,
       s.total, s.saldo
FROM dbo.Reservacion         AS r
JOIN dbo.Cliente             AS c ON c.id_cliente            = r.id_cliente
JOIN dbo.EstadoReservacion   AS e ON e.id_estado_reservacion = r.id_estado_reservacion
JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion        = r.id_reservacion
LEFT JOIN dbo.Pago           AS p ON p.id_reservacion        = r.id_reservacion
GROUP BY r.id_reservacion, r.folio, c.nombre, c.apellidos, e.nombre, s.total, s.saldo;
GO
