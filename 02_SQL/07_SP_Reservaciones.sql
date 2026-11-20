-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   07_SP_Reservaciones.sql — Reservaciones y su flujo (pagos, entrega, recolección, cierre, cancelación)
   Requiere 01 a 05. Se puede ejecutar varias veces (CREATE OR ALTER).
   ===================================================================== */
USE Eventia;
GO

/* =====================================================================
   RESERVACIONES — errores 50130–50149 (50150 autorización de descuento).
   Registrar deja la reservación Pendiente (no aparta inventario);
   Confirmar cobra el anticipo, vuelve a revisar disponibilidad y la pasa
   a Confirmada (sí aparta). Ambos toman el candado de aplicación
   'Eventia_Inventario' dentro de su transacción para que dos usuarios no
   vendan las mismas piezas al mismo tiempo.
   ===================================================================== */

/* Parámetros que la pantalla necesita para calcular el resumen antes de guardar. */
CREATE OR ALTER PROCEDURE dbo.usp_ConfiguracionReservacion
AS
BEGIN
    SET NOCOUNT ON;
    SELECT dbo.fn_Configuracion('ANTICIPO_MIN_PCT')      AS anticipo_min_pct,
           dbo.fn_Configuracion('DESCUENTO_SIN_AUT_PCT') AS descuento_sin_aut_pct,
           dbo.fn_Configuracion('DEPOSITO_PCT')          AS deposito_pct,
           dbo.fn_Configuracion('DIAS_MAX_ANTICIPACION') AS dias_max_anticipacion;
END;
GO

/* ---------------------------------------------------------------------
   usp_AutorizarDescuento — error 50150
   Valida usuario y contraseña de quien autoriza un descuento mayor al
   permitido. Debe ser Gerente o Administrador, activo y con empleado
   activo. Devuelve su id (la app lo manda como @id_usuario_autoriza).
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_AutorizarDescuento
    @nombre_usuario VARCHAR(30),
    @contrasena     NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @id_usuario INT;

    SELECT @id_usuario = u.id_usuario
    FROM dbo.Usuario  AS u
    JOIN dbo.Empleado AS e ON e.id_empleado = u.id_empleado
    WHERE u.nombre_usuario  = @nombre_usuario
      AND u.contrasena_hash = HASHBYTES('SHA2_256', @contrasena)
      AND u.activo = 1 AND e.activo = 1
      AND EXISTS (SELECT 1 FROM dbo.UsuarioRol AS ur JOIN dbo.Rol AS r ON r.id_rol = ur.id_rol
                  WHERE ur.id_usuario = u.id_usuario AND r.nombre IN (N'Gerente', N'Administrador'));

    IF @id_usuario IS NULL
        THROW 50150, N'No se pudo autorizar: revisa usuario y contraseña; debe ser de un Gerente o Administrador.', 1;

    SELECT u.id_usuario, e.nombre + N' ' + e.apellidos AS nombre
    FROM dbo.Usuario AS u JOIN dbo.Empleado AS e ON e.id_empleado = u.id_empleado
    WHERE u.id_usuario = @id_usuario;
END;
GO

/* Paquetes activos con cuántos caben en el rango: el mínimo, entre sus
   artículos, de disponibles / piezas por paquete. */
CREATE OR ALTER PROCEDURE dbo.usp_PaqueteListarParaReservacion
    @desde DATETIME2(0),
    @hasta DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.id_paquete,
           p.nombre AS paquete,
           p.precio,
           d.disponibles
    FROM dbo.Paquete AS p
    OUTER APPLY (
        SELECT MIN(dbo.fn_DisponibleArticulo(pa.id_articulo, @desde, @hasta, NULL) / pa.cantidad) AS disponibles
        FROM dbo.PaqueteArticulo AS pa
        WHERE pa.id_paquete = p.id_paquete
    ) AS d
    WHERE p.activo = 1
    ORDER BY p.nombre;
END;
GO

/* Servicios activos con el personal libre del puesto que los presta en el
   rango (activos del puesto menos los asignados a eventos que apartan).
   personal = NULL si el servicio no requiere personal propio. */
CREATE OR ALTER PROCEDURE dbo.usp_ServicioListarParaReservacion
    @desde DATETIME2(0),
    @hasta DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT s.id_servicio,
           s.nombre + N' (por ' + s.unidad + N')' AS servicio,
           s.precio,
           CASE WHEN s.id_puesto IS NULL THEN NULL ELSE (
               SELECT COUNT(*)
               FROM dbo.Empleado AS e
               WHERE e.id_puesto = s.id_puesto AND e.activo = 1
                 AND NOT EXISTS (
                     SELECT 1
                     FROM dbo.AsignacionPersonal AS ap
                     JOIN dbo.Reservacion        AS r  ON r.id_reservacion = ap.id_reservacion
                     JOIN dbo.EstadoReservacion  AS er ON er.id_estado_reservacion = r.id_estado_reservacion
                     WHERE ap.id_empleado = e.id_empleado AND er.aparta_inventario = 1
                       AND r.fecha_entrega < @hasta AND r.fecha_recoleccion > @desde)
           ) END AS disponibles
    FROM dbo.Servicio AS s
    WHERE s.activo = 1
    ORDER BY s.nombre;
END;
GO

