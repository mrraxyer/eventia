SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   15_Pruebas.sql — Casos de prueba (§17 de la rúbrica)
   Requiere 01 a 13 y los datos demo. Cada caso corre en una transacción que
   se deshace: no deja datos (solo avanza los contadores IDENTITY).
   El último resultado es la tabla de casos: esperado, obtenido y si pasó.
   "esperado" es un patrón LIKE. Si algún caso falla, termina con THROW 50999.
   ===================================================================== */
USE Eventia;
GO
SET NOCOUNT ON;

DECLARE @t TABLE (n INT, tipo NVARCHAR(30), caso NVARCHAR(90), entrada NVARCHAR(120), esperado NVARCHAR(100), obtenido NVARCHAR(400));
DECLARE @o NVARCHAR(400), @n INT, @id INT, @x INT, @y INT;
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @evento DATE = DATEADD(DAY, 200, @hoy), @pasado DATE = DATEADD(DAY, -1, @hoy);
DECLARE @ini DATETIME2(0) = DATEADD(HOUR, 9, CAST(@evento AS DATETIME2(0)));
DECLARE @fin DATETIME2(0) = DATEADD(HOUR, 36, CAST(@evento AS DATETIME2(0)));
DECLARE @ini_pasado DATETIME2(0) = DATEADD(DAY, -201, @ini), @fin_pasado DATETIME2(0) = DATEADD(DAY, -201, @fin);
DECLARE @gerente  INT = (SELECT id_usuario FROM dbo.Usuario WHERE nombre_usuario = 'gerente1');
DECLARE @vendedor INT = (SELECT id_usuario FROM dbo.Usuario WHERE nombre_usuario = 'vendedor1');
DECLARE @cliente  INT = (SELECT id_cliente FROM dbo.Cliente WHERE telefono = '5587654301');
DECLARE @tipo     INT = (SELECT id_tipo_evento FROM dbo.TipoEvento WHERE nombre = N'Boda');
DECLARE @zona     INT = (SELECT id_zona_entrega FROM dbo.ZonaEntrega WHERE nombre = N'Centro');
DECLARE @metodo   INT = (SELECT id_metodo_pago FROM dbo.MetodoPago WHERE nombre = N'Efectivo');
DECLARE @silla    INT = (SELECT id_articulo FROM dbo.Articulo WHERE sku = 'MOB-SIL-TIF');
DECLARE @prov     INT = (SELECT id_proveedor FROM dbo.Proveedor WHERE rfc = 'MEC100101AB1');
DECLARE @art dbo.tt_DetalleArticulo, @muchas dbo.tt_DetalleArticulo, @paq dbo.tt_DetallePaquete, @ser dbo.tt_DetalleServicio,
        @compra dbo.tt_DetalleCompra, @personal dbo.tt_Personal, @conteo dbo.tt_Conteo;
INSERT INTO @art    VALUES (@silla, 10);
INSERT INTO @muchas VALUES (@silla, 100000);
INSERT INTO @compra VALUES (@silla, 7, 590.00);
INSERT INTO @personal SELECT id_empleado, N'Chofer' FROM dbo.Empleado WHERE telefono = '5512345615';

/* ---------- Operaciones correctas ---------- */
SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_IniciarSesion 'vendedor1', N'Eventia2026';
    SET @o = IIF((SELECT ultimo_acceso FROM dbo.Usuario WHERE id_usuario = @vendedor) IS NOT NULL, N'Acceso registrado', N'Sin acceso');
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (1, N'Correcta', N'Iniciar sesión', N'vendedor1 con su contraseña', N'Acceso registrado', @o);

