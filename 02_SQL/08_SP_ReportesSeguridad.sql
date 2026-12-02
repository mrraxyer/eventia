-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   08_SP_ReportesSeguridad.sql — Reportes, usuarios y auditoría
   Requiere 01 a 05. Se puede ejecutar varias veces (CREATE OR ALTER).
   ===================================================================== */
USE Eventia;
GO

/* =====================================================================
   REPORTES — solo lectura (error 50230). Todos los filtros son opcionales.
   Los rangos de fechas son inclusivos (@hasta cuenta el día completo).
   Ventas solo usa vw_MasRentados y usp_ReporteClientes (10_Seguridad.sql).
   ===================================================================== */

/* 1. Ingresos por mes y método de pago. Los depósitos no son ingreso (se
      devuelven) y van aparte; neto = ingresos - reembolsos. */
CREATE OR ALTER PROCEDURE dbo.usp_ReporteIngresos
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DATEFROMPARTS(YEAR(p.fecha_pago), MONTH(p.fecha_pago), 1) AS mes,
           m.nombre AS metodo,
           COUNT(*) AS pagos,
           SUM(IIF(p.tipo_pago IN ('Anticipo', 'Liquidacion', 'Cargo'), p.monto, 0)) AS ingresos,
           SUM(IIF(p.tipo_pago = 'Reembolso', p.monto, 0)) AS reembolsos,
           SUM(IIF(p.tipo_pago IN ('Anticipo', 'Liquidacion', 'Cargo'), p.monto, 0))
             - SUM(IIF(p.tipo_pago = 'Reembolso', p.monto, 0)) AS neto,
           SUM(IIF(p.tipo_pago = 'Deposito', p.monto, 0)) AS depositos_recibidos,
           SUM(IIF(p.tipo_pago = 'DevolucionDeposito', p.monto, 0)) AS depositos_devueltos
    FROM dbo.Pago       AS p
    JOIN dbo.MetodoPago AS m ON m.id_metodo_pago = p.id_metodo_pago
    WHERE (@desde IS NULL OR p.fecha_pago >= @desde)
      AND (@hasta IS NULL OR p.fecha_pago < DATEADD(DAY, 1, CAST(@hasta AS DATETIME2(0))))
    GROUP BY DATEFROMPARTS(YEAR(p.fecha_pago), MONTH(p.fecha_pago), 1), m.nombre
    ORDER BY mes, metodo;
END;
GO

/* 3a. Fechas con más reservaciones (no canceladas). */
CREATE OR ALTER PROCEDURE dbo.usp_ReporteFechasDemanda
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (20)
           r.fecha_evento,
           FORMAT(r.fecha_evento, 'dddd', 'es-MX') AS dia,
           COUNT(*) AS reservaciones,
           SUM(r.num_invitados) AS invitados,
           SUM(r.total) AS importe
    FROM dbo.Reservacion AS r
    WHERE r.id_estado_reservacion <> 7
      AND (@desde IS NULL OR r.fecha_evento >= @desde)
      AND (@hasta IS NULL OR r.fecha_evento <= @hasta)
    GROUP BY r.fecha_evento
    ORDER BY reservaciones DESC, invitados DESC, r.fecha_evento;
END;
GO

