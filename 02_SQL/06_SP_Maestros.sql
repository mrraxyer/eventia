-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   06_SP_Maestros.sql — Inicio de sesión, clientes, catálogos, inventario y compras
   Requiere 01 a 05. Se puede ejecutar varias veces (CREATE OR ALTER).
   ===================================================================== */
USE Eventia;
GO

/* ---------------------------------------------------------------------
   usp_IniciarSesion
   Valida usuario y contraseña. Es lo único que puede ejecutar eventia_login.
   - La contraseña llega en texto y se compara con HASHBYTES('SHA2_256', NVARCHAR).
     Los usuarios de prueba deben guardarse igual: HASHBYTES('SHA2_256', N'mi_clave')
     (con N: el hash de VARCHAR es distinto y el login fallaría).
   - Usuario inexistente, contraseña errónea, usuario inactivo o empleado
     inactivo dan el MISMO error 50001 para no revelar qué falló.
   - Devuelve una fila por rol: id_usuario, nombre_usuario, nombre_empleado, rol.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_IniciarSesion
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
      AND u.activo = 1
      AND e.activo = 1;

    IF @id_usuario IS NULL
        THROW 50001, N'Usuario o contraseña incorrectos.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.UsuarioRol WHERE id_usuario = @id_usuario)
        THROW 50002, N'Tu usuario no tiene un perfil asignado. Avisa al administrador.', 1;

    -- Para que un trigger de auditoría sobre Usuario sepa quién hizo el cambio.
    EXEC sys.sp_set_session_context @key = N'id_usuario', @value = @id_usuario;

    UPDATE dbo.Usuario
    SET ultimo_acceso = SYSDATETIME()
    WHERE id_usuario = @id_usuario;

    SELECT u.id_usuario,
           u.nombre_usuario,
           e.nombre + N' ' + e.apellidos AS nombre_empleado,
           r.nombre AS rol
    FROM dbo.Usuario    AS u
    JOIN dbo.Empleado   AS e  ON e.id_empleado = u.id_empleado
    JOIN dbo.UsuarioRol AS ur ON ur.id_usuario = u.id_usuario
    JOIN dbo.Rol        AS r  ON r.id_rol      = ur.id_rol
    WHERE u.id_usuario = @id_usuario;
END;
GO

/* =====================================================================
   CLIENTES
   Errores 50010–50019. Patrón de catálogo (CLAUDE.md › Patrón de catálogos):
   Listar, Obtener, Guardar (alta si @id es NULL, edición si no) y CambiarActivo.
   Requiere 05_Funciones.sql (fn_TotalGastadoCliente).
   ===================================================================== */

/* usp_ClienteListar
   Lista para la pantalla de Clientes. @filtro busca en nombre, teléfono y
   correo sin distinguir acentos; sus comodines (% _ [) se toman literales. */
CREATE OR ALTER PROCEDURE dbo.usp_ClienteListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_cliente,
           c.nombre + N' ' + c.apellidos AS cliente,
           c.telefono,
           c.correo,
           c.rfc,
           c.activo
    FROM dbo.Cliente AS c
    WHERE (@solo_activos = 0 OR c.activo = 1)
      AND ((c.nombre + N' ' + c.apellidos) COLLATE Modern_Spanish_CI_AI LIKE @patron
           OR c.telefono LIKE @patron
           OR c.correo COLLATE Modern_Spanish_CI_AI LIKE @patron)
    ORDER BY c.nombre, c.apellidos;
END;
GO

/* usp_ClienteObtener
   Un cliente para el diálogo de edición, con su total gastado. */
CREATE OR ALTER PROCEDURE dbo.usp_ClienteObtener
    @id_cliente INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Cliente WHERE id_cliente = @id_cliente)
        THROW 50016, N'El cliente ya no existe.', 1;

    SELECT c.id_cliente, c.nombre, c.apellidos, c.telefono, c.correo, c.rfc, c.direccion, c.activo,
           dbo.fn_TotalGastadoCliente(c.id_cliente) AS total_gastado
    FROM dbo.Cliente AS c
    WHERE c.id_cliente = @id_cliente;
END;
GO

/* usp_ClienteGuardar
   Alta (@id_cliente NULL) o edición. Correo, RFC y dirección son opcionales.
   Los textos vacíos se guardan como NULL. Los parámetros son más largos que
   las columnas para que un valor de más se rechace con mensaje y no se recorte.
   Devuelve id_cliente. */