/* ---------------------------------------------------------------------
   usp_ReservacionListar
   Filtros combinables (todos opcionales) y paginación. total_filas trae
   el total sin paginar para mostrar "Página x de y".
   @desde/@hasta filtran por fecha del evento (inclusive).
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_ReservacionListar
    @filtro         NVARCHAR(100) = NULL,
    @id_estado      INT           = NULL,
    @desde          DATE          = NULL,
    @hasta          DATE          = NULL,
    @id_tipo_evento INT           = NULL,
    @pagina         INT           = 1,
    @tamano         INT           = 50
AS
BEGIN
    SET NOCOUNT ON;
    IF @pagina IS NULL OR @pagina < 1 SET @pagina = 1;
    IF @tamano IS NULL OR @tamano NOT BETWEEN 1 AND 200 SET @tamano = 50;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT r.id_reservacion,
           r.folio,
           c.nombre + N' ' + c.apellidos AS cliente,
           t.nombre AS tipo_evento,
           r.fecha_evento,
           r.id_estado_reservacion,
           e.nombre AS estado,
           r.total,
           s.saldo,
           COUNT(*) OVER () AS total_filas
    FROM dbo.Reservacion         AS r
    JOIN dbo.Cliente             AS c ON c.id_cliente            = r.id_cliente
    JOIN dbo.TipoEvento          AS t ON t.id_tipo_evento        = r.id_tipo_evento
    JOIN dbo.EstadoReservacion   AS e ON e.id_estado_reservacion = r.id_estado_reservacion
    JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion        = r.id_reservacion
    WHERE (@id_estado IS NULL OR r.id_estado_reservacion = @id_estado)
      AND (@id_tipo_evento IS NULL OR r.id_tipo_evento = @id_tipo_evento)
      AND (@desde IS NULL OR r.fecha_evento >= @desde)
      AND (@hasta IS NULL OR r.fecha_evento <= @hasta)
      AND (r.folio LIKE @patron
           OR (c.nombre + N' ' + c.apellidos) COLLATE Modern_Spanish_CI_AI LIKE @patron
           OR c.telefono LIKE @patron)
    ORDER BY r.fecha_evento DESC, r.id_reservacion DESC
    OFFSET (@pagina - 1) * @tamano ROWS FETCH NEXT @tamano ROWS ONLY;
END;
GO

/* ---------------------------------------------------------------------
   usp_ValidarDisponibilidad — error 50139
   Recibe cuántas piezas de cada artículo se necesitan (sueltas + dentro de
   paquetes, ya sumadas) y lanza THROW nombrando el primer artículo que no
   alcanza en el rango. La usan Registrar y Confirmar dentro de su transacción.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_ValidarDisponibilidad
    @necesario              dbo.tt_DetalleArticulo READONLY,
    @desde                  DATETIME2(0),
    @hasta                  DATETIME2(0),
    @id_reservacion_excluir INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @nombre NVARCHAR(100), @pide INT, @hay INT;

    SELECT TOP (1) @nombre = a.nombre, @pide = n.cantidad, @hay = x.disponibles
    FROM @necesario   AS n
    JOIN dbo.Articulo AS a ON a.id_articulo = n.id_articulo
    CROSS APPLY (SELECT dbo.fn_DisponibleArticulo(n.id_articulo, @desde, @hasta, @id_reservacion_excluir) AS disponibles) AS x
    WHERE n.cantidad > x.disponibles
    ORDER BY a.nombre;

    IF @nombre IS NOT NULL
    BEGIN
        DECLARE @msg NVARCHAR(2048) = CONCAT(N'No hay suficientes "', REPLACE(@nombre, N'%', N'%%'), N'": se necesitan ', @pide,
            N' y hay ', IIF(@hay < 0, 0, @hay), N' disponibles del ', CONVERT(CHAR(10), @desde, 103),
            N' al ', CONVERT(CHAR(10), @hasta, 103), N'.');
        THROW 50139, @msg, 1;
    END;
END;
GO

/* ---------------------------------------------------------------------
   usp_RegistrarReservacion — errores 50130–50140
   Encabezado + tres tipos tabla en UNA transacción:
   1. Valida sesión, cliente, catálogos, fechas, invitados, renglones,
      descuento y autorización.
   2. Toma el candado de inventario y valida disponibilidad de cada artículo
      (sueltos + los que vienen en paquetes) con fn_DisponibleArticulo.
   3. Genera el folio EV-AAAA-NNNN, inserta el encabezado (Pendiente) con
      subtotal, flete de la zona y depósito según Configuracion, e inserta
      los detalles copiando el precio vigente.
   Devuelve id_reservacion y folio. Cualquier falla: ROLLBACK y THROW.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarReservacion
    @id_cliente          INT,
    @id_tipo_evento      INT,
    @id_zona_entrega     INT,
    @fecha_evento        DATE,
    @fecha_entrega       DATETIME2(0),
    @fecha_recoleccion   DATETIME2(0),
    @direccion_evento    NVARCHAR(300),
    @num_invitados       INT,
    @descuento_pct       DECIMAL(5,2)  = 0,
    @id_usuario_autoriza INT           = NULL,
    @notas               NVARCHAR(600) = NULL,
    @articulos           dbo.tt_DetalleArticulo READONLY,
    @paquetes            dbo.tt_DetallePaquete  READONLY,
    @servicios           dbo.tt_DetalleServicio READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(2048), @hoy DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @direccion_evento = NULLIF(LTRIM(RTRIM(@direccion_evento)), N'');
    SET @notas            = NULLIF(LTRIM(RTRIM(@notas)), N'');
    SET @descuento_pct    = ISNULL(@descuento_pct, 0);

    DECLARE @limite_desc DECIMAL(12,2) = dbo.fn_Configuracion('DESCUENTO_SIN_AUT_PCT'),
            @deposito_pct DECIMAL(12,2) = dbo.fn_Configuracion('DEPOSITO_PCT'),
            @dias_max     DECIMAL(12,2) = dbo.fn_Configuracion('DIAS_MAX_ANTICIPACION');
    IF @limite_desc IS NULL OR @deposito_pct IS NULL OR @dias_max IS NULL
        THROW 50140, N'Faltan parámetros en Configuracion (DESCUENTO_SIN_AUT_PCT, DEPOSITO_PCT, DIAS_MAX_ANTICIPACION).', 1;

    -- 1. Validaciones que no dependen del inventario --------------------------
    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50130, N'No hay un usuario válido en la sesión.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Cliente WHERE id_cliente = @id_cliente AND activo = 1)
        THROW 50131, N'Elige un cliente activo.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.TipoEvento WHERE id_tipo_evento = @id_tipo_evento AND activo = 1)
        THROW 50132, N'Elige un tipo de evento activo.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.ZonaEntrega WHERE id_zona_entrega = @id_zona_entrega AND activo = 1)
        THROW 50132, N'Elige una zona de entrega activa.', 1;

    IF @fecha_evento IS NULL OR @fecha_entrega IS NULL OR @fecha_recoleccion IS NULL OR @fecha_evento < @hoy
        THROW 50133, N'La fecha del evento no puede ser anterior a hoy.', 1;
    IF CAST(@fecha_entrega AS DATE) < @hoy
        THROW 50133, N'La entrega no puede ser en una fecha pasada.', 1;
    IF @fecha_entrega >= @fecha_recoleccion
        THROW 50133, N'La recolección debe ser después de la entrega.', 1;
    IF CAST(@fecha_entrega AS DATE) > @fecha_evento OR CAST(@fecha_recoleccion AS DATE) < @fecha_evento
        THROW 50133, N'El evento debe quedar entre la entrega y la recolección.', 1;
    IF DATEDIFF(DAY, @hoy, @fecha_evento) > @dias_max
    BEGIN
        SET @msg = CONCAT(N'Solo se reserva con hasta ', CAST(@dias_max AS INT), N' días de anticipación.');
        THROW 50134, @msg, 1;
    END;

    IF @num_invitados IS NULL OR @num_invitados <= 0
        THROW 50135, N'Escribe cuántos invitados habrá.', 1;
    IF @direccion_evento IS NULL OR LEN(@direccion_evento) > 250 OR LEN(@notas) > 500
        THROW 50135, N'Escribe la dirección del evento (hasta 250 caracteres; notas hasta 500).', 1;

    IF NOT EXISTS (SELECT 1 FROM @articulos) AND NOT EXISTS (SELECT 1 FROM @paquetes) AND NOT EXISTS (SELECT 1 FROM @servicios)
        THROW 50136, N'Agrega al menos un artículo, paquete o servicio.', 1;
    IF EXISTS (SELECT 1 FROM @articulos WHERE cantidad <= 0)
       OR EXISTS (SELECT 1 FROM @paquetes WHERE cantidad <= 0)
       OR EXISTS (SELECT 1 FROM @servicios WHERE cantidad <= 0)
        THROW 50136, N'Las cantidades deben ser mayores que cero.', 1;

    -- Renglones que no existen o están inactivos: se nombra el primero.
    SELECT TOP (1) @msg = CONCAT(N'Ya no se puede rentar "', REPLACE(x.nombre, N'%', N'%%'), N'": está inactivo.')
    FROM (SELECT a.nombre FROM @articulos AS t JOIN dbo.Articulo AS a ON a.id_articulo = t.id_articulo WHERE a.activo = 0
          UNION ALL SELECT p.nombre FROM @paquetes AS t JOIN dbo.Paquete AS p ON p.id_paquete = t.id_paquete WHERE p.activo = 0
          UNION ALL SELECT s.nombre FROM @servicios AS t JOIN dbo.Servicio AS s ON s.id_servicio = t.id_servicio WHERE s.activo = 0) AS x;
    IF @msg IS NOT NULL THROW 50136, @msg, 1;
    IF EXISTS (SELECT 1 FROM @articulos AS t WHERE NOT EXISTS (SELECT 1 FROM dbo.Articulo WHERE id_articulo = t.id_articulo))
       OR EXISTS (SELECT 1 FROM @paquetes AS t WHERE NOT EXISTS (SELECT 1 FROM dbo.Paquete WHERE id_paquete = t.id_paquete))
       OR EXISTS (SELECT 1 FROM @servicios AS t WHERE NOT EXISTS (SELECT 1 FROM dbo.Servicio WHERE id_servicio = t.id_servicio))
        THROW 50136, N'La reservación incluye un renglón que ya no existe.', 1;

    -- Descuento: hasta 30 % (CK_Reservacion_descuento_pct). Arriba del límite sin
    -- autorización (Configuracion, y nunca arriba del 10 % que fija la tabla) pide
    -- un Gerente o Administrador activo.
    IF @descuento_pct < 0 OR @descuento_pct > 30
        THROW 50137, N'El descuento debe estar entre 0 y 30 %%.', 1; -- THROW toma % como formato: %% = %
    IF @descuento_pct > @limite_desc OR @descuento_pct > 10
    BEGIN
        IF @id_usuario_autoriza IS NULL
        BEGIN
            SET @msg = CONCAT(N'Un descuento mayor a ', CAST(IIF(@limite_desc < 10, @limite_desc, 10) AS INT), N' %% necesita autorización de un gerente.');
            THROW 50138, @msg, 1;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.Usuario AS u
                       JOIN dbo.UsuarioRol AS ur ON ur.id_usuario = u.id_usuario
                       JOIN dbo.Rol        AS r  ON r.id_rol      = ur.id_rol
                       WHERE u.id_usuario = @id_usuario_autoriza AND u.activo = 1
                         AND r.nombre IN (N'Gerente', N'Administrador'))
            THROW 50138, N'Quien autoriza el descuento debe ser un Gerente o Administrador activo.', 1;
    END
    ELSE
        SET @id_usuario_autoriza = NULL; -- no hacía falta: no se guarda una autorización sin uso

    -- Piezas que se necesitan de cada artículo: sueltas + dentro de paquetes.
    DECLARE @necesario dbo.tt_DetalleArticulo;
    INSERT INTO @necesario (id_articulo, cantidad)
    SELECT id_articulo, SUM(cantidad)
    FROM (SELECT id_articulo, cantidad FROM @articulos
          UNION ALL
          SELECT pa.id_articulo, p.cantidad * pa.cantidad
          FROM @paquetes AS p JOIN dbo.PaqueteArticulo AS pa ON pa.id_paquete = p.id_paquete) AS x
    GROUP BY id_articulo;

    -- Importes con los precios vigentes.
    DECLARE @subtotal DECIMAL(12,2) = ISNULL((SELECT SUM(t.cantidad * a.precio_renta) FROM @articulos AS t JOIN dbo.Articulo AS a ON a.id_articulo = t.id_articulo), 0)
                                    + ISNULL((SELECT SUM(t.cantidad * p.precio) FROM @paquetes AS t JOIN dbo.Paquete AS p ON p.id_paquete = t.id_paquete), 0)
                                    + ISNULL((SELECT SUM(CAST(t.cantidad * s.precio AS DECIMAL(12,2))) FROM @servicios AS t JOIN dbo.Servicio AS s ON s.id_servicio = t.id_servicio), 0);
    DECLARE @flete    DECIMAL(10,2) = (SELECT costo_flete FROM dbo.ZonaEntrega WHERE id_zona_entrega = @id_zona_entrega);
    DECLARE @deposito DECIMAL(10,2) = ROUND(@subtotal * @deposito_pct / 100, 2);

    DECLARE @id_reservacion INT, @folio VARCHAR(12), @anio CHAR(4) = CAST(YEAR(SYSDATETIME()) AS CHAR(4));

    -- 2 y 3. Transacción ------------------------------------------------------
    BEGIN TRY
        BEGIN TRAN;

        DECLARE @candado INT;
        EXEC @candado = sys.sp_getapplock @Resource = N'Eventia_Inventario', @LockMode = 'Exclusive',
                                          @LockOwner = 'Transaction', @LockTimeout = 15000;
        IF @candado < 0
            THROW 50139, N'El inventario está ocupado por otra operación; intenta de nuevo.', 1;

        EXEC dbo.usp_ValidarDisponibilidad @necesario, @fecha_entrega, @fecha_recoleccion, NULL;

        DECLARE @siguiente INT = 1 + ISNULL((
            SELECT MAX(CAST(RIGHT(folio, 4) AS INT))
            FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK)
            WHERE folio LIKE 'EV-' + @anio + '-[0-9][0-9][0-9][0-9]'), 0);
        SET @folio = 'EV-' + @anio + '-' + RIGHT('0000' + CAST(@siguiente AS VARCHAR(4)), 4);

        INSERT INTO dbo.Reservacion (folio, id_cliente, id_tipo_evento, id_zona_entrega, id_estado_reservacion,
                                     id_usuario_registra, id_usuario_autoriza, fecha_evento, fecha_entrega, fecha_recoleccion,
                                     direccion_evento, num_invitados, subtotal, descuento_pct, costo_flete, deposito_garantia, notas)
        VALUES (@folio, @id_cliente, @id_tipo_evento, @id_zona_entrega, 1,
                @id_usuario, @id_usuario_autoriza, @fecha_evento, @fecha_entrega, @fecha_recoleccion,
                @direccion_evento, @num_invitados, @subtotal, @descuento_pct, @flete, @deposito, @notas);
        SET @id_reservacion = SCOPE_IDENTITY();

        INSERT INTO dbo.DetalleReservacion (id_reservacion, id_articulo, cantidad, precio_unitario)
        SELECT @id_reservacion, t.id_articulo, t.cantidad, a.precio_renta
        FROM @articulos AS t JOIN dbo.Articulo AS a ON a.id_articulo = t.id_articulo;

        INSERT INTO dbo.ReservacionPaquete (id_reservacion, id_paquete, cantidad, precio_unitario)
        SELECT @id_reservacion, t.id_paquete, t.cantidad, p.precio
        FROM @paquetes AS t JOIN dbo.Paquete AS p ON p.id_paquete = t.id_paquete;

        INSERT INTO dbo.ReservacionServicio (id_reservacion, id_servicio, cantidad, precio_unitario)
        SELECT @id_reservacion, t.id_servicio, t.cantidad, s.precio
        FROM @servicios AS t JOIN dbo.Servicio AS s ON s.id_servicio = t.id_servicio;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;

    SELECT @id_reservacion AS id_reservacion, @folio AS folio;
END;
GO

/* ---------------------------------------------------------------------
   usp_ConfirmarReservacion — errores 50141–50144 (y 50139 de existencias)
   Registra el anticipo en Pago, valida el porcentaje mínimo de
   ANTICIPO_MIN_PCT sobre el total, vuelve a validar disponibilidad (la
   Pendiente no apartaba) y pasa la reservación a Confirmada (2). El
   trigger trg_Reservacion_Historial deja el cambio de estado.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_ConfirmarReservacion
    @id_reservacion INT,
    @id_metodo_pago INT,
    @monto          DECIMAL(12,2),
    @referencia     NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @msg NVARCHAR(2048);
    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    DECLARE @anticipo_pct DECIMAL(12,2) = dbo.fn_Configuracion('ANTICIPO_MIN_PCT');
    SET @referencia = NULLIF(LTRIM(RTRIM(@referencia)), N'');

    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50130, N'No hay un usuario válido en la sesión.', 1;
    IF @anticipo_pct IS NULL
        THROW 50140, N'Falta ANTICIPO_MIN_PCT en Configuracion.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago AND activo = 1)
        THROW 50144, N'Elige un método de pago activo.', 1;
    IF LEN(@referencia) > 60
        THROW 50144, N'La referencia puede tener hasta 60 caracteres.', 1;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @candado INT;
        EXEC @candado = sys.sp_getapplock @Resource = N'Eventia_Inventario', @LockMode = 'Exclusive',
                                          @LockOwner = 'Transaction', @LockTimeout = 15000;
        IF @candado < 0
            THROW 50139, N'El inventario está ocupado por otra operación; intenta de nuevo.', 1;

        DECLARE @estado INT, @total DECIMAL(12,2), @entrega DATETIME2(0), @recoleccion DATETIME2(0);
        SELECT @estado = id_estado_reservacion, @total = total, @entrega = fecha_entrega, @recoleccion = fecha_recoleccion
        FROM dbo.Reservacion WITH (UPDLOCK)
        WHERE id_reservacion = @id_reservacion;

        IF @estado IS NULL
            THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado <> 1
            THROW 50142, N'Solo se confirma una reservación Pendiente.', 1;

        DECLARE @minimo DECIMAL(12,2) = ROUND(@total * @anticipo_pct / 100, 2);
        IF @monto IS NULL OR @monto < @minimo OR @monto > @total
        BEGIN
            SET @msg = CONCAT(N'El anticipo debe ser de al menos ', FORMAT(@minimo, 'C', 'es-MX'),
                              N' (', CAST(@anticipo_pct AS INT), N' %%) y no mayor al total de ', FORMAT(@total, 'C', 'es-MX'), N'.');
            THROW 50143, @msg, 1;
        END;

        DECLARE @necesario dbo.tt_DetalleArticulo;
        INSERT INTO @necesario (id_articulo, cantidad)
        SELECT id_articulo, SUM(cantidad)
        FROM (SELECT id_articulo, cantidad FROM dbo.DetalleReservacion WHERE id_reservacion = @id_reservacion
              UNION ALL
              SELECT pa.id_articulo, rp.cantidad * pa.cantidad
              FROM dbo.ReservacionPaquete AS rp JOIN dbo.PaqueteArticulo AS pa ON pa.id_paquete = rp.id_paquete
              WHERE rp.id_reservacion = @id_reservacion) AS x
        GROUP BY id_articulo;
        EXEC dbo.usp_ValidarDisponibilidad @necesario, @entrega, @recoleccion, @id_reservacion;

        INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
        VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, 'Anticipo', @monto, @referencia);

        UPDATE dbo.Reservacion SET id_estado_reservacion = 2 WHERE id_reservacion = @id_reservacion;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   FLUJO DE LA RESERVACIÓN DESPUÉS DE CONFIRMAR
   Confirmada (2) → Liquidada (3) → Entregada (4) → Recolectada (5) → Cerrada (6)
   Cancelada (7) solo desde Pendiente, Confirmada o Liquidada.
   Errores: pagos 50160–50169, liquidar 50170, entregar 50180–50189,
   recolectar 50190–50199, cerrar 50200, cancelar 50210–50219.
   Cada proceso bloquea la fila de la reservación (UPDLOCK) dentro de su
   transacción: dos usuarios no pueden mover el mismo estado a la vez.
   ===================================================================== */