/* ---------------------------------------------------------------------
   3b. Artículos que se agotan: días del rango en que fn_DisponibleArticulo
   da 0 o menos (lo apartado alcanzó o pasó a las piezas operativas).
   Máximo 92 días por consulta (una llamada por artículo y día).
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_ReporteArticulosAgotados
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @desde = ISNULL(@desde, CAST(SYSDATETIME() AS DATE));
    SET @hasta = ISNULL(@hasta, DATEADD(DAY, 30, @desde));
    IF @hasta < @desde OR DATEDIFF(DAY, @desde, @hasta) > 92
        THROW 50230, N'Elige un rango de hasta 92 días con la fecha final después de la inicial.', 1;

    WITH dias AS (
        SELECT @desde AS dia
        UNION ALL
        SELECT DATEADD(DAY, 1, dia) FROM dias WHERE dia < @hasta
    ),
    disponibilidad AS (
        SELECT a.id_articulo, d.dia,
               dbo.fn_DisponibleArticulo(a.id_articulo, CAST(d.dia AS DATETIME2(0)), DATEADD(DAY, 1, CAST(d.dia AS DATETIME2(0))), NULL) AS disponibles
        FROM dbo.Articulo AS a
        CROSS JOIN dias AS d
        WHERE a.activo = 1
    )
    SELECT a.sku, a.nombre AS articulo, c.nombre AS categoria,
           a.existencia_total - a.existencia_mantenimiento AS operativas,
           COUNT(*) AS dias_agotado,
           MIN(x.dia) AS primer_dia,
           MIN(x.disponibles) AS menor_disponibilidad
    FROM disponibilidad AS x
    JOIN dbo.Articulo  AS a ON a.id_articulo = x.id_articulo
    JOIN dbo.Categoria AS c ON c.id_categoria = a.id_categoria
    WHERE x.disponibles <= 0
    GROUP BY a.sku, a.nombre, c.nombre, a.existencia_total, a.existencia_mantenimiento
    ORDER BY dias_agotado DESC, menor_disponibilidad
    OPTION (MAXRECURSION 100);
END;
GO

/* 4. Pérdidas por daños y faltantes por categoría (según la fecha de recolección).
      valor = piezas × costo de reposición actual; cobrado = cargos de la recolección. */
CREATE OR ALTER PROCEDURE dbo.usp_ReportePerdidas
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.nombre AS categoria,
           SUM(d.cantidad_faltante) AS faltantes,
           SUM(d.cantidad_danada) AS danadas,
           SUM(d.cantidad_faltante * a.costo_reposicion) AS valor_faltantes,
           SUM(d.cantidad_danada * a.costo_reposicion) AS valor_danadas,
           SUM((d.cantidad_faltante + d.cantidad_danada) * a.costo_reposicion) AS valor_total,
           SUM(d.cargo) AS cargos_cobrados
    FROM dbo.DetalleRecoleccion AS d
    JOIN dbo.Recoleccion        AS rc ON rc.id_recoleccion = d.id_recoleccion
    JOIN dbo.Articulo           AS a  ON a.id_articulo     = d.id_articulo
    JOIN dbo.Categoria          AS c  ON c.id_categoria    = a.id_categoria
    WHERE (d.cantidad_faltante > 0 OR d.cantidad_danada > 0)
      AND (@desde IS NULL OR rc.fecha_recoleccion >= @desde)
      AND (@hasta IS NULL OR rc.fecha_recoleccion < DATEADD(DAY, 1, CAST(@hasta AS DATETIME2(0))))
    GROUP BY c.nombre
    ORDER BY valor_total DESC;
END;
GO

/* 5. Clientes con su clasificación (fn_ClasificacionCliente). */
CREATE OR ALTER PROCEDURE dbo.usp_ReporteClientes
    @clasificacion NVARCHAR(10) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT x.cliente, x.telefono, x.reservaciones, x.total_gastado, x.ultimo_evento, x.clasificacion
    FROM (
        SELECT c.nombre + N' ' + c.apellidos AS cliente,
               c.telefono,
               (SELECT COUNT(*) FROM dbo.Reservacion AS r WHERE r.id_cliente = c.id_cliente AND r.id_estado_reservacion <> 7) AS reservaciones,
               dbo.fn_TotalGastadoCliente(c.id_cliente) AS total_gastado,
               (SELECT MAX(r.fecha_evento) FROM dbo.Reservacion AS r WHERE r.id_cliente = c.id_cliente AND r.id_estado_reservacion <> 7) AS ultimo_evento,
               dbo.fn_ClasificacionCliente(c.id_cliente) AS clasificacion
        FROM dbo.Cliente AS c
        WHERE c.activo = 1
    ) AS x
    WHERE @clasificacion IS NULL OR x.clasificacion = @clasificacion
    ORDER BY x.total_gastado DESC, x.reservaciones DESC;
