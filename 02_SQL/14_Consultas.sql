SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE Eventia;
GO
--1
SELECT sku, nombre, precio_renta
FROM dbo.Articulo
WHERE activo = 1 AND precio_renta >= 100
ORDER BY precio_renta DESC;

--2
SELECT nombre, apellidos, telefono
FROM dbo.Cliente
WHERE nombre LIKE N'M%' OR apellidos LIKE N'%Garc%';

--3
SELECT folio, fecha_evento,
       DATENAME(WEEKDAY, fecha_evento) AS dia,
       DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), fecha_evento) AS dias_faltantes
FROM dbo.Reservacion
WHERE id_estado_reservacion <> 7   -- sin canceladas
  AND fecha_evento BETWEEN CAST(SYSDATETIME() AS DATE)
                       AND DATEADD(DAY, 30, CAST(SYSDATETIME() AS DATE))
ORDER BY fecha_evento;

--4
SELECT t.nombre AS tipo_evento,
       COUNT(*)           AS reservaciones,
       SUM(r.total)       AS importe,
       AVG(r.num_invitados) AS invitados_promedio
FROM dbo.Reservacion AS r
JOIN dbo.TipoEvento  AS t ON t.id_tipo_evento = r.id_tipo_evento
WHERE r.id_estado_reservacion <> 7
GROUP BY t.nombre
ORDER BY importe DESC;

--5
SELECT c.nombre + N' ' + c.apellidos AS cliente,
       COUNT(*)     AS reservaciones,
       SUM(r.total) AS total_reservado
FROM dbo.Cliente     AS c
JOIN dbo.Reservacion AS r ON r.id_cliente = c.id_cliente
WHERE r.id_estado_reservacion <> 7
GROUP BY c.id_cliente, c.nombre, c.apellidos
HAVING SUM(r.total) > 20000
ORDER BY total_reservado DESC;

--6
SELECT a.nombre,
       COUNT(DISTINCT d.id_reservacion) AS reservaciones,
       SUM(d.cantidad)                  AS piezas_rentadas
FROM dbo.DetalleReservacion AS d
JOIN dbo.Articulo           AS a ON a.id_articulo = d.id_articulo
GROUP BY a.nombre
HAVING COUNT(DISTINCT d.id_reservacion) >= 2;

--7
SELECT r.folio, c.nombre + N' ' + c.apellidos AS cliente, t.nombre AS tipo_evento,
       z.nombre AS zona, e.nombre AS estado, r.total
FROM dbo.Reservacion       AS r
INNER JOIN dbo.Cliente           AS c ON c.id_cliente            = r.id_cliente
INNER JOIN dbo.TipoEvento        AS t ON t.id_tipo_evento        = r.id_tipo_evento
INNER JOIN dbo.ZonaEntrega       AS z ON z.id_zona_entrega       = r.id_zona_entrega
INNER JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r.id_estado_reservacion
ORDER BY r.fecha_evento;

--8
SELECT a.sku, a.nombre
FROM dbo.Articulo AS a
LEFT JOIN dbo.DetalleReservacion AS d ON d.id_articulo = a.id_articulo
WHERE a.activo = 1 AND d.id_detalle_reservacion IS NULL;

--9
SELECT r.folio, c.nombre + N' ' + c.apellidos AS cliente, t.nombre AS tipo_evento,
       cat.nombre AS categoria, a.nombre AS articulo, d.cantidad, d.importe
FROM dbo.Reservacion        AS r
JOIN dbo.Cliente            AS c   ON c.id_cliente     = r.id_cliente
JOIN dbo.TipoEvento         AS t   ON t.id_tipo_evento = r.id_tipo_evento
JOIN dbo.DetalleReservacion AS d   ON d.id_reservacion = r.id_reservacion
JOIN dbo.Articulo           AS a   ON a.id_articulo    = d.id_articulo
JOIN dbo.Categoria          AS cat ON cat.id_categoria = a.id_categoria
WHERE r.id_estado_reservacion <> 7
ORDER BY r.folio, cat.nombre;