CREATE OR ALTER PROCEDURE dbo.usp_ClienteGuardar
    @id_cliente INT           = NULL,
    @nombre     NVARCHAR(100),
    @apellidos  NVARCHAR(100),
    @telefono   VARCHAR(20),
    @correo     NVARCHAR(150) = NULL,
    @rfc        VARCHAR(20)   = NULL,
    @direccion  NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @nombre    = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @apellidos = NULLIF(LTRIM(RTRIM(@apellidos)), N'');
    SET @telefono  = NULLIF(LTRIM(RTRIM(@telefono)), '');
    SET @correo    = NULLIF(LTRIM(RTRIM(@correo)), N'');
    SET @rfc       = UPPER(NULLIF(LTRIM(RTRIM(@rfc)), ''));
    SET @direccion = NULLIF(LTRIM(RTRIM(@direccion)), N'');

    IF @nombre IS NULL OR @apellidos IS NULL
        THROW 50010, N'Escribe el nombre y los apellidos del cliente.', 1;
    IF LEN(@nombre) > 60 OR LEN(@apellidos) > 80 OR LEN(@direccion) > 250
        THROW 50010, N'El nombre, los apellidos o la dirección son demasiado largos.', 1;
    IF @telefono IS NULL OR LEN(@telefono) <> 10 OR @telefono LIKE '%[^0-9]%'
        THROW 50011, N'El teléfono debe tener exactamente 10 dígitos.', 1;
    IF @correo IS NOT NULL AND (LEN(@correo) > 100 OR @correo NOT LIKE N'%_@_%._%' OR @correo LIKE N'% %')
        THROW 50012, N'El correo no tiene un formato válido.', 1;
    IF @rfc IS NOT NULL AND LEN(@rfc) NOT IN (12, 13)
        THROW 50013, N'El RFC debe tener 12 o 13 caracteres.', 1;
    IF @id_cliente IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Cliente WHERE id_cliente = @id_cliente)
        THROW 50016, N'El cliente ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Cliente WHERE telefono = @telefono AND id_cliente <> ISNULL(@id_cliente, 0))
        THROW 50014, N'Ya existe un cliente con ese teléfono.', 1;
    IF @correo IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Cliente WHERE correo = @correo AND id_cliente <> ISNULL(@id_cliente, 0))
        THROW 50015, N'Ya existe un cliente con ese correo.', 1;

    BEGIN TRY
        IF @id_cliente IS NULL
        BEGIN
            INSERT INTO dbo.Cliente (nombre, apellidos, telefono, correo, rfc, direccion)
            VALUES (@nombre, @apellidos, @telefono, @correo, @rfc, @direccion);
            SET @id_cliente = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Cliente
            SET nombre = @nombre, apellidos = @apellidos, telefono = @telefono,
                correo = @correo, rfc = @rfc, direccion = @direccion
            WHERE id_cliente = @id_cliente;
    END TRY
    BEGIN CATCH
        -- Otro usuario guardó el mismo teléfono o correo entre la validación y el INSERT/UPDATE.
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50014, N'Ya existe un cliente con ese teléfono o correo.', 1;
        THROW;
    END CATCH;

    SELECT @id_cliente AS id_cliente;
END;
GO

/* usp_ClienteCambiarActivo
   Baja o reactivación lógica (regla 12: nunca se borra). */
CREATE OR ALTER PROCEDURE dbo.usp_ClienteCambiarActivo
    @id_cliente INT,
    @activo     BIT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.Cliente SET activo = @activo WHERE id_cliente = @id_cliente;
    IF @@ROWCOUNT = 0
        THROW 50016, N'El cliente ya no existe.', 1;
END;
GO

/* usp_ClienteHistorial
   Reservaciones del cliente (todas, incluso canceladas), de la más reciente a la más antigua. */
CREATE OR ALTER PROCEDURE dbo.usp_ClienteHistorial
    @id_cliente INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.folio,
           t.nombre AS tipo_evento,
           r.fecha_evento,
           e.nombre AS estado,
           r.total,
           s.saldo
    FROM dbo.Reservacion         AS r
    JOIN dbo.TipoEvento          AS t ON t.id_tipo_evento        = r.id_tipo_evento
    JOIN dbo.EstadoReservacion   AS e ON e.id_estado_reservacion = r.id_estado_reservacion
    JOIN dbo.vw_SaldoReservacion AS s ON s.id_reservacion        = r.id_reservacion
    WHERE r.id_cliente = @id_cliente
    ORDER BY r.fecha_evento DESC;
END;
GO

/* =====================================================================
   CATEGORIA — errores 50020–50029. Patrón de catálogo (como Clientes).
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_CategoriaListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_categoria, c.nombre, c.descripcion, c.activo
    FROM dbo.Categoria AS c
    WHERE (@solo_activos = 0 OR c.activo = 1)
      AND c.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY c.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CategoriaObtener
    @id_categoria INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Categoria WHERE id_categoria = @id_categoria)
        THROW 50026, N'La categoría ya no existe.', 1;

    SELECT c.id_categoria, c.nombre, c.descripcion, c.activo
    FROM dbo.Categoria AS c
    WHERE c.id_categoria = @id_categoria;
END;
GO

/* Alta (@id_categoria NULL) o edición. Devuelve id_categoria. */
CREATE OR ALTER PROCEDURE dbo.usp_CategoriaGuardar
    @id_categoria INT = NULL,
    @nombre NVARCHAR(100),
    @descripcion NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @descripcion = NULLIF(LTRIM(RTRIM(@descripcion)), N'');

    IF @nombre IS NULL
        THROW 50020, N'Escribe el nombre.', 1;
    IF LEN(@nombre) > 60 OR LEN(@descripcion) > 200
        THROW 50020, N'El texto es demasiado largo.', 1;
    IF @id_categoria IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Categoria WHERE id_categoria = @id_categoria)
        THROW 50026, N'La categoría ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Categoria WHERE nombre = @nombre AND id_categoria <> ISNULL(@id_categoria, 0))
        THROW 50024, N'Ya existe una categoría con ese nombre.', 1;

    BEGIN TRY
        IF @id_categoria IS NULL
        BEGIN
            INSERT INTO dbo.Categoria (nombre, descripcion) VALUES (@nombre, @descripcion);
            SET @id_categoria = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Categoria SET nombre = @nombre, descripcion = @descripcion WHERE id_categoria = @id_categoria;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50024, N'Ya existe una categoría con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_categoria AS id_categoria;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CategoriaCambiarActivo
    @id_categoria INT,
    @activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Categoria SET activo = @activo WHERE id_categoria = @id_categoria;
    IF @@ROWCOUNT = 0
        THROW 50026, N'La categoría ya no existe.', 1;
END;
GO