EXEC sys.sp_set_session_context N'id_usuario', @gerente;

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_ClienteGuardar @nombre = N'Prueba', @apellidos = N'Alta', @telefono = '5500000001';
    SET @o = CONCAT(N'Filas nuevas: ', (SELECT COUNT(*) FROM dbo.Cliente WHERE telefono = '5500000001'));
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (2, N'Correcta', N'Alta de cliente', N'Tel. 5500000001', N'Filas nuevas: 1', @o);

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_ClienteGuardar @id_cliente = @cliente, @nombre = N'Editado', @apellidos = N'López García', @telefono = '5587654301';
    SET @o = (SELECT nombre FROM dbo.Cliente WHERE id_cliente = @cliente);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (3, N'Correcta', N'Edición de cliente', N'Nombre = Editado', N'Editado', @o);

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_ClienteCambiarActivo @cliente, 0;
    SET @o = (SELECT CONCAT(N'activo = ', activo) FROM dbo.Cliente WHERE id_cliente = @cliente);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (4, N'Correcta', N'Baja lógica: la fila se conserva', N'Cliente 5587654301', N'activo = 0', @o);

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_RegistrarReservacion @cliente, @tipo, @zona, @evento, @ini, @fin, N'Prueba 1', 10,
         @articulos = @art, @paquetes = @paq, @servicios = @ser;
    SELECT TOP (1) @id = id_reservacion FROM dbo.Reservacion ORDER BY id_reservacion DESC;
    SET @o = (SELECT CONCAT(N'Estado ', r.id_estado_reservacion, N', renglones ', COUNT(*)) FROM dbo.Reservacion AS r
              JOIN dbo.DetalleReservacion AS d ON d.id_reservacion = r.id_reservacion
              WHERE r.id_reservacion = @id AND r.direccion_evento = N'Prueba 1' GROUP BY r.id_estado_reservacion);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (5, N'Correcta', N'Registrar reservación (encabezado y detalle)', N'10 sillas Tiffany', N'Estado 1, renglones 1', @o);

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_RegistrarReservacion @cliente, @tipo, @zona, @evento, @ini, @fin, N'Prueba 2', 10,
         @articulos = @art, @paquetes = @paq, @servicios = @ser;
    SELECT TOP (1) @id = id_reservacion FROM dbo.Reservacion ORDER BY id_reservacion DESC;
    SET @x = dbo.fn_DisponibleArticulo(@silla, @ini, @fin, NULL);
    DECLARE @total DECIMAL(12,2) = (SELECT total FROM dbo.Reservacion WHERE id_reservacion = @id),
            @garantia DECIMAL(12,2) = (SELECT deposito_garantia FROM dbo.Reservacion WHERE id_reservacion = @id);
    EXEC dbo.usp_ConfirmarReservacion @id, @metodo, @total;
    SET @o = CONCAT(N'Disponibles bajan ', @x - dbo.fn_DisponibleArticulo(@silla, @ini, @fin, NULL));
    INSERT INTO @t VALUES (6, N'Correcta', N'Confirmar con anticipo aparta inventario', N'Anticipo = total', N'Disponibles bajan 10', @o);
    EXEC dbo.usp_RegistrarPago @id, 'Deposito', @metodo, @garantia;
    EXEC dbo.usp_LiquidarReservacion @id;
    SET @o = (SELECT CONCAT(N'Estado ', id_estado_reservacion, N', saldo ', dbo.fn_SaldoReservacion(@id)) FROM dbo.Reservacion WHERE id_reservacion = @id);
    INSERT INTO @t VALUES (7, N'Correcta', N'Pagar depósito y liquidar', N'Saldo y depósito completos', N'Estado 3, saldo 0.00', @o);
    SET @y = (SELECT id_vehiculo FROM dbo.Vehiculo WHERE placas = 'NLE-7788');
    EXEC dbo.usp_EntregarReservacion @id, @y, @personal;
    SET @x = (SELECT existencia_mantenimiento FROM dbo.Articulo WHERE id_articulo = @silla);
    INSERT INTO @conteo VALUES (@silla, 9, 1);
    EXEC dbo.usp_RegistrarRecoleccion @id, @conteo;
    SET @o = (SELECT CONCAT(N'Mantenimiento sube ', existencia_mantenimiento - @x) FROM dbo.Articulo WHERE id_articulo = @silla);
    INSERT INTO @t VALUES (8, N'Correcta', N'Entregar y recolectar con una pieza dañada', N'9 buenas, 1 dañada', N'Mantenimiento sube 1', @o);
    ROLLBACK;