/* Detalle de una reservación con su dinero: lo que usa Pagos para decidir qué se puede hacer. */
CREATE OR ALTER PROCEDURE dbo.usp_ReservacionObtener
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Reservacion WHERE id_reservacion = @id_reservacion)
        THROW 50141, N'La reservación ya no existe.', 1;

    SELECT r.id_reservacion, r.folio,
           c.nombre + N' ' + c.apellidos AS cliente, c.telefono,
           t.nombre AS tipo_evento, z.nombre AS zona,
           r.fecha_evento, r.fecha_entrega, r.fecha_recoleccion, r.direccion_evento, r.num_invitados,
           r.id_estado_reservacion, e.nombre AS estado,
           r.subtotal, r.descuento_pct, r.costo_flete, r.total,
           s.pagado, s.saldo,
           r.deposito_garantia, dbo.fn_DepositoPagado(r.id_reservacion) AS deposito_pagado,
           ISNULL(rc.total_cargos, 0) AS cargos,
           v.placas AS vehiculo
    FROM dbo.Reservacion         AS r
    JOIN dbo.Cliente             AS c ON c.id_cliente            = r.id_cliente
    JOIN dbo.TipoEvento          AS t ON t.id_tipo_evento        = r.id_tipo_evento
    JOIN dbo.ZonaEntrega         AS z ON z.id_zona_entrega       = r.id_zona_entrega
    JOIN dbo.EstadoReservacion   AS e ON e.id_estado_reservacion = r.id_estado_reservacion
    JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion        = r.id_reservacion
    LEFT JOIN dbo.Recoleccion    AS rc ON rc.id_reservacion      = r.id_reservacion
    LEFT JOIN dbo.Vehiculo       AS v ON v.id_vehiculo           = r.id_vehiculo
    WHERE r.id_reservacion = @id_reservacion;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ReservacionPagos
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.fecha_pago, p.tipo_pago, m.nombre AS metodo, p.monto, p.referencia
    FROM dbo.Pago       AS p
    JOIN dbo.MetodoPago AS m ON m.id_metodo_pago = p.id_metodo_pago
    WHERE p.id_reservacion = @id_reservacion
    ORDER BY p.fecha_pago, p.id_pago;