/* =====================================================================
   TIPOEVENTO — errores 50030–50039. Patrón de catálogo (como Clientes).
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_TipoEventoListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_tipo_evento, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.TipoEvento AS c
    WHERE (@solo_activos = 0 OR c.activo = 1)
      AND c.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY c.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_TipoEventoObtener
    @id_tipo_evento INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.TipoEvento WHERE id_tipo_evento = @id_tipo_evento)
        THROW 50036, N'El tipo de evento ya no existe.', 1;

    SELECT c.id_tipo_evento, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.TipoEvento AS c
    WHERE c.id_tipo_evento = @id_tipo_evento;
END;
GO

/* Alta (@id_tipo_evento NULL) o edición. Devuelve id_tipo_evento. */
CREATE OR ALTER PROCEDURE dbo.usp_TipoEventoGuardar
    @id_tipo_evento INT = NULL,
    @nombre NVARCHAR(100),
    @descripcion NVARCHAR(300) = NULL  -- no se usa; mantiene la misma firma en los catálogos simples
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');

    IF @nombre IS NULL
        THROW 50030, N'Escribe el nombre.', 1;
    IF LEN(@nombre) > 60
        THROW 50030, N'El texto es demasiado largo.', 1;
    IF @id_tipo_evento IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TipoEvento WHERE id_tipo_evento = @id_tipo_evento)
        THROW 50036, N'El tipo de evento ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.TipoEvento WHERE nombre = @nombre AND id_tipo_evento <> ISNULL(@id_tipo_evento, 0))
        THROW 50034, N'Ya existe un tipo de evento con ese nombre.', 1;

    BEGIN TRY
        IF @id_tipo_evento IS NULL
        BEGIN
            INSERT INTO dbo.TipoEvento (nombre) VALUES (@nombre);
            SET @id_tipo_evento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.TipoEvento SET nombre = @nombre WHERE id_tipo_evento = @id_tipo_evento;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50034, N'Ya existe un tipo de evento con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_tipo_evento AS id_tipo_evento;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_TipoEventoCambiarActivo
    @id_tipo_evento INT,
    @activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.TipoEvento SET activo = @activo WHERE id_tipo_evento = @id_tipo_evento;
    IF @@ROWCOUNT = 0
        THROW 50036, N'El tipo de evento ya no existe.', 1;
END;
GO

/* =====================================================================
   METODOPAGO — errores 50060–50069. Patrón de catálogo (como Clientes).
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_MetodoPagoListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_metodo_pago, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.MetodoPago AS c
    WHERE (@solo_activos = 0 OR c.activo = 1)
      AND c.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY c.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_MetodoPagoObtener
    @id_metodo_pago INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago)
        THROW 50066, N'El método de pago ya no existe.', 1;

    SELECT c.id_metodo_pago, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.MetodoPago AS c
    WHERE c.id_metodo_pago = @id_metodo_pago;
END;
GO

/* Alta (@id_metodo_pago NULL) o edición. Devuelve id_metodo_pago. */
CREATE OR ALTER PROCEDURE dbo.usp_MetodoPagoGuardar
    @id_metodo_pago INT = NULL,
    @nombre NVARCHAR(100),
    @descripcion NVARCHAR(300) = NULL  -- no se usa; mantiene la misma firma en los catálogos simples
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');

    IF @nombre IS NULL
        THROW 50060, N'Escribe el nombre.', 1;
    IF LEN(@nombre) > 40
        THROW 50060, N'El texto es demasiado largo.', 1;
    IF @id_metodo_pago IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE id_metodo_pago = @id_metodo_pago)
        THROW 50066, N'El método de pago ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.MetodoPago WHERE nombre = @nombre AND id_metodo_pago <> ISNULL(@id_metodo_pago, 0))
        THROW 50064, N'Ya existe un método de pago con ese nombre.', 1;

    BEGIN TRY
        IF @id_metodo_pago IS NULL
        BEGIN
            INSERT INTO dbo.MetodoPago (nombre) VALUES (@nombre);
            SET @id_metodo_pago = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.MetodoPago SET nombre = @nombre WHERE id_metodo_pago = @id_metodo_pago;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50064, N'Ya existe un método de pago con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_metodo_pago AS id_metodo_pago;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_MetodoPagoCambiarActivo
    @id_metodo_pago INT,
    @activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.MetodoPago SET activo = @activo WHERE id_metodo_pago = @id_metodo_pago;
    IF @@ROWCOUNT = 0
        THROW 50066, N'El método de pago ya no existe.', 1;
END;
GO

/* =====================================================================
   PUESTO — errores 50070–50079. Patrón de catálogo (como Clientes).
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_PuestoListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_puesto, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.Puesto AS c
    WHERE (@solo_activos = 0 OR c.activo = 1)
      AND c.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY c.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_PuestoObtener
    @id_puesto INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Puesto WHERE id_puesto = @id_puesto)
        THROW 50076, N'El puesto ya no existe.', 1;

    SELECT c.id_puesto, c.nombre, CAST(NULL AS NVARCHAR(200)) AS descripcion, c.activo
    FROM dbo.Puesto AS c
    WHERE c.id_puesto = @id_puesto;
END;
GO

/* Alta (@id_puesto NULL) o edición. Devuelve id_puesto. */
CREATE OR ALTER PROCEDURE dbo.usp_PuestoGuardar
    @id_puesto INT = NULL,
    @nombre NVARCHAR(100),
    @descripcion NVARCHAR(300) = NULL  -- no se usa; mantiene la misma firma en los catálogos simples
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');

    IF @nombre IS NULL
        THROW 50070, N'Escribe el nombre.', 1;
    IF LEN(@nombre) > 40
        THROW 50070, N'El texto es demasiado largo.', 1;
    IF @id_puesto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Puesto WHERE id_puesto = @id_puesto)
        THROW 50076, N'El puesto ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Puesto WHERE nombre = @nombre AND id_puesto <> ISNULL(@id_puesto, 0))
        THROW 50074, N'Ya existe un puesto con ese nombre.', 1;

    BEGIN TRY
        IF @id_puesto IS NULL
        BEGIN
            INSERT INTO dbo.Puesto (nombre) VALUES (@nombre);
            SET @id_puesto = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Puesto SET nombre = @nombre WHERE id_puesto = @id_puesto;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50074, N'Ya existe un puesto con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_puesto AS id_puesto;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_PuestoCambiarActivo
    @id_puesto INT,
    @activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Puesto SET activo = @activo WHERE id_puesto = @id_puesto;
    IF @@ROWCOUNT = 0
        THROW 50076, N'El puesto ya no existe.', 1;
END;
GO