END;
GO

/* 6. Actividad por empleado en el rango: reservaciones que registró (por su
      usuario), eventos en los que trabajó (AsignacionPersonal) y pagos que cobró. */
CREATE OR ALTER PROCEDURE dbo.usp_ReporteActividadEmpleados
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ini DATETIME2(0) = ISNULL(CAST(@desde AS DATETIME2(0)), '19000101'),
            @fin DATETIME2(0) = ISNULL(DATEADD(DAY, 1, CAST(@hasta AS DATETIME2(0))), '99991231');

    SELECT e.nombre + N' ' + e.apellidos AS empleado,
           p.nombre AS puesto,
           ISNULL(reg.total, 0) AS reservaciones_registradas,
           ISNULL(reg.importe, 0) AS importe_registrado,
           ISNULL(ev.total, 0) AS eventos_atendidos,
           ISNULL(pg.total, 0) AS pagos_cobrados
    FROM dbo.Empleado    AS e
    JOIN dbo.Puesto      AS p ON p.id_puesto   = e.id_puesto
    LEFT JOIN dbo.Usuario AS u ON u.id_empleado = e.id_empleado
    OUTER APPLY (SELECT COUNT(*) AS total, SUM(r.total) AS importe FROM dbo.Reservacion AS r
                 WHERE r.id_usuario_registra = u.id_usuario AND r.fecha_registro >= @ini AND r.fecha_registro < @fin) AS reg
    OUTER APPLY (SELECT COUNT(*) AS total FROM dbo.AsignacionPersonal AS ap
                 JOIN dbo.Reservacion AS r ON r.id_reservacion = ap.id_reservacion
                 WHERE ap.id_empleado = e.id_empleado AND r.id_estado_reservacion <> 7
                   AND r.fecha_evento >= CAST(@ini AS DATE) AND r.fecha_evento < CAST(@fin AS DATE)) AS ev
    OUTER APPLY (SELECT COUNT(*) AS total FROM dbo.Pago AS pa
                 WHERE pa.id_usuario = u.id_usuario AND pa.fecha_pago >= @ini AND pa.fecha_pago < @fin) AS pg
    WHERE e.activo = 1
    ORDER BY reservaciones_registradas DESC, eventos_atendidos DESC, empleado;
END;
GO

/* =====================================================================
   SEGURIDAD — solo Administrador. Errores 50220–50229.
   Las contraseñas solo entran (se guardan como HASHBYTES SHA2_256 sobre
   NVARCHAR, igual que usp_IniciarSesion); ningún SP las devuelve.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_UsuarioListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT u.id_usuario, u.nombre_usuario,
           e.nombre + N' ' + e.apellidos AS empleado,
           (SELECT STRING_AGG(r.nombre, N', ') WITHIN GROUP (ORDER BY r.nombre)
            FROM dbo.UsuarioRol AS ur JOIN dbo.Rol AS r ON r.id_rol = ur.id_rol
            WHERE ur.id_usuario = u.id_usuario) AS roles,
           u.ultimo_acceso, u.activo
    FROM dbo.Usuario  AS u
    JOIN dbo.Empleado AS e ON e.id_empleado = u.id_empleado
    WHERE (@solo_activos = 0 OR u.activo = 1)
      AND (u.nombre_usuario LIKE @patron OR (e.nombre + N' ' + e.apellidos) COLLATE Modern_Spanish_CI_AI LIKE @patron)
    ORDER BY u.nombre_usuario;
END;
GO

/* Sin la contraseña: solo datos y roles (ids separados por comas). */
CREATE OR ALTER PROCEDURE dbo.usp_UsuarioObtener
    @id_usuario INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario)
        THROW 50226, N'El usuario ya no existe.', 1;

    SELECT u.id_usuario, u.id_empleado, u.nombre_usuario, u.activo,
           (SELECT STRING_AGG(CAST(id_rol AS VARCHAR(10)), ',') FROM dbo.UsuarioRol WHERE id_usuario = u.id_usuario) AS roles
    FROM dbo.Usuario AS u
    WHERE u.id_usuario = @id_usuario;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_RolListar
