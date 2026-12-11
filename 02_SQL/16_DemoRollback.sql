SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   16_DemoRollback.sql · Demostración en clase: anticipo + subtotal en 0
   Dentro de una transacción se registra el anticipo de EV-DEMO-0033 y
   luego se intenta poner el subtotal en 0. CK_Reservacion_importes exige
   subtotal > 0, la instrucción falla y el CATCH hace ROLLBACK: no queda
   ni el pago ni el cambio a Confirmada. Se puede correr varias veces.
   --------------------------------------------------------------------- */
USE Eventia;
SET NOCOUNT ON;

DECLARE @usuario INT = (SELECT id_usuario FROM dbo.Usuario WHERE nombre_usuario = 'vendedor1');
EXEC sys.sp_set_session_context @key = N'id_usuario', @value = @usuario;

DECLARE @id INT = (SELECT id_reservacion FROM dbo.Reservacion WHERE folio = 'EV-DEMO-0033');
DECLARE @metodo INT = (SELECT TOP 1 id_metodo_pago FROM dbo.MetodoPago WHERE activo = 1 ORDER BY id_metodo_pago);
DECLARE @anticipo DECIMAL(12,2) = (SELECT ROUND(total * 0.30, 2) FROM dbo.Reservacion WHERE id_reservacion = @id);

PRINT N'--- Antes ---';
SELECT r.folio, e.nombre AS estado, r.subtotal, r.total,
       (SELECT COUNT(*) FROM dbo.Pago WHERE id_reservacion = r.id_reservacion) AS pagos
FROM dbo.Reservacion AS r JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r.id_estado_reservacion
WHERE r.id_reservacion = @id;

BEGIN TRY
    BEGIN TRAN;
        EXEC dbo.usp_ConfirmarReservacion @id_reservacion = @id, @id_metodo_pago = @metodo, @monto = @anticipo;
        PRINT N'1. Anticipo registrado y reservación Confirmada (aún sin COMMIT).';

        UPDATE dbo.Reservacion SET subtotal = 0 WHERE id_reservacion = @id;   -- viola CK_Reservacion_importes
        PRINT N'2. Esta línea no se imprime.';
    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    PRINT N'ROLLBACK por el error ' + CAST(ERROR_NUMBER() AS NVARCHAR(10)) + N': ' + ERROR_MESSAGE();
END CATCH;

PRINT N'--- Después: igual que antes ---';
SELECT r.folio, e.nombre AS estado, r.subtotal, r.total,
       (SELECT COUNT(*) FROM dbo.Pago WHERE id_reservacion = r.id_reservacion) AS pagos
FROM dbo.Reservacion AS r JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r.id_estado_reservacion
WHERE r.id_reservacion = @id;