--10
SELECT r.folio, c.nombre + N' ' + c.apellidos AS cliente, p.tipo_pago, m.nombre AS metodo,
       p.monto, p.fecha_pago, e.nombre + N' ' + e.apellidos AS cobrado_por
FROM dbo.Pago        AS p
JOIN dbo.Reservacion AS r ON r.id_reservacion = p.id_reservacion
JOIN dbo.Cliente     AS c ON c.id_cliente     = r.id_cliente
JOIN dbo.MetodoPago  AS m ON m.id_metodo_pago = p.id_metodo_pago
JOIN dbo.Usuario     AS u ON u.id_usuario     = p.id_usuario
JOIN dbo.Empleado    AS e ON e.id_empleado    = u.id_empleado
ORDER BY p.fecha_pago;

--11
SELECT nombre, precio_renta
FROM dbo.Articulo
WHERE precio_renta > (SELECT AVG(precio_renta) FROM dbo.Articulo)
ORDER BY precio_renta DESC;

--12
SELECT r.id_cliente, r.folio, r.total
FROM dbo.Reservacion AS r
WHERE r.id_estado_reservacion <> 7
  AND r.total = (SELECT MAX(r2.total)
                 FROM dbo.Reservacion AS r2
                 WHERE r2.id_cliente = r.id_cliente
                   AND r2.id_estado_reservacion <> 7);

--13
SELECT a.nombre, a.precio_renta
FROM dbo.Articulo AS a
WHERE a.precio_renta > (SELECT AVG(a2.precio_renta)
                        FROM dbo.Articulo AS a2
                        WHERE a2.id_categoria = a.id_categoria);
--14
SELECT nombre + N' ' + apellidos AS nombre, telefono, 'Cliente' AS tipo FROM dbo.Cliente
UNION
SELECT razon_social, telefono, 'Proveedor' FROM dbo.Proveedor;

--15
SELECT id_cliente FROM dbo.Reservacion
INTERSECT
SELECT r.id_cliente
FROM dbo.Pago AS p
JOIN dbo.Reservacion AS r ON r.id_reservacion = p.id_reservacion
WHERE p.tipo_pago = 'Anticipo';

--16
SELECT id_articulo FROM dbo.Articulo
EXCEPT
SELECT id_articulo FROM dbo.DetalleReservacion;

--17
SELECT 'Ingreso' AS movimiento, fecha_pago AS fecha, monto
FROM dbo.Pago
WHERE tipo_pago IN ('Anticipo', 'Liquidacion', 'Cargo')
UNION ALL
SELECT 'Egreso (compra)', fecha_compra, total
FROM dbo.Compra
WHERE estado <> 'Cancelada'
ORDER BY fecha;

--18
SELECT a.sku, a.nombre, c.nombre AS categoria, a.precio_renta
FROM dbo.Articulo  AS a
JOIN dbo.Categoria AS c ON c.id_categoria = a.id_categoria
WHERE a.activo = 1
  AND (a.nombre LIKE N'%Tiffany%' OR a.sku LIKE 'MOB-%' OR c.nombre LIKE N'%Ilumin%')
ORDER BY c.nombre, a.nombre;

--19
SELECT r.folio, t.nombre AS tipo_evento, r.direccion_evento, r.fecha_evento, r.notas
FROM dbo.Reservacion AS r
JOIN dbo.TipoEvento  AS t ON t.id_tipo_evento = r.id_tipo_evento
WHERE r.direccion_evento LIKE N'%Salón%'
   OR r.direccion_evento LIKE N'%Terraza%'
   OR r.notas LIKE N'%am%'
ORDER BY r.fecha_evento;

--20
SELECT p.id_pago, r.folio, p.tipo_pago, p.monto,
       CONVERT(VARCHAR(10), p.fecha_pago, 103) AS fecha_formato