/* =====================================================================
   ZONAS DE ENTREGA — errores 50040–50049. Patrón de catálogo.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_ZonaEntregaListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT z.id_zona_entrega, z.nombre, z.costo_flete, z.activo
    FROM dbo.ZonaEntrega AS z
    WHERE (@solo_activos = 0 OR z.activo = 1)
      AND z.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY z.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ZonaEntregaObtener
    @id_zona_entrega INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.ZonaEntrega WHERE id_zona_entrega = @id_zona_entrega)
        THROW 50046, N'La zona de entrega ya no existe.', 1;

    SELECT id_zona_entrega, nombre, costo_flete, activo
    FROM dbo.ZonaEntrega
    WHERE id_zona_entrega = @id_zona_entrega;
END;
GO

/* El costo nuevo solo aplica a reservaciones futuras: cada reservación copia su flete. */
CREATE OR ALTER PROCEDURE dbo.usp_ZonaEntregaGuardar
    @id_zona_entrega INT = NULL,
    @nombre          NVARCHAR(100),
    @costo_flete     DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');

    IF @nombre IS NULL OR LEN(@nombre) > 60
        THROW 50040, N'Escribe un nombre de hasta 60 caracteres.', 1;
    IF @costo_flete IS NULL OR @costo_flete < 0
        THROW 50041, N'El costo de flete no puede ser negativo.', 1;
    IF @id_zona_entrega IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ZonaEntrega WHERE id_zona_entrega = @id_zona_entrega)
        THROW 50046, N'La zona de entrega ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.ZonaEntrega WHERE nombre = @nombre AND id_zona_entrega <> ISNULL(@id_zona_entrega, 0))
        THROW 50044, N'Ya existe una zona con ese nombre.', 1;

    BEGIN TRY
        IF @id_zona_entrega IS NULL
        BEGIN
            INSERT INTO dbo.ZonaEntrega (nombre, costo_flete) VALUES (@nombre, @costo_flete);
            SET @id_zona_entrega = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.ZonaEntrega SET nombre = @nombre, costo_flete = @costo_flete
            WHERE id_zona_entrega = @id_zona_entrega;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50044, N'Ya existe una zona con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_zona_entrega AS id_zona_entrega;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ZonaEntregaCambiarActivo
    @id_zona_entrega INT,
    @activo          BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.ZonaEntrega SET activo = @activo WHERE id_zona_entrega = @id_zona_entrega;
    IF @@ROWCOUNT = 0 THROW 50046, N'La zona de entrega ya no existe.', 1;
END;
GO

/* =====================================================================
   SERVICIOS — errores 50050–50059. Patrón de catálogo.
   id_puesto es opcional (servicio sin personal propio).
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_ServicioListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT s.id_servicio, s.nombre, p.nombre AS puesto, s.unidad, s.precio, s.activo
    FROM dbo.Servicio    AS s
    LEFT JOIN dbo.Puesto AS p ON p.id_puesto = s.id_puesto
    WHERE (@solo_activos = 0 OR s.activo = 1)
      AND s.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY s.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ServicioObtener
    @id_servicio INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Servicio WHERE id_servicio = @id_servicio)
        THROW 50056, N'El servicio ya no existe.', 1;

    SELECT id_servicio, id_puesto, nombre, descripcion, unidad, precio, activo
    FROM dbo.Servicio
    WHERE id_servicio = @id_servicio;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ServicioGuardar
    @id_servicio INT           = NULL,
    @id_puesto   INT           = NULL,
    @nombre      NVARCHAR(100),
    @descripcion NVARCHAR(500) = NULL,
    @unidad      NVARCHAR(20),
    @precio      DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET @nombre      = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @descripcion = NULLIF(LTRIM(RTRIM(@descripcion)), N'');

    IF @nombre IS NULL OR LEN(@nombre) > 60 OR LEN(@descripcion) > 400
        THROW 50050, N'Escribe un nombre de hasta 60 caracteres y una descripción de hasta 400.', 1;
    IF @unidad IS NULL OR @unidad NOT IN (N'evento', N'hora', N'persona', N'dia')
        THROW 50051, N'La unidad debe ser evento, hora, persona o dia.', 1;
    IF @precio IS NULL OR @precio <= 0
        THROW 50052, N'El precio debe ser mayor que cero.', 1;
    IF @id_puesto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Puesto WHERE id_puesto = @id_puesto AND activo = 1)
        THROW 50053, N'El puesto no existe o está inactivo.', 1;
    IF @id_servicio IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Servicio WHERE id_servicio = @id_servicio)
        THROW 50056, N'El servicio ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Servicio WHERE nombre = @nombre AND id_servicio <> ISNULL(@id_servicio, 0))
        THROW 50054, N'Ya existe un servicio con ese nombre.', 1;

    BEGIN TRY
        IF @id_servicio IS NULL
        BEGIN
            INSERT INTO dbo.Servicio (id_puesto, nombre, descripcion, unidad, precio)
            VALUES (@id_puesto, @nombre, @descripcion, @unidad, @precio);
            SET @id_servicio = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Servicio
            SET id_puesto = @id_puesto, nombre = @nombre, descripcion = @descripcion, unidad = @unidad, precio = @precio
            WHERE id_servicio = @id_servicio;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50054, N'Ya existe un servicio con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_servicio AS id_servicio;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ServicioCambiarActivo
    @id_servicio INT,
    @activo      BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Servicio SET activo = @activo WHERE id_servicio = @id_servicio;
    IF @@ROWCOUNT = 0 THROW 50056, N'El servicio ya no existe.', 1;
END;
GO

/* =====================================================================
   ARTÍCULOS — errores 50080–50089. Patrón de catálogo + disponibilidad.
   El precio de renta se fija al dar de alta; después solo cambia con
   usp_AjustarPrecioArticulo (Gerente o Administrador, queda en Auditoria).
   Las existencias totales crecen con compras recibidas.
   ===================================================================== */

/* @desde/@hasta: rango para la columna disponibles. Si alguno es NULL,
   disponibles sale NULL (listas para combos, sin el costo del cálculo). */