END;
GO

/* ---------------------------------------------------------------------
   usp_RegistrarPago — errores 50160–50169
   Tipo de pago según el estado:
   - Anticipo:    Pendiente. Lo hace usp_ConfirmarReservacion (también confirma).
   - Liquidacion: Confirmada, hasta el saldo pendiente.
   - Deposito:    Confirmada o Liquidada (antes de entregar), hasta el depósito que falta.
   - Cargo, Reembolso y DevolucionDeposito los registran el cierre y la cancelación.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarPago
    @id_reservacion INT,
    @tipo_pago      VARCHAR(20),
    @id_metodo_pago INT,
    @monto          DECIMAL(12,2),
    @referencia     NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @tipo_pago = 'Anticipo'
    BEGIN
        EXEC dbo.usp_ConfirmarReservacion @id_reservacion, @id_metodo_pago, @monto, @referencia;
        RETURN;
    END;

    DECLARE @msg NVARCHAR(2048), @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @referencia = NULLIF(LTRIM(RTRIM(@referencia)), N'');

    IF @tipo_pago IS NULL OR @tipo_pago NOT IN ('Liquidacion', 'Deposito')
        THROW 50160, N'Desde Pagos solo se registran anticipo, liquidación y depósito; cargos, reembolsos y devoluciones salen del cierre o la cancelación.', 1;
    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50130, N'No hay un usuario válido en la sesión.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago AND activo = 1)
        THROW 50144, N'Elige un método de pago activo.', 1;
    IF @monto IS NULL OR @monto <= 0
        THROW 50162, N'El monto debe ser mayor que cero.', 1;
    IF LEN(@referencia) > 60
        THROW 50144, N'La referencia puede tener hasta 60 caracteres.', 1;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT, @garantia DECIMAL(10,2);
        SELECT @estado = id_estado_reservacion, @garantia = deposito_garantia
        FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK)
        WHERE id_reservacion = @id_reservacion;

        IF @estado IS NULL
            THROW 50141, N'La reservación ya no existe.', 1;
        IF @tipo_pago = 'Liquidacion' AND @estado <> 2
            THROW 50161, N'La liquidación se paga con la reservación Confirmada. Si está Pendiente, primero registra el anticipo.', 1;
        IF @tipo_pago = 'Deposito' AND @estado NOT IN (2, 3)
            THROW 50161, N'El depósito se paga con la reservación Confirmada o Liquidada, antes de entregar.', 1;

        DECLARE @limite DECIMAL(12,2) = CASE @tipo_pago
            WHEN 'Liquidacion' THEN dbo.fn_SaldoReservacion(@id_reservacion)
            ELSE @garantia - dbo.fn_DepositoPagado(@id_reservacion) END;
        IF @limite <= 0
        BEGIN
            SET @msg = IIF(@tipo_pago = 'Liquidacion', N'La reservación ya no tiene saldo pendiente.', N'El depósito ya está cubierto.');
            THROW 50163, @msg, 1;
        END;
        IF @monto > @limite
        BEGIN
            SET @msg = CONCAT(N'El pago excede lo pendiente: el máximo es ', FORMAT(@limite, 'C', 'es-MX'), N'.');
            THROW 50162, @msg, 1;
        END;

        INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
        VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, @tipo_pago, @monto, @referencia);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* usp_LiquidarReservacion — error 50170. Saldo en cero y depósito completo: pasa a Liquidada (lista para entregar). */