END TRY BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO @t VALUES (8, N'Correcta', N'Flujo confirmar → recolectar', N'10 sillas', N'Sin error', CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
END CATCH;

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    SET @x = (SELECT existencia_total FROM dbo.Articulo WHERE id_articulo = @silla);
    EXEC dbo.usp_RegistrarCompra @prov, @compra, 1;
    SET @o = (SELECT CONCAT(N'Existencia sube ', existencia_total - @x) FROM dbo.Articulo WHERE id_articulo = @silla);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (9, N'Correcta', N'Compra recibida suma existencias', N'7 sillas Tiffany', N'Existencia sube 7', @o);

SET @o = N'';
BEGIN TRY
    EXEC dbo.usp_ReporteIngresos;
    SET @o = IIF(@@ROWCOUNT > 0, N'Con filas', N'Vacío');
END TRY BEGIN CATCH SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (10, N'Correcta', N'Reporte de ingresos', N'Sin filtros', N'Con filas', @o);

/* ---------- Validaciones ---------- */
SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; EXEC dbo.usp_ClienteGuardar @nombre = N'X', @apellidos = N'Y', @telefono = '5587654301'; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (11, N'Validación', N'Teléfono de cliente repetido', N'5587654301', N'50014:%', @o);

SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; EXEC dbo.usp_ClienteGuardar @nombre = N'X', @apellidos = N'Y', @telefono = '5500000002', @correo = N'sin-arroba'; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (12, N'Validación', N'Correo con formato inválido', N'sin-arroba', N'50012:%', @o);

SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; EXEC dbo.usp_RegistrarReservacion @cliente, @tipo, @zona, @pasado, @ini_pasado, @fin_pasado, N'Prueba', 10,
     @articulos = @art, @paquetes = @paq, @servicios = @ser; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (13, N'Validación', N'Evento en fecha pasada', N'Ayer', N'50133:%', @o);

SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; EXEC dbo.usp_RegistrarReservacion @cliente, @tipo, @zona, @evento, @ini, @fin, N'Prueba', 10, 20,
     @articulos = @art, @paquetes = @paq, @servicios = @ser; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (14, N'Validación', N'Descuento mayor a 10 % sin autorización', N'20 %', N'50138:%', @o);

SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; UPDATE dbo.Articulo SET precio_renta = -1 WHERE id_articulo = @silla; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (15, N'Validación', N'CHECK: precio negativo directo en la tabla', N'-1', N'547:%CK_Articulo_precio_renta%', @o);

SET @o = N'Sin error';
BEGIN TRY BEGIN TRAN; UPDATE dbo.Articulo SET sku = 'MOB-SIL-TIF' WHERE sku = 'MOB-MES-RED'; ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (16, N'Validación', N'UNIQUE: SKU repetido directo en la tabla', N'MOB-SIL-TIF', N'2627:%UQ_Articulo_sku%', @o);

/* ---------- Transacciones fallidas: no debe quedar nada a medias ---------- */
SET @x = (SELECT COUNT(*) FROM dbo.Reservacion); SET @o = N'Sin error';
BEGIN TRY EXEC dbo.usp_RegistrarReservacion @cliente, @tipo, @zona, @evento, @ini, @fin, N'Prueba', 10,
     @articulos = @muchas, @paquetes = @paq, @servicios = @ser;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': filas nuevas ', (SELECT COUNT(*) FROM dbo.Reservacion) - @x); END CATCH;
INSERT INTO @t VALUES (17, N'Transacción fallida', N'Existencia insuficiente', N'100,000 sillas', N'50139: filas nuevas 0', @o);

-- El encabezado se inserta bien y el detalle falla por la llave foránea: el ROLLBACK quita los dos.
SET @x = (SELECT COUNT(*) FROM dbo.Compra); SET @o = N'Sin error';
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.Compra (folio, id_proveedor, id_usuario) VALUES ('CO-PRUEBA', @prov, @gerente);
    INSERT INTO dbo.DetalleCompra (id_compra, id_articulo, cantidad, costo_unitario) VALUES (SCOPE_IDENTITY(), -1, 1, 10);
    COMMIT;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': filas nuevas ', (SELECT COUNT(*) FROM dbo.Compra) - @x); END CATCH;
INSERT INTO @t VALUES (18, N'Transacción fallida', N'Error intermedio entre encabezado y detalle', N'Artículo -1', N'547: filas nuevas 0', @o);

SET @id = (SELECT id_reservacion FROM dbo.Reservacion WHERE folio = 'EV-DEMO-0007'); SET @x = (SELECT COUNT(*) FROM dbo.Pago); SET @o = N'Sin error';
BEGIN TRY EXEC dbo.usp_CancelarReservacion @id, @metodo, N'Prueba';
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': pagos nuevos ', (SELECT COUNT(*) FROM dbo.Pago) - @x); END CATCH;
INSERT INTO @t VALUES (19, N'Transacción fallida', N'Cancelar un evento ya cerrado', N'EV-DEMO-0007', N'50210: pagos nuevos 0', @o);