CREATE OR ALTER PROCEDURE dbo.usp_ArticuloListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1,
    @desde        DATETIME2(0) = NULL,
    @hasta        DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta <= @desde
        THROW 50087, N'La fecha final debe ser posterior a la inicial.', 1;

    SELECT a.id_articulo,
           a.sku,
           a.nombre,
           c.nombre AS categoria,
           a.precio_renta,
           a.costo_reposicion,
           a.existencia_total,
           a.existencia_mantenimiento,
           CASE WHEN @desde IS NULL OR @hasta IS NULL THEN NULL
                ELSE dbo.fn_DisponibleArticulo(a.id_articulo, @desde, @hasta, NULL) END AS disponibles,
           a.activo
    FROM dbo.Articulo  AS a
    JOIN dbo.Categoria AS c ON c.id_categoria = a.id_categoria
    WHERE (@solo_activos = 0 OR a.activo = 1)
      AND (a.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
           OR a.sku LIKE @patron
           OR c.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron)
    ORDER BY a.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ArticuloObtener
    @id_articulo INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Articulo WHERE id_articulo = @id_articulo)
        THROW 50086, N'El artículo ya no existe.', 1;

    SELECT id_articulo, id_categoria, sku, nombre, descripcion, precio_renta, costo_reposicion,
           existencia_total, existencia_mantenimiento, activo
    FROM dbo.Articulo
    WHERE id_articulo = @id_articulo;
END;
GO

/* Alta: guarda precio_renta y existencia_total iniciales.
   Edición: ignora @precio_renta y @existencia_total (precio por usp_AjustarPrecioArticulo,
   existencias por compras); sí cambia existencia_mantenimiento (piezas que van o vuelven de reparación). */
CREATE OR ALTER PROCEDURE dbo.usp_ArticuloGuardar
    @id_articulo              INT           = NULL,
    @id_categoria             INT,
    @sku                      VARCHAR(30),
    @nombre                   NVARCHAR(150),
    @descripcion              NVARCHAR(300) = NULL,
    @precio_renta             DECIMAL(10,2) = NULL,
    @costo_reposicion         DECIMAL(10,2),
    @existencia_total         INT           = 0,
    @existencia_mantenimiento INT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET @sku         = UPPER(NULLIF(LTRIM(RTRIM(@sku)), ''));
    SET @nombre      = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @descripcion = NULLIF(LTRIM(RTRIM(@descripcion)), N'');

    IF @sku IS NULL OR LEN(@sku) > 20
        THROW 50080, N'Escribe un SKU de hasta 20 caracteres.', 1;
    IF @nombre IS NULL OR LEN(@nombre) > 100 OR LEN(@descripcion) > 250
        THROW 50080, N'Escribe un nombre de hasta 100 caracteres y una descripción de hasta 250.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Categoria WHERE id_categoria = @id_categoria AND activo = 1)
        THROW 50081, N'Elige una categoría activa.', 1;
    IF @costo_reposicion IS NULL OR @costo_reposicion <= 0
        THROW 50082, N'El costo de reposición debe ser mayor que cero.', 1;
    IF @id_articulo IS NULL AND (@precio_renta IS NULL OR @precio_renta <= 0)
        THROW 50082, N'El precio de renta debe ser mayor que cero.', 1;
    IF @id_articulo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Articulo WHERE id_articulo = @id_articulo)
        THROW 50086, N'El artículo ya no existe.', 1;

    DECLARE @total INT = CASE WHEN @id_articulo IS NULL THEN @existencia_total
                              ELSE (SELECT existencia_total FROM dbo.Articulo WHERE id_articulo = @id_articulo) END;
    IF @total < 0 OR @existencia_mantenimiento < 0 OR @existencia_mantenimiento > @total
        THROW 50083, N'Las piezas en mantenimiento no pueden ser más que las existencias.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Articulo WHERE sku = @sku AND id_articulo <> ISNULL(@id_articulo, 0))
        THROW 50084, N'Ya existe un artículo con ese SKU.', 1;

    BEGIN TRY
        IF @id_articulo IS NULL
        BEGIN
            INSERT INTO dbo.Articulo (id_categoria, sku, nombre, descripcion, precio_renta, costo_reposicion,
                                      existencia_total, existencia_mantenimiento)
            VALUES (@id_categoria, @sku, @nombre, @descripcion, @precio_renta, @costo_reposicion,
                    @existencia_total, @existencia_mantenimiento);
            SET @id_articulo = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Articulo
            SET id_categoria = @id_categoria, sku = @sku, nombre = @nombre, descripcion = @descripcion,
                costo_reposicion = @costo_reposicion, existencia_mantenimiento = @existencia_mantenimiento
            WHERE id_articulo = @id_articulo;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50084, N'Ya existe un artículo con ese SKU.', 1;
        THROW;
    END CATCH;

    SELECT @id_articulo AS id_articulo;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ArticuloCambiarActivo
    @id_articulo INT,
    @activo      BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Articulo SET activo = @activo WHERE id_articulo = @id_articulo;
    IF @@ROWCOUNT = 0 THROW 50086, N'El artículo ya no existe.', 1;
END;
GO