CREATE OR ALTER PROCEDURE dbo.usp_LiquidarReservacion
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @msg NVARCHAR(2048);

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT, @garantia DECIMAL(10,2);
        SELECT @estado = id_estado_reservacion, @garantia = deposito_garantia
        FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK)
        WHERE id_reservacion = @id_reservacion;

        IF @estado IS NULL THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado <> 2 THROW 50170, N'Solo se liquida una reservación Confirmada.', 1;

        DECLARE @saldo DECIMAL(12,2) = dbo.fn_SaldoReservacion(@id_reservacion),
                @deposito DECIMAL(12,2) = dbo.fn_DepositoPagado(@id_reservacion);
        IF @saldo > 0
        BEGIN
            SET @msg = CONCAT(N'Todavía hay saldo pendiente de ', FORMAT(@saldo, 'C', 'es-MX'), N'.');
            THROW 50170, @msg, 1;
        END;
        IF @deposito < @garantia
        BEGIN
            SET @msg = CONCAT(N'Falta pagar ', FORMAT(@garantia - @deposito, 'C', 'es-MX'), N' de depósito en garantía.');
            THROW 50170, @msg, 1;
        END;

        UPDATE dbo.Reservacion SET id_estado_reservacion = 3 WHERE id_reservacion = @id_reservacion;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* ---------------------------------------------------------------------
   Pestañas de Entregas: 1 = Por entregar (Liquidada), 2 = En evento
   (Entregada, la recolección todavía no toca), 3 = Por recolectar
   (Entregada cuya recolección es hoy o ya pasó).
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_EntregaListar
    @vista TINYINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @manana DATETIME2(0) = DATEADD(DAY, 1, CAST(CAST(SYSDATETIME() AS DATE) AS DATETIME2(0)));

    SELECT r.id_reservacion, r.folio, c.nombre + N' ' + c.apellidos AS cliente, c.telefono,
           r.direccion_evento, z.nombre AS zona, r.fecha_entrega, r.fecha_recoleccion,
           v.placas AS vehiculo,
           (SELECT COUNT(*) FROM dbo.AsignacionPersonal AS ap WHERE ap.id_reservacion = r.id_reservacion) AS personal
    FROM dbo.Reservacion     AS r
    JOIN dbo.Cliente         AS c ON c.id_cliente      = r.id_cliente
    JOIN dbo.ZonaEntrega     AS z ON z.id_zona_entrega = r.id_zona_entrega
    LEFT JOIN dbo.Vehiculo   AS v ON v.id_vehiculo     = r.id_vehiculo
    WHERE (@vista = 1 AND r.id_estado_reservacion = 3)
       OR (@vista = 2 AND r.id_estado_reservacion = 4 AND r.fecha_recoleccion >= @manana)
       OR (@vista = 3 AND r.id_estado_reservacion = 4 AND r.fecha_recoleccion <  @manana)
    ORDER BY IIF(@vista = 1, r.fecha_entrega, r.fecha_recoleccion);