/* ---------- Seguridad ---------- */
SET @o = N'Sin error';
BEGIN TRY EXEC dbo.usp_IniciarSesion 'inactivo1', N'Eventia2026';
END TRY BEGIN CATCH SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (20, N'Seguridad', N'Usuario desactivado', N'inactivo1', N'50001:%', @o);

SET @o = N'Sin error';
EXECUTE AS USER = N'eventia_ventas';
BEGIN TRY EXEC dbo.usp_ReporteIngresos;
END TRY BEGIN CATCH SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
REVERT;
INSERT INTO @t VALUES (21, N'Seguridad', N'Ventas no ve el reporte de ingresos', N'EXECUTE AS eventia_ventas', N'229:%', @o);

SET @o = N'Sin error';
SET @n = 0;
EXECUTE AS USER = N'eventia_almacen';
BEGIN TRY
    SET @n = (SELECT COUNT(*) FROM dbo.vw_InventarioDisponible); -- esta sí la puede leer
    SET @x = (SELECT COUNT(*) FROM dbo.vw_PagosPorReservacion);
END TRY BEGIN CATCH SET @o = CONCAT(ERROR_NUMBER(), IIF(@n > 0, N': ve inventario, no pagos', N': no pudo leer inventario')); END CATCH;
REVERT;
INSERT INTO @t VALUES (22, N'Seguridad', N'Almacén ve el inventario y no los pagos', N'EXECUTE AS eventia_almacen', N'229: ve inventario, no pagos', @o);

/* ---------- Triggers y auditoría ---------- */
SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    SET @x = (SELECT COUNT(*) FROM dbo.Auditoria WHERE campo = N'precio_renta');
    EXEC dbo.usp_AjustarPrecioArticulo @silla, 999.00;
    SET @o = CONCAT(N'Filas nuevas: ', (SELECT COUNT(*) FROM dbo.Auditoria WHERE campo = N'precio_renta') - @x);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (23, N'Trigger', N'Ajustar precio deja auditoría', N'Silla Tiffany a 999', N'Filas nuevas: 1', @o);

SET @o = N'';
BEGIN TRY
    BEGIN TRAN;
    SET @x = (SELECT COUNT(*) FROM dbo.HistorialEstadoReservacion);
    UPDATE dbo.Reservacion SET id_estado_reservacion = 7 WHERE folio IN ('EV-DEMO-0033', 'EV-DEMO-0036', 'EV-DEMO-0038');
    SET @o = CONCAT(N'Filas nuevas: ', (SELECT COUNT(*) FROM dbo.HistorialEstadoReservacion) - @x);
    ROLLBACK;
END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @o = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()); END CATCH;
INSERT INTO @t VALUES (24, N'Trigger', N'Historial con un UPDATE de varias filas', N'3 reservaciones a la vez', N'Filas nuevas: 3', @o);

/* ---------- Rol de solo consulta ---------- */
SELECT @o = N'', @n = 0;
EXECUTE AS USER = N'eventia_consulta';
BEGIN TRY
    SET @n = (SELECT COUNT(*) FROM dbo.vw_PagosPorReservacion); -- leer sí puede
    UPDATE dbo.Articulo SET nombre = nombre WHERE 1 = 0;
END TRY BEGIN CATCH SET @o = CONCAT(ERROR_NUMBER(), IIF(@n > 0, N': lee pero no modifica', N': no pudo leer')); END CATCH;
REVERT;
INSERT INTO @t VALUES (25, N'Seguridad', N'El rol de consulta lee y no modifica', N'EXECUTE AS eventia_consulta', N'229: lee pero no modifica', @o);

SELECT n, tipo, caso, entrada, esperado, obtenido, IIF(obtenido LIKE esperado, N'Sí', N'NO') AS paso FROM @t ORDER BY n;

IF (SELECT COUNT(*) FROM @t WHERE obtenido LIKE esperado) <> 25
    THROW 50999, N'Hay casos de prueba que no pasaron: revisa la tabla anterior.', 1;
PRINT N'Pruebas completas: 25 de 25.';
GO