/* ---------------------------------------------------------------------
   usp_AjustarPrecioArticulo — errores 50120–50129
   Único camino para cambiar precio_renta. Solo Gerente o Administrador:
   lo limita el GRANT (10_Seguridad.sql) y además se revisa el rol del
   usuario de la app (SESSION_CONTEXT). tr_Articulo_AuditarPrecio deja el
   precio anterior y el nuevo en Auditoria dentro de la misma transacción.
   Las reservaciones ya hechas no cambian: copian su precio_unitario.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_AjustarPrecioArticulo
    @id_articulo  INT,
    @precio_nuevo DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    IF NOT EXISTS (SELECT 1
                   FROM dbo.UsuarioRol AS ur
                   JOIN dbo.Rol        AS r ON r.id_rol = ur.id_rol
                   WHERE ur.id_usuario = @id_usuario AND r.nombre IN (N'Gerente', N'Administrador'))
        THROW 50121, N'Solo Gerente o Administrador pueden ajustar precios.', 1;
    IF @precio_nuevo IS NULL OR @precio_nuevo <= 0
        THROW 50122, N'El precio debe ser mayor que cero.', 1;

    DECLARE @precio_actual DECIMAL(10,2) = (SELECT precio_renta FROM dbo.Articulo WHERE id_articulo = @id_articulo);
    IF @precio_actual IS NULL
        THROW 50086, N'El artículo ya no existe.', 1;
    IF @precio_actual = @precio_nuevo
        THROW 50123, N'El precio nuevo es igual al actual.', 1;

    BEGIN TRY
        BEGIN TRAN;
        UPDATE dbo.Articulo SET precio_renta = @precio_nuevo WHERE id_articulo = @id_articulo;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* Artículos activos con el costo sugerido para una compra a @id_proveedor:
   el pactado en ProveedorArticulo o, si no hay, el costo de reposición. */
CREATE OR ALTER PROCEDURE dbo.usp_ArticuloListarParaCompra
    @id_proveedor INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT a.id_articulo,
           a.sku + N' · ' + a.nombre AS articulo,
           ISNULL(pa.costo_unitario, a.costo_reposicion) AS costo_sugerido,
           a.precio_renta
    FROM dbo.Articulo AS a
    LEFT JOIN dbo.ProveedorArticulo AS pa ON pa.id_articulo = a.id_articulo AND pa.id_proveedor = @id_proveedor
    WHERE a.activo = 1
    ORDER BY a.nombre;
END;
GO

/* =====================================================================
   PAQUETES — errores 50090–50099. Patrón de catálogo + detalle.
   suma_sueltos = lo que costarían sus artículos rentados por separado.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_PaqueteListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT p.id_paquete,
           p.nombre,
           t.nombre AS tipo_evento,
           CAST(ISNULL(s.suma, 0) AS DECIMAL(12,2)) AS suma_sueltos,
           p.precio,
           CAST(ISNULL(s.suma, 0) - p.precio AS DECIMAL(12,2)) AS ahorro,
           p.activo
    FROM dbo.Paquete         AS p
    LEFT JOIN dbo.TipoEvento AS t ON t.id_tipo_evento = p.id_tipo_evento
    OUTER APPLY (
        SELECT SUM(pa.cantidad * a.precio_renta) AS suma
        FROM dbo.PaqueteArticulo AS pa
        JOIN dbo.Articulo        AS a ON a.id_articulo = pa.id_articulo
        WHERE pa.id_paquete = p.id_paquete
    ) AS s
    WHERE (@solo_activos = 0 OR p.activo = 1)
      AND p.nombre COLLATE Modern_Spanish_CI_AI LIKE @patron
    ORDER BY p.nombre;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_PaqueteObtener
    @id_paquete INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Paquete WHERE id_paquete = @id_paquete)
        THROW 50096, N'El paquete ya no existe.', 1;

    SELECT id_paquete, id_tipo_evento, nombre, descripcion, precio, activo
    FROM dbo.Paquete
    WHERE id_paquete = @id_paquete;
END;
GO

/* Detalle de un paquete con el precio suelto actual de cada artículo. */
CREATE OR ALTER PROCEDURE dbo.usp_PaqueteArticulos
    @id_paquete INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT pa.id_articulo,
           a.sku + N' · ' + a.nombre AS articulo,
           pa.cantidad,
           a.precio_renta
    FROM dbo.PaqueteArticulo AS pa
    JOIN dbo.Articulo        AS a ON a.id_articulo = pa.id_articulo
    WHERE pa.id_paquete = @id_paquete
    ORDER BY a.nombre;
END;
GO

/* Alta o edición del paquete y su contenido completo (se reemplaza) en una transacción. */
CREATE OR ALTER PROCEDURE dbo.usp_PaqueteGuardar
    @id_paquete     INT           = NULL,
    @id_tipo_evento INT           = NULL,
    @nombre         NVARCHAR(150),
    @descripcion    NVARCHAR(300) = NULL,
    @precio         DECIMAL(10,2),
    @articulos      dbo.tt_PaqueteArticulo READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @nombre      = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @descripcion = NULLIF(LTRIM(RTRIM(@descripcion)), N'');

    IF @nombre IS NULL OR LEN(@nombre) > 80 OR LEN(@descripcion) > 250
        THROW 50090, N'Escribe un nombre de hasta 80 caracteres y una descripción de hasta 250.', 1;
    IF @precio IS NULL OR @precio <= 0
        THROW 50091, N'El precio del paquete debe ser mayor que cero.', 1;
    IF @id_tipo_evento IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TipoEvento WHERE id_tipo_evento = @id_tipo_evento AND activo = 1)
        THROW 50092, N'El tipo de evento no existe o está inactivo.', 1;
    IF NOT EXISTS (SELECT 1 FROM @articulos)
        THROW 50093, N'Agrega al menos un artículo al paquete.', 1;
    IF EXISTS (SELECT 1 FROM @articulos WHERE cantidad <= 0)
        THROW 50093, N'Las cantidades deben ser mayores que cero.', 1;
    IF EXISTS (SELECT 1 FROM @articulos AS x LEFT JOIN dbo.Articulo AS a ON a.id_articulo = x.id_articulo AND a.activo = 1
               WHERE a.id_articulo IS NULL)
        THROW 50095, N'El paquete incluye un artículo inexistente o inactivo.', 1;
    IF @id_paquete IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Paquete WHERE id_paquete = @id_paquete)
        THROW 50096, N'El paquete ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Paquete WHERE nombre = @nombre AND id_paquete <> ISNULL(@id_paquete, 0))
        THROW 50094, N'Ya existe un paquete con ese nombre.', 1;

    BEGIN TRY
        BEGIN TRAN;

        IF @id_paquete IS NULL
        BEGIN
            INSERT INTO dbo.Paquete (id_tipo_evento, nombre, descripcion, precio)
            VALUES (@id_tipo_evento, @nombre, @descripcion, @precio);
            SET @id_paquete = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE dbo.Paquete
            SET id_tipo_evento = @id_tipo_evento, nombre = @nombre, descripcion = @descripcion, precio = @precio
            WHERE id_paquete = @id_paquete;
            DELETE FROM dbo.PaqueteArticulo WHERE id_paquete = @id_paquete;
        END

        INSERT INTO dbo.PaqueteArticulo (id_paquete, id_articulo, cantidad)
        SELECT @id_paquete, id_articulo, cantidad FROM @articulos;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50094, N'Ya existe un paquete con ese nombre.', 1;
        THROW;
    END CATCH;

    SELECT @id_paquete AS id_paquete;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_PaqueteCambiarActivo
    @id_paquete INT,
    @activo     BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Paquete SET activo = @activo WHERE id_paquete = @id_paquete;
    IF @@ROWCOUNT = 0 THROW 50096, N'El paquete ya no existe.', 1;