END;
GO

/* Vehículos activos con un texto de ocupación para las fechas de la reservación. */
CREATE OR ALTER PROCEDURE dbo.usp_VehiculoListarParaEntrega
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @desde DATETIME2(0), @hasta DATETIME2(0);
    SELECT @desde = fecha_entrega, @hasta = fecha_recoleccion FROM dbo.Reservacion WHERE id_reservacion = @id_reservacion;

    SELECT v.id_vehiculo,
           v.placas + N' · ' + v.descripcion + N' (' + CAST(v.capacidad_kg AS NVARCHAR(10)) + N' kg)' AS vehiculo,
           o.folio AS ocupado_en
    FROM dbo.Vehiculo AS v
    OUTER APPLY (
        SELECT TOP (1) r2.folio
        FROM dbo.Reservacion       AS r2
        JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r2.id_estado_reservacion
        WHERE r2.id_vehiculo = v.id_vehiculo AND e.aparta_inventario = 1 AND r2.id_reservacion <> @id_reservacion
          AND r2.fecha_entrega < @hasta AND r2.fecha_recoleccion > @desde
    ) AS o
    WHERE v.activo = 1
    ORDER BY IIF(o.folio IS NULL, 0, 1), v.placas;
END;
GO

/* Empleados activos con su puesto y, si están ocupados en esas fechas, en qué folio. */
CREATE OR ALTER PROCEDURE dbo.usp_EmpleadoListarParaEntrega
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @desde DATETIME2(0), @hasta DATETIME2(0);
    SELECT @desde = fecha_entrega, @hasta = fecha_recoleccion FROM dbo.Reservacion WHERE id_reservacion = @id_reservacion;

    SELECT em.id_empleado, em.nombre + N' ' + em.apellidos AS empleado, p.nombre AS puesto, o.folio AS ocupado_en
    FROM dbo.Empleado AS em
    JOIN dbo.Puesto   AS p ON p.id_puesto = em.id_puesto
    OUTER APPLY (
        SELECT TOP (1) r2.folio
        FROM dbo.AsignacionPersonal AS ap
        JOIN dbo.Reservacion        AS r2 ON r2.id_reservacion = ap.id_reservacion
        JOIN dbo.EstadoReservacion  AS e  ON e.id_estado_reservacion = r2.id_estado_reservacion
        WHERE ap.id_empleado = em.id_empleado AND e.aparta_inventario = 1 AND r2.id_reservacion <> @id_reservacion
          AND r2.fecha_entrega < @hasta AND r2.fecha_recoleccion > @desde
    ) AS o
    WHERE em.activo = 1
      AND p.nombre NOT IN (N'Administrador', N'Gerente', N'Vendedor') -- personal de oficina no sale a eventos
    ORDER BY IIF(o.folio IS NULL, 0, 1), p.nombre, em.nombre;
END;
GO

/* ---------------------------------------------------------------------
   usp_EntregarReservacion — errores 50180–50189
   Liquidada → Entregada. Asigna camioneta y personal (tt_Personal) y
   valida que ninguno esté en otra reservación que aparte inventario y se
   traslape en fechas. Reemplaza cualquier asignación previa.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_EntregarReservacion
    @id_reservacion INT,
    @id_vehiculo    INT,
    @personal       dbo.tt_Personal READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @msg NVARCHAR(2048);

    IF NOT EXISTS (SELECT 1 FROM @personal)
        THROW 50182, N'Asigna al menos una persona (quien maneja la camioneta).', 1;
    IF EXISTS (SELECT 1 FROM @personal WHERE NULLIF(LTRIM(RTRIM(tarea)), N'') IS NULL)
        THROW 50182, N'Escribe la tarea de cada persona.', 1;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT, @desde DATETIME2(0), @hasta DATETIME2(0);
        SELECT @estado = id_estado_reservacion, @desde = fecha_entrega, @hasta = fecha_recoleccion
        FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK)
        WHERE id_reservacion = @id_reservacion;

        IF @estado IS NULL THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado <> 3 THROW 50180, N'Solo se entrega una reservación Liquidada (saldo y depósito pagados).', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.Vehiculo WHERE id_vehiculo = @id_vehiculo AND activo = 1)
            THROW 50181, N'Elige una camioneta activa.', 1;

        SELECT TOP (1) @msg = CONCAT(N'La camioneta ya va a ', r2.folio, N' en esas fechas.')
        FROM dbo.Reservacion       AS r2
        JOIN dbo.EstadoReservacion AS e ON e.id_estado_reservacion = r2.id_estado_reservacion
        WHERE r2.id_vehiculo = @id_vehiculo AND e.aparta_inventario = 1 AND r2.id_reservacion <> @id_reservacion
          AND r2.fecha_entrega < @hasta AND r2.fecha_recoleccion > @desde;
        IF @msg IS NOT NULL THROW 50183, @msg, 1;

        SELECT TOP (1) @msg = CONCAT(REPLACE(em.nombre + N' ' + em.apellidos, N'%', N'%%'), N' no está disponible: está inactivo o no existe.')
        FROM @personal AS p
        LEFT JOIN dbo.Empleado AS em ON em.id_empleado = p.id_empleado
        WHERE em.id_empleado IS NULL OR em.activo = 0;
        IF @msg IS NOT NULL THROW 50184, @msg, 1;

        SELECT TOP (1) @msg = CONCAT(REPLACE(em.nombre + N' ' + em.apellidos, N'%', N'%%'), N' ya está asignado a ', r2.folio, N' en esas fechas.')
        FROM @personal               AS p
        JOIN dbo.Empleado            AS em ON em.id_empleado = p.id_empleado
        JOIN dbo.AsignacionPersonal  AS ap ON ap.id_empleado = p.id_empleado
        JOIN dbo.Reservacion         AS r2 ON r2.id_reservacion = ap.id_reservacion
        JOIN dbo.EstadoReservacion   AS e  ON e.id_estado_reservacion = r2.id_estado_reservacion
        WHERE e.aparta_inventario = 1 AND r2.id_reservacion <> @id_reservacion
          AND r2.fecha_entrega < @hasta AND r2.fecha_recoleccion > @desde;
        IF @msg IS NOT NULL THROW 50185, @msg, 1;

        DELETE FROM dbo.AsignacionPersonal WHERE id_reservacion = @id_reservacion;
        INSERT INTO dbo.AsignacionPersonal (id_reservacion, id_empleado, tarea)
        SELECT @id_reservacion, id_empleado, LTRIM(RTRIM(tarea)) FROM @personal;

        UPDATE dbo.Reservacion SET id_vehiculo = @id_vehiculo, id_estado_reservacion = 4
        WHERE id_reservacion = @id_reservacion;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* Piezas entregadas de cada artículo (sueltas + dentro de paquetes) con su costo de reposición. */