FROM dbo.Pago        AS p
JOIN dbo.Reservacion AS r ON r.id_reservacion = p.id_reservacion
WHERE p.tipo_pago IN ('Anticipo', 'Liquidacion')
  AND p.fecha_pago >= DATEADD(DAY, -30, SYSDATETIME())
  AND p.fecha_pago <= SYSDATETIME()
ORDER BY p.fecha_pago DESC;

--21
SELECT r.folio, c.nombre + N' ' + c.apellidos AS cliente, z.nombre AS zona,
       r.fecha_entrega, r.fecha_recoleccion
FROM dbo.Reservacion AS r
JOIN dbo.Cliente     AS c ON c.id_cliente      = r.id_cliente
JOIN dbo.ZonaEntrega AS z ON z.id_zona_entrega = r.id_zona_entrega
WHERE r.id_estado_reservacion <> 7
  AND r.fecha_entrega >= CAST(SYSDATETIME() AS DATETIME2(0))
  AND r.fecha_entrega <  DATEADD(DAY, 8, CAST(CAST(SYSDATETIME() AS DATE) AS DATETIME2(0)))
ORDER BY r.fecha_entrega;

--22
SELECT m.nombre AS metodo_pago,
       COUNT(p.id_pago) AS num_pagos,
       SUM(p.monto)     AS total_cobrado,
       AVG(p.monto)     AS ticket_promedio
FROM dbo.Pago       AS p
JOIN dbo.MetodoPago AS m ON m.id_metodo_pago = p.id_metodo_pago
WHERE p.tipo_pago IN ('Anticipo', 'Liquidacion', 'Cargo')
GROUP BY m.nombre
ORDER BY total_cobrado DESC;

--23
SELECT UPPER(CONCAT(c.nombre, N' ', c.apellidos)) AS cliente,
       c.telefono,
       COUNT(r.id_reservacion) AS total_reservaciones,
       ISNULL(SUM(r.total), 0) AS monto_total
FROM dbo.Cliente          AS c
LEFT JOIN dbo.Reservacion AS r ON r.id_cliente = c.id_cliente
                              AND r.id_estado_reservacion <> 7
WHERE c.activo = 1
GROUP BY c.id_cliente, c.nombre, c.apellidos, c.telefono
ORDER BY total_reservaciones DESC, cliente;

--24
SELECT e.nombre + N' ' + e.apellidos AS empleado,
       pu.nombre                        AS puesto,
       COUNT(ap.id_reservacion)         AS eventos_asignados
FROM dbo.Empleado                AS e
JOIN dbo.Puesto                  AS pu ON pu.id_puesto   = e.id_puesto
LEFT JOIN dbo.AsignacionPersonal AS ap ON ap.id_empleado = e.id_empleado
WHERE e.activo = 1
GROUP BY e.id_empleado, e.nombre, e.apellidos, pu.nombre
ORDER BY eventos_asignados DESC, empleado;

--25
SELECT c.nombre + N' ' + c.apellidos AS cliente, c.telefono
FROM dbo.Cliente AS c
WHERE c.id_cliente IN (
    SELECT r.id_cliente
    FROM dbo.Reservacion AS r
    WHERE r.id_estado_reservacion <> 7
      AND r.total > (SELECT AVG(total) FROM dbo.Reservacion WHERE id_estado_reservacion <> 7)
)
ORDER BY cliente;

--26
SELECT r.folio, c.nombre + N' ' + c.apellidos AS cliente,
       r.fecha_evento, e.nombre AS estado, r.total
FROM dbo.Reservacion       AS r
JOIN dbo.Cliente           AS c ON c.id_cliente            = r.id_cliente
JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r.id_estado_reservacion
ORDER BY r.fecha_evento DESC, r.id_reservacion DESC
OFFSET 0 ROWS FETCH NEXT 10 ROWS ONLY;