END;
GO

/* =====================================================================
   PROVEEDORES — errores 50100–50109. Patrón de catálogo.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_ProveedorListar
    @filtro       NVARCHAR(100) = NULL,
    @solo_activos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT p.id_proveedor, p.razon_social, p.rfc, p.contacto, p.telefono, p.correo, p.activo
    FROM dbo.Proveedor AS p
    WHERE (@solo_activos = 0 OR p.activo = 1)
      AND (p.razon_social COLLATE Modern_Spanish_CI_AI LIKE @patron
           OR p.rfc LIKE @patron
           OR p.contacto COLLATE Modern_Spanish_CI_AI LIKE @patron)
    ORDER BY p.razon_social;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ProveedorObtener
    @id_proveedor INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedor WHERE id_proveedor = @id_proveedor)
        THROW 50106, N'El proveedor ya no existe.', 1;

    SELECT id_proveedor, razon_social, rfc, contacto, telefono, correo, activo
    FROM dbo.Proveedor
    WHERE id_proveedor = @id_proveedor;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ProveedorGuardar
    @id_proveedor INT           = NULL,
    @razon_social NVARCHAR(200),
    @rfc          VARCHAR(20),
    @contacto     NVARCHAR(150) = NULL,
    @telefono     VARCHAR(20),
    @correo       NVARCHAR(150) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @razon_social = NULLIF(LTRIM(RTRIM(@razon_social)), N'');
    SET @rfc          = UPPER(NULLIF(LTRIM(RTRIM(@rfc)), ''));
    SET @contacto     = NULLIF(LTRIM(RTRIM(@contacto)), N'');
    SET @telefono     = NULLIF(LTRIM(RTRIM(@telefono)), '');
    SET @correo       = NULLIF(LTRIM(RTRIM(@correo)), N'');

    IF @razon_social IS NULL OR LEN(@razon_social) > 120 OR LEN(@contacto) > 100
        THROW 50100, N'Escribe una razón social de hasta 120 caracteres y un contacto de hasta 100.', 1;
    IF @rfc IS NULL OR LEN(@rfc) NOT IN (12, 13)
        THROW 50101, N'El RFC debe tener 12 o 13 caracteres.', 1;
    IF @telefono IS NULL OR LEN(@telefono) <> 10 OR @telefono LIKE '%[^0-9]%'
        THROW 50102, N'El teléfono debe tener exactamente 10 dígitos.', 1;
    IF @correo IS NOT NULL AND (LEN(@correo) > 100 OR @correo NOT LIKE N'%_@_%._%' OR @correo LIKE N'% %')
        THROW 50103, N'El correo no tiene un formato válido.', 1;
    IF @id_proveedor IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Proveedor WHERE id_proveedor = @id_proveedor)
        THROW 50106, N'El proveedor ya no existe.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Proveedor WHERE rfc = @rfc AND id_proveedor <> ISNULL(@id_proveedor, 0))
        THROW 50104, N'Ya existe un proveedor con ese RFC.', 1;

    BEGIN TRY
        IF @id_proveedor IS NULL
        BEGIN
            INSERT INTO dbo.Proveedor (razon_social, rfc, contacto, telefono, correo)
            VALUES (@razon_social, @rfc, @contacto, @telefono, @correo);
            SET @id_proveedor = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE dbo.Proveedor
            SET razon_social = @razon_social, rfc = @rfc, contacto = @contacto, telefono = @telefono, correo = @correo
            WHERE id_proveedor = @id_proveedor;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627) THROW 50104, N'Ya existe un proveedor con ese RFC.', 1;
        THROW;
    END CATCH;

    SELECT @id_proveedor AS id_proveedor;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_ProveedorCambiarActivo
    @id_proveedor INT,
    @activo       BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Proveedor SET activo = @activo WHERE id_proveedor = @id_proveedor;
    IF @@ROWCOUNT = 0 THROW 50106, N'El proveedor ya no existe.', 1;
END;
GO

/* =====================================================================
   COMPRAS — errores 50110–50119.
   Estados: Registrada → Recibida (suma existencias) o Cancelada.
   El usuario que registra sale de SESSION_CONTEXT; el total lo calcula el SP.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.usp_CompraListar
    @filtro NVARCHAR(100) = NULL,
    @estado VARCHAR(12)   = NULL   -- NULL = todas
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @patron NVARCHAR(320) = dbo.fn_PatronBusqueda(@filtro);

    SELECT c.id_compra, c.folio, p.razon_social AS proveedor, c.fecha_compra, c.estado, c.total
    FROM dbo.Compra    AS c
    JOIN dbo.Proveedor AS p ON p.id_proveedor = c.id_proveedor
    WHERE (@estado IS NULL OR c.estado = @estado)
      AND (c.folio LIKE @patron OR p.razon_social COLLATE Modern_Spanish_CI_AI LIKE @patron)
    ORDER BY c.fecha_compra DESC, c.id_compra DESC;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CompraObtener
    @id_compra INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.Compra WHERE id_compra = @id_compra)
        THROW 50116, N'La compra ya no existe.', 1;

    SELECT c.id_compra, c.folio, c.id_proveedor, p.razon_social AS proveedor, c.fecha_compra, c.estado, c.total,
           e.nombre + N' ' + e.apellidos AS registro
    FROM dbo.Compra    AS c
    JOIN dbo.Proveedor AS p ON p.id_proveedor = c.id_proveedor
    JOIN dbo.Usuario   AS u ON u.id_usuario   = c.id_usuario
    JOIN dbo.Empleado  AS e ON e.id_empleado  = u.id_empleado
    WHERE c.id_compra = @id_compra;
END;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CompraDetalle
    @id_compra INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT d.id_articulo, a.sku + N' · ' + a.nombre AS articulo, d.cantidad, d.costo_unitario, d.importe
    FROM dbo.DetalleCompra AS d
    JOIN dbo.Articulo      AS a ON a.id_articulo = d.id_articulo
    WHERE d.id_compra = @id_compra
    ORDER BY a.nombre;
END;
GO

/* ---------------------------------------------------------------------
   usp_RegistrarCompra
   Registra encabezado y detalle (tipo tabla tt_DetalleCompra) en una
   transacción. Genera el folio CO-AAAA-NNNN y calcula el total.
   Si @recibida = 1, la compra nace Recibida y suma las existencias en la
   misma transacción. Devuelve id_compra y folio.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_RegistrarCompra
    @id_proveedor INT,
    @detalle      dbo.tt_DetalleCompra READONLY,
    @recibida     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_usuario INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);
    IF @id_usuario IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE id_usuario = @id_usuario AND activo = 1)
        THROW 50117, N'No hay un usuario válido en la sesión.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Proveedor WHERE id_proveedor = @id_proveedor AND activo = 1)
        THROW 50110, N'Elige un proveedor activo.', 1;
    IF NOT EXISTS (SELECT 1 FROM @detalle)
        THROW 50111, N'Agrega al menos un artículo a la compra.', 1;
    IF EXISTS (SELECT 1 FROM @detalle WHERE cantidad <= 0 OR costo_unitario <= 0)
        THROW 50112, N'Cantidades y costos deben ser mayores que cero.', 1;
    IF EXISTS (SELECT 1 FROM @detalle AS d LEFT JOIN dbo.Articulo AS a ON a.id_articulo = d.id_articulo AND a.activo = 1
               WHERE a.id_articulo IS NULL)
        THROW 50113, N'La compra incluye un artículo inexistente o inactivo.', 1;

    DECLARE @id_compra INT, @folio VARCHAR(12), @anio CHAR(4) = CAST(YEAR(SYSDATETIME()) AS CHAR(4));

    BEGIN TRY
        BEGIN TRAN;

        -- UPDLOCK/HOLDLOCK: dos compras simultáneas no toman el mismo consecutivo.
        DECLARE @siguiente INT = 1 + ISNULL((
            SELECT MAX(CAST(RIGHT(folio, 4) AS INT))
            FROM dbo.Compra WITH (UPDLOCK, HOLDLOCK)
            WHERE folio LIKE 'CO-' + @anio + '-%'), 0);
        SET @folio = 'CO-' + @anio + '-' + RIGHT('0000' + CAST(@siguiente AS VARCHAR(4)), 4);

        INSERT INTO dbo.Compra (folio, id_proveedor, id_usuario, estado, total)
        SELECT @folio, @id_proveedor, @id_usuario,
               CASE WHEN @recibida = 1 THEN 'Recibida' ELSE 'Registrada' END,
               SUM(CAST(cantidad * costo_unitario AS DECIMAL(12,2)))
        FROM @detalle;
        SET @id_compra = SCOPE_IDENTITY();

        INSERT INTO dbo.DetalleCompra (id_compra, id_articulo, cantidad, costo_unitario)
        SELECT @id_compra, id_articulo, cantidad, costo_unitario FROM @detalle;

        IF @recibida = 1
            UPDATE a SET existencia_total = a.existencia_total + d.cantidad
            FROM dbo.Articulo AS a
            JOIN @detalle     AS d ON d.id_articulo = a.id_articulo;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;

    SELECT @id_compra AS id_compra, @folio AS folio;
END;
GO

/* Marca Recibida una compra Registrada y suma sus existencias (una transacción). */
CREATE OR ALTER PROCEDURE dbo.usp_RecibirCompra
    @id_compra INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @estado VARCHAR(12) = (SELECT estado FROM dbo.Compra WITH (UPDLOCK) WHERE id_compra = @id_compra);
        IF @estado IS NULL
            THROW 50116, N'La compra ya no existe.', 1;
        IF @estado <> 'Registrada'
            THROW 50114, N'Solo se puede recibir una compra en estado Registrada.', 1;

        UPDATE dbo.Compra SET estado = 'Recibida' WHERE id_compra = @id_compra;

        UPDATE a SET existencia_total = a.existencia_total + d.cantidad
        FROM dbo.Articulo      AS a
        JOIN dbo.DetalleCompra AS d ON d.id_articulo = a.id_articulo
        WHERE d.id_compra = @id_compra;

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* Cancela una compra Registrada (las Recibidas ya movieron inventario). */
CREATE OR ALTER PROCEDURE dbo.usp_CancelarCompra
    @id_compra INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @estado VARCHAR(12) = (SELECT estado FROM dbo.Compra WHERE id_compra = @id_compra);
    IF @estado IS NULL
        THROW 50116, N'La compra ya no existe.', 1;
    IF @estado <> 'Registrada'
        THROW 50115, N'Solo se puede cancelar una compra en estado Registrada.', 1;

    UPDATE dbo.Compra SET estado = 'Cancelada' WHERE id_compra = @id_compra AND estado = 'Registrada';
    IF @@ROWCOUNT = 0
        THROW 50115, N'La compra cambió de estado mientras la cancelabas.', 1;
END;
GO