CREATE OR ALTER PROCEDURE dbo.usp_ReservacionArticulosEntregados
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT a.id_articulo, a.sku, a.nombre AS articulo, x.cantidad AS entregada, a.costo_reposicion
    FROM (SELECT id_articulo, SUM(cantidad) AS cantidad
          FROM (SELECT id_articulo, cantidad FROM dbo.DetalleReservacion WHERE id_reservacion = @id_reservacion
                UNION ALL
                SELECT pa.id_articulo, rp.cantidad * pa.cantidad
                FROM dbo.ReservacionPaquete AS rp JOIN dbo.PaqueteArticulo AS pa ON pa.id_paquete = rp.id_paquete
                WHERE rp.id_reservacion = @id_reservacion) AS u
          GROUP BY id_articulo) AS x
    JOIN dbo.Articulo AS a ON a.id_articulo = x.id_articulo
    ORDER BY a.nombre;
END;
GO

/* ---------------------------------------------------------------------
   usp_RegistrarRecoleccion — errores 50190–50199
   Entregada → Recolectada. Recibe el conteo (tt_Conteo) de cada artículo
   entregado: buenas y dañadas; faltantes = entregadas - buenas - dañadas.
   Cargo por artículo = (faltantes + dañadas) × costo_reposicion.
   Inventario: existencia_total baja en las faltantes (ya no existen) y
   existencia_mantenimiento sube en las dañadas (van a reparación).
   El cargo total queda en Recoleccion.total_cargos; se cobra al cerrar.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarRecoleccion
    @id_reservacion INT,
    @conteo         dbo.tt_Conteo READONLY,
    @observaciones  NVARCHAR(600) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @msg NVARCHAR(2048), @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @observaciones = NULLIF(LTRIM(RTRIM(@observaciones)), N'');

    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50130, N'No hay un usuario válido en la sesión.', 1;
    IF LEN(@observaciones) > 500
        THROW 50194, N'Las observaciones pueden tener hasta 500 caracteres.', 1;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT;
        SELECT @estado = id_estado_reservacion FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK) WHERE id_reservacion = @id_reservacion;
        IF @estado IS NULL THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado <> 4 THROW 50190, N'Solo se recolecta una reservación Entregada.', 1;

        DECLARE @entregado TABLE (id_articulo INT PRIMARY KEY, entregada INT, costo DECIMAL(10,2), nombre NVARCHAR(100));
        INSERT INTO @entregado (id_articulo, entregada, costo, nombre)
        SELECT a.id_articulo, x.cantidad, a.costo_reposicion, a.nombre
        FROM (SELECT id_articulo, SUM(cantidad) AS cantidad
              FROM (SELECT id_articulo, cantidad FROM dbo.DetalleReservacion WHERE id_reservacion = @id_reservacion
                    UNION ALL
                    SELECT pa.id_articulo, rp.cantidad * pa.cantidad
                    FROM dbo.ReservacionPaquete AS rp JOIN dbo.PaqueteArticulo AS pa ON pa.id_paquete = rp.id_paquete
                    WHERE rp.id_reservacion = @id_reservacion) AS u
              GROUP BY id_articulo) AS x
        JOIN dbo.Articulo AS a ON a.id_articulo = x.id_articulo;

        SELECT TOP (1) @msg = CONCAT(N'Falta el conteo de "', REPLACE(e.nombre, N'%', N'%%'), N'".')
        FROM @entregado AS e WHERE NOT EXISTS (SELECT 1 FROM @conteo AS c WHERE c.id_articulo = e.id_articulo);
        IF @msg IS NOT NULL THROW 50191, @msg, 1;
        IF EXISTS (SELECT 1 FROM @conteo AS c WHERE NOT EXISTS (SELECT 1 FROM @entregado AS e WHERE e.id_articulo = c.id_articulo))
            THROW 50191, N'El conteo incluye un artículo que no se entregó en esta reservación.', 1;
        SELECT TOP (1) @msg = CONCAT(N'El conteo de "', REPLACE(e.nombre, N'%', N'%%'), N'" no cuadra: se entregaron ', e.entregada,
                                     N' y se registran ', c.cantidad_buena + c.cantidad_danada, N' (buenas + dañadas).')
        FROM @conteo AS c JOIN @entregado AS e ON e.id_articulo = c.id_articulo
        WHERE c.cantidad_buena < 0 OR c.cantidad_danada < 0 OR c.cantidad_buena + c.cantidad_danada > e.entregada;
        IF @msg IS NOT NULL THROW 50192, @msg, 1;

        DECLARE @total_cargos DECIMAL(12,2) = (
            SELECT ISNULL(SUM((e.entregada - c.cantidad_buena) * e.costo), 0)
            FROM @conteo AS c JOIN @entregado AS e ON e.id_articulo = c.id_articulo);

        INSERT INTO dbo.Recoleccion (id_reservacion, id_usuario, total_cargos, observaciones)
        VALUES (@id_reservacion, @id_usuario, @total_cargos, @observaciones);
        DECLARE @id_recoleccion INT = SCOPE_IDENTITY();

        -- (entregada - buena) = faltantes + dañadas: las dos se cobran a costo de reposición.
        INSERT INTO dbo.DetalleRecoleccion (id_recoleccion, id_articulo, cantidad_entregada, cantidad_buena, cantidad_danada, cargo)
        SELECT @id_recoleccion, c.id_articulo, e.entregada, c.cantidad_buena, c.cantidad_danada,
               (e.entregada - c.cantidad_buena) * e.costo
        FROM @conteo AS c JOIN @entregado AS e ON e.id_articulo = c.id_articulo;

        UPDATE a
        SET existencia_total         = a.existencia_total - (e.entregada - c.cantidad_buena - c.cantidad_danada),
            existencia_mantenimiento = a.existencia_mantenimiento + c.cantidad_danada
        FROM dbo.Articulo AS a
        JOIN @conteo      AS c ON c.id_articulo = a.id_articulo
        JOIN @entregado   AS e ON e.id_articulo = a.id_articulo
        WHERE e.entregada - c.cantidad_buena > 0;

        UPDATE dbo.Reservacion SET id_estado_reservacion = 5 WHERE id_reservacion = @id_reservacion;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;

    SELECT @total_cargos AS total_cargos;
END;
GO

/* ---------------------------------------------------------------------
   usp_CerrarReservacion — error 50200
   Recolectada → Cerrada. Descuenta los cargos de recolección del depósito:
   - Cargo por el total de cargos (lo que cubre el depósito más lo que falte).
   - DevolucionDeposito por lo que sobra del depósito.
   Si los cargos superan el depósito, el Cargo incluye el cobro restante,
   que se paga en ese momento con @id_metodo_pago.
   Devuelve cargos, depósito, devolución y cobro restante.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_CerrarReservacion
    @id_reservacion INT,
    @id_metodo_pago INT,
    @referencia     NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @referencia = NULLIF(LTRIM(RTRIM(@referencia)), N'');

    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50130, N'No hay un usuario válido en la sesión.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago AND activo = 1)
        THROW 50144, N'Elige un método de pago activo.', 1;
    IF LEN(@referencia) > 60
        THROW 50144, N'La referencia puede tener hasta 60 caracteres.', 1;

    DECLARE @cargos DECIMAL(12,2), @deposito DECIMAL(12,2), @devolucion DECIMAL(12,2), @cobro DECIMAL(12,2);
    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT;
        SELECT @estado = id_estado_reservacion FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK) WHERE id_reservacion = @id_reservacion;
        IF @estado IS NULL THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado <> 5 THROW 50200, N'Solo se cierra una reservación Recolectada.', 1;

        SET @cargos     = ISNULL((SELECT total_cargos FROM dbo.Recoleccion WHERE id_reservacion = @id_reservacion), 0);
        SET @deposito   = dbo.fn_DepositoPagado(@id_reservacion);
        SET @devolucion = IIF(@deposito > @cargos, @deposito - @cargos, 0);
        SET @cobro      = IIF(@cargos > @deposito, @cargos - @deposito, 0);

        IF @cargos > 0
            INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
            VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, 'Cargo', @cargos,
                    ISNULL(@referencia, IIF(@cobro > 0, N'Depósito + cobro al cerrar', N'Descontado del depósito')));
        IF @devolucion > 0
            INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
            VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, 'DevolucionDeposito', @devolucion, @referencia);

        UPDATE dbo.Reservacion SET id_estado_reservacion = 6 WHERE id_reservacion = @id_reservacion;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;

    SELECT @cargos AS cargos, @deposito AS deposito, @devolucion AS devolucion, @cobro AS cobro_restante;
END;
GO

/* Vista previa de la cancelación para mostrar el reembolso antes de confirmar. */
CREATE OR ALTER PROCEDURE dbo.usp_CalcularReembolso
    @id_reservacion INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT dias_para_evento, pagado, porcentaje, reembolso, deposito
    FROM dbo.fn_ReembolsoCancelacion(@id_reservacion);