AS
BEGIN
    SET NOCOUNT ON;
    SELECT id_rol, nombre, descripcion FROM dbo.Rol ORDER BY id_rol;
END;
GO

/* Empleados activos sin usuario (más el del usuario que se edita) para el combo del alta. */
CREATE OR ALTER PROCEDURE dbo.usp_EmpleadoListarSinUsuario
    @id_usuario INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT e.id_empleado, e.nombre + N' ' + e.apellidos + N'  ·  ' + p.nombre AS empleado
    FROM dbo.Empleado AS e
    JOIN dbo.Puesto   AS p ON p.id_puesto = e.id_puesto
    WHERE e.activo = 1
      AND NOT EXISTS (SELECT 1 FROM dbo.Usuario AS u WHERE u.id_empleado = e.id_empleado AND u.id_usuario <> ISNULL(@id_usuario, 0))
    ORDER BY e.nombre, e.apellidos;
END;
GO

/* ---------------------------------------------------------------------
   usp_UsuarioGuardar — errores 50220–50226
   Alta (@id_usuario NULL): requiere contraseña (mínimo 8) y se guarda su hash.
   Edición: cambia empleado, nombre y roles; la contraseña se cambia solo con
   usp_UsuarioRestablecerContrasena. Roles (tt_Ids) se reemplazan completos.
   Un administrador no puede quitarse a sí mismo el rol Administrador.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_UsuarioGuardar
    @id_usuario     INT           = NULL,
    @id_empleado    INT,
    @nombre_usuario VARCHAR(50),
    @contrasena     NVARCHAR(128) = NULL,
    @roles          dbo.tt_Ids READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @yo INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @nombre_usuario = LOWER(NULLIF(LTRIM(RTRIM(@nombre_usuario)), ''));

    IF @nombre_usuario IS NULL OR LEN(@nombre_usuario) NOT BETWEEN 4 AND 30 OR @nombre_usuario LIKE '%[^a-z0-9._]%'
        THROW 50220, N'El usuario debe tener de 4 a 30 caracteres: letras sin acentos, números, punto o guion bajo.', 1;
    IF @id_usuario IS NULL AND (@contrasena IS NULL OR LEN(@contrasena) < 8)
        THROW 50221, N'La contraseña debe tener al menos 8 caracteres.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Empleado WHERE id_empleado = @id_empleado AND activo = 1)
        THROW 50222, N'Elige un empleado activo.', 1;
    IF NOT EXISTS (SELECT 1 FROM @roles)
        THROW 50223, N'Asigna al menos un rol.', 1;
    IF EXISTS (SELECT 1 FROM @roles AS x WHERE NOT EXISTS (SELECT 1 FROM dbo.Rol WHERE id_rol = x.id))
        THROW 50223, N'Uno de los roles no existe.', 1;
    IF @id_usuario IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario)
        THROW 50226, N'El usuario ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Usuario WHERE nombre_usuario = @nombre_usuario AND id_usuario <> ISNULL(@id_usuario, 0))
        THROW 50224, N'Ya existe un usuario con ese nombre.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_empleado = @id_empleado AND id_usuario <> ISNULL(@id_usuario, 0))
        THROW 50224, N'Ese empleado ya tiene usuario.', 1;
    IF @id_usuario = @yo
       AND EXISTS (SELECT 1 FROM dbo.UsuarioRol AS ur JOIN dbo.Rol AS r ON r.id_rol = ur.id_rol
                   WHERE ur.id_usuario = @yo AND r.nombre = N'Administrador')
       AND NOT EXISTS (SELECT 1 FROM @roles AS x JOIN dbo.Rol AS r ON r.id_rol = x.id WHERE r.nombre = N'Administrador')
        THROW 50225, N'No puedes quitarte a ti mismo el rol Administrador.', 1;

    BEGIN TRY
        BEGIN TRAN;
        IF @id_usuario IS NULL
        BEGIN
            INSERT INTO dbo.Usuario (id_empleado, nombre_usuario, contrasena_hash)
            VALUES (@id_empleado, @nombre_usuario, HASHBYTES('SHA2_256', @contrasena));
            SET @id_usuario = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Usuario SET id_empleado = @id_empleado, nombre_usuario = @nombre_usuario
            WHERE id_usuario = @id_usuario;

        DELETE FROM dbo.UsuarioRol WHERE id_usuario = @id_usuario AND id_rol NOT IN (SELECT id FROM @roles);
        INSERT INTO dbo.UsuarioRol (id_usuario, id_rol)
        SELECT @id_usuario, x.id FROM @roles AS x
        WHERE NOT EXISTS (SELECT 1 FROM dbo.UsuarioRol WHERE id_usuario = @id_usuario AND id_rol = x.id);
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50224, N'Ya existe un usuario con ese nombre o para ese empleado.', 1;
        THROW;
    END CATCH;

    SELECT @id_usuario AS id_usuario;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_UsuarioCambiarActivo
    @id_usuario INT,
    @activo     BIT
AS
BEGIN
    SET NOCOUNT ON;
    IF @activo = 0 AND @id_usuario = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT)
        THROW 50225, N'No puedes desactivar tu propio usuario.', 1;
    UPDATE dbo.Usuario SET activo = @activo WHERE id_usuario = @id_usuario;
    IF @@ROWCOUNT = 0 THROW 50226, N'El usuario ya no existe.', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_UsuarioRestablecerContrasena
    @id_usuario INT,
    @contrasena NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;
    IF @contrasena IS NULL OR LEN(@contrasena) < 8
        THROW 50221, N'La contraseña debe tener al menos 8 caracteres.', 1;
    UPDATE dbo.Usuario SET contrasena_hash = HASHBYTES('SHA2_256', @contrasena) WHERE id_usuario = @id_usuario;
    IF @@ROWCOUNT = 0 THROW 50226, N'El usuario ya no existe.', 1;
END;
GO

/* Auditoría: solo lectura, filtros opcionales, las 1,000 más recientes. */
CREATE OR ALTER PROCEDURE dbo.usp_AuditoriaListar
    @tabla      NVARCHAR(60) = NULL,
    @operacion  VARCHAR(6)   = NULL,
    @id_usuario INT          = NULL,
    @desde      DATE         = NULL,
    @hasta      DATE         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1000)
           a.fecha, a.tabla_afectada, a.operacion, a.id_registro, a.campo,
           a.valor_anterior, a.valor_nuevo,
           ISNULL(u.nombre_usuario, N'(sin usuario de la app)') AS usuario,
           a.usuario_bd
    FROM dbo.Auditoria   AS a
    LEFT JOIN dbo.Usuario AS u ON u.id_usuario = a.id_usuario
    WHERE (@tabla IS NULL OR a.tabla_afectada = @tabla)
      AND (@operacion IS NULL OR a.operacion = @operacion)
      AND (@id_usuario IS NULL OR a.id_usuario = @id_usuario)
      AND (@desde IS NULL OR a.fecha >= @desde)
      AND (@hasta IS NULL OR a.fecha < DATEADD(DAY, 1, CAST(@hasta AS DATETIME2(0))))
    ORDER BY a.fecha DESC, a.id_auditoria DESC;
END;
GO

/* Tablas que aparecen en Auditoria (para el filtro). */
CREATE OR ALTER PROCEDURE dbo.usp_AuditoriaTablas
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT tabla_afectada FROM dbo.Auditoria ORDER BY tabla_afectada;
END;
GO