END;
GO

/* ---------------------------------------------------------------------
   usp_CancelarReservacion — errores 50210–50219
   Pendiente, Confirmada o Liquidada → Cancelada (antes de entregar).
   Solo Gerente o Administrador (GRANT y revisión del rol de la sesión).
   Registra Reembolso según fn_ReembolsoCancelacion y devuelve el depósito
   completo. El motivo queda como comentario en el historial de estados.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_CancelarReservacion
    @id_reservacion INT,
    @id_metodo_pago INT           = NULL,
    @motivo         NVARCHAR(300)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    IF dbo.fn_EsGerente(@id_usuario) = 0
        THROW 50211, N'Solo Gerente o Administrador pueden cancelar reservaciones.', 1;
    IF @motivo IS NULL OR LEN(@motivo) > 250
        THROW 50212, N'Escribe el motivo de la cancelación (hasta 250 caracteres).', 1;

    DECLARE @reembolso DECIMAL(12,2), @deposito DECIMAL(12,2), @porcentaje INT;
    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado INT;
        SELECT @estado = id_estado_reservacion FROM dbo.Reservacion WITH (UPDLOCK, HOLDLOCK) WHERE id_reservacion = @id_reservacion;
        IF @estado IS NULL THROW 50141, N'La reservación ya no existe.', 1;
        IF @estado NOT IN (1, 2, 3) THROW 50210, N'Solo se cancela antes de entregar (Pendiente, Confirmada o Liquidada).', 1;

        SELECT @reembolso = reembolso, @deposito = deposito, @porcentaje = porcentaje
        FROM dbo.fn_ReembolsoCancelacion(@id_reservacion);

        IF (@reembolso > 0 OR @deposito > 0)
           AND NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago AND activo = 1)
            THROW 50213, N'Elige cómo se devuelve el dinero (método de pago).', 1;

        IF @reembolso > 0
            INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
            VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, 'Reembolso', @reembolso, CONCAT(N'Cancelación: ', @porcentaje, N' %'));
        IF @deposito > 0
            INSERT INTO dbo.Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto, referencia)
            VALUES (@id_reservacion, @id_metodo_pago, @id_usuario, 'DevolucionDeposito', @deposito, N'Cancelación');

        UPDATE dbo.Reservacion SET id_estado_reservacion = 7 WHERE id_reservacion = @id_reservacion;

        -- El trigger acaba de dejar la fila de historial; se le agrega el motivo.
        UPDATE h SET comentario = @motivo
        FROM dbo.HistorialEstadoReservacion AS h
        WHERE h.id_historial = (SELECT MAX(id_historial) FROM dbo.HistorialEstadoReservacion
                                WHERE id_reservacion = @id_reservacion AND id_estado_nuevo = 7);

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;

    SELECT @porcentaje AS porcentaje, @reembolso AS reembolso, @deposito AS deposito_devuelto;
END;
GO

