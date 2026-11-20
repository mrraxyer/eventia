-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   09_Triggers.sql — Triggers de auditoría
   Requiere 01_CrearBase.sql y 02_CrearTablas.sql. El usuario de la app sale de
   SESSION_CONTEXT('id_usuario'), que Data/Db.cs pone en cada conexión.
   ===================================================================== */
USE Eventia;
GO

/* ---------------------------------------------------------------------
   tr_Articulo_AuditarPrecio
   Registra en Auditoria cada cambio de precio_renta (anterior y nuevo).
   Solo usp_AjustarPrecioArticulo cambia ese precio; el trigger lo atrapa
   también si alguien lo cambia por otro camino.
   --------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.tr_Articulo_AuditarPrecio
ON dbo.Articulo
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(precio_renta) RETURN;

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Articulo', 'UPDATE', CAST(i.id_articulo AS NVARCHAR(40)), N'precio_renta',
           CAST(d.precio_renta AS NVARCHAR(400)), CAST(i.precio_renta AS NVARCHAR(400)),
           TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT)
    FROM inserted AS i
    JOIN deleted  AS d ON d.id_articulo = i.id_articulo
    WHERE i.precio_renta <> d.precio_renta;
END;
GO

/* ---------------------------------------------------------------------
   trg_Reservacion_Historial
   Deja en HistorialEstadoReservacion cada alta y cada cambio de estado.
   Trabaja con conjuntos: un INSERT o UPDATE de varias filas genera una
   fila de historial por reservación que cambió.
   - Alta: id_estado_anterior NULL (no hay fila en deleted).
   - Cambio: solo si el estado nuevo es distinto del anterior.
   El usuario sale de SESSION_CONTEXT; si no hay (script de carga), se usa
   quien registró la reservación.
   --------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.trg_Reservacion_Historial
ON dbo.Reservacion
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;
    IF EXISTS (SELECT 1 FROM deleted) AND NOT UPDATE(id_estado_reservacion) RETURN;

    INSERT INTO dbo.HistorialEstadoReservacion (id_reservacion, id_estado_anterior, id_estado_nuevo, id_usuario)
    SELECT i.id_reservacion,
           d.id_estado_reservacion,
           i.id_estado_reservacion,
           ISNULL(TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT), i.id_usuario_registra)
    FROM inserted     AS i
    LEFT JOIN deleted AS d ON d.id_reservacion = i.id_reservacion
    WHERE d.id_reservacion IS NULL
       OR d.id_estado_reservacion <> i.id_estado_reservacion;
END;
GO

/* =====================================================================
   Auditoría de tablas clave (Cliente, Pago, Usuario, UsuarioRol, Reservacion),
   con el mismo formato que tr_Articulo_AuditarPrecio:
   - UPDATE: una fila por campo que cambió, con el valor anterior y el nuevo.
   - INSERT / DELETE: una fila por registro, con un resumen (campo NULL).
   EXCEPT trata NULL = NULL, y la intercalación binaria hace que también
   cuenten los cambios de mayúsculas o acentos.
   ===================================================================== */

/* Cliente: altas y cambios de datos (las bajas lógicas son UPDATE de activo). */
CREATE OR ALTER TRIGGER dbo.tr_Cliente_Auditar
ON dbo.Cliente
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Cliente', 'INSERT', CAST(i.id_cliente AS NVARCHAR(40)), NULL, NULL,
           CONCAT(i.nombre, N' ', i.apellidos, N' · ', i.telefono), @u
    FROM inserted AS i
    WHERE NOT EXISTS (SELECT 1 FROM deleted);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Cliente', 'UPDATE', CAST(i.id_cliente AS NVARCHAR(40)), c.campo, c.antes, c.despues, @u
    FROM inserted AS i
    JOIN deleted  AS d ON d.id_cliente = i.id_cliente
    CROSS APPLY (VALUES
        (N'nombre',    CAST(d.nombre AS NVARCHAR(400)),    CAST(i.nombre AS NVARCHAR(400))),
        (N'apellidos', CAST(d.apellidos AS NVARCHAR(400)), CAST(i.apellidos AS NVARCHAR(400))),
        (N'telefono',  CAST(d.telefono AS NVARCHAR(400)),  CAST(i.telefono AS NVARCHAR(400))),
        (N'correo',    CAST(d.correo AS NVARCHAR(400)),    CAST(i.correo AS NVARCHAR(400))),
        (N'rfc',       CAST(d.rfc AS NVARCHAR(400)),       CAST(i.rfc AS NVARCHAR(400))),
        (N'direccion', CAST(d.direccion AS NVARCHAR(400)), CAST(i.direccion AS NVARCHAR(400))),
        (N'activo',    CAST(d.activo AS NVARCHAR(400)),    CAST(i.activo AS NVARCHAR(400)))
    ) AS c (campo, antes, despues)
    WHERE EXISTS (SELECT c.antes COLLATE Latin1_General_BIN2 EXCEPT SELECT c.despues COLLATE Latin1_General_BIN2);
END;
GO

/* Pago: cada movimiento de dinero (los pagos no se editan ni se borran). */
CREATE OR ALTER TRIGGER dbo.tr_Pago_Auditar
ON dbo.Pago
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Pago', 'INSERT', CAST(i.id_pago AS NVARCHAR(40)), NULL, NULL,
           CONCAT(r.folio, N' · ', i.tipo_pago, N' · $', FORMAT(i.monto, 'N2', 'es-MX'), N' · ', m.nombre,
                  IIF(i.referencia IS NULL, N'', N' · ref. ' + i.referencia)),
           ISNULL(TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT), i.id_usuario)
    FROM inserted AS i
    JOIN dbo.Reservacion AS r ON r.id_reservacion = i.id_reservacion
    JOIN dbo.MetodoPago  AS m ON m.id_metodo_pago = i.id_metodo_pago;
END;
GO

/* Usuario: altas, bajas y cambio de contraseña (el hash nunca se copia a Auditoria).
   ultimo_acceso no se audita: cambia en cada inicio de sesión. */
CREATE OR ALTER TRIGGER dbo.tr_Usuario_Auditar
ON dbo.Usuario
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Usuario', 'INSERT', CAST(i.id_usuario AS NVARCHAR(40)), NULL, NULL, CAST(i.nombre_usuario AS NVARCHAR(400)), @u
    FROM inserted AS i
    WHERE NOT EXISTS (SELECT 1 FROM deleted);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Usuario', 'UPDATE', CAST(i.id_usuario AS NVARCHAR(40)), c.campo, c.antes, c.despues, @u
    FROM inserted AS i
    JOIN deleted  AS d ON d.id_usuario = i.id_usuario
    CROSS APPLY (VALUES
        (N'nombre_usuario', CAST(d.nombre_usuario AS NVARCHAR(400)), CAST(i.nombre_usuario AS NVARCHAR(400))),
        (N'id_empleado',    CAST(d.id_empleado AS NVARCHAR(400)),    CAST(i.id_empleado AS NVARCHAR(400))),
        (N'activo',         CAST(d.activo AS NVARCHAR(400)),         CAST(i.activo AS NVARCHAR(400))),
        (N'contrasena',     IIF(d.contrasena_hash = i.contrasena_hash, N'=', N'(oculta)'),
                            IIF(d.contrasena_hash = i.contrasena_hash, N'=', N'(cambiada)'))
    ) AS c (campo, antes, despues)
    WHERE EXISTS (SELECT c.antes COLLATE Latin1_General_BIN2 EXCEPT SELECT c.despues COLLATE Latin1_General_BIN2);
END;
GO

/* UsuarioRol: roles que se asignan o se quitan (id_registro = id_usuario). */
CREATE OR ALTER TRIGGER dbo.tr_UsuarioRol_Auditar
ON dbo.UsuarioRol
AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'UsuarioRol', 'INSERT', CAST(i.id_usuario AS NVARCHAR(40)), N'rol', NULL, r.nombre, @u
    FROM inserted AS i JOIN dbo.Rol AS r ON r.id_rol = i.id_rol;

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'UsuarioRol', 'DELETE', CAST(d.id_usuario AS NVARCHAR(40)), N'rol', r.nombre, NULL, @u
    FROM deleted AS d JOIN dbo.Rol AS r ON r.id_rol = d.id_rol;
END;
GO

/* Reservacion: alta y cambios de estado, importes, fechas y camioneta (id_registro = folio). */
CREATE OR ALTER TRIGGER dbo.tr_Reservacion_Auditar
ON dbo.Reservacion
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @u INT = TRY_CAST(SESSION_CONTEXT(N'id_usuario') AS INT);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Reservacion', 'INSERT', CAST(i.folio AS NVARCHAR(40)), NULL, NULL,
           CONCAT(N'Evento ', CONVERT(NVARCHAR(10), i.fecha_evento, 103), N' · total $', FORMAT(i.total, 'N2', 'es-MX')),
           ISNULL(@u, i.id_usuario_registra)
    FROM inserted AS i
    WHERE NOT EXISTS (SELECT 1 FROM deleted);

    INSERT INTO dbo.Auditoria (tabla_afectada, operacion, id_registro, campo, valor_anterior, valor_nuevo, id_usuario)
    SELECT N'Reservacion', 'UPDATE', CAST(i.folio AS NVARCHAR(40)), c.campo, c.antes, c.despues, ISNULL(@u, i.id_usuario_registra)
    FROM inserted AS i
    JOIN deleted  AS d  ON d.id_reservacion = i.id_reservacion
    JOIN dbo.EstadoReservacion AS ea ON ea.id_estado_reservacion = d.id_estado_reservacion
    JOIN dbo.EstadoReservacion AS en ON en.id_estado_reservacion = i.id_estado_reservacion
    CROSS APPLY (VALUES
        (N'estado',              CAST(ea.nombre AS NVARCHAR(400)),                 CAST(en.nombre AS NVARCHAR(400))),
        (N'fecha_evento',        CONVERT(NVARCHAR(400), d.fecha_evento, 103),      CONVERT(NVARCHAR(400), i.fecha_evento, 103)),
        (N'fecha_entrega',       CONVERT(NVARCHAR(400), d.fecha_entrega, 120),     CONVERT(NVARCHAR(400), i.fecha_entrega, 120)),
        (N'fecha_recoleccion',   CONVERT(NVARCHAR(400), d.fecha_recoleccion, 120), CONVERT(NVARCHAR(400), i.fecha_recoleccion, 120)),
        (N'subtotal',            CAST(d.subtotal AS NVARCHAR(400)),                CAST(i.subtotal AS NVARCHAR(400))),
        (N'descuento_pct',       CAST(d.descuento_pct AS NVARCHAR(400)),           CAST(i.descuento_pct AS NVARCHAR(400))),
        (N'costo_flete',         CAST(d.costo_flete AS NVARCHAR(400)),             CAST(i.costo_flete AS NVARCHAR(400))),
        (N'deposito_garantia',   CAST(d.deposito_garantia AS NVARCHAR(400)),       CAST(i.deposito_garantia AS NVARCHAR(400))),
        (N'id_vehiculo',         CAST(d.id_vehiculo AS NVARCHAR(400)),             CAST(i.id_vehiculo AS NVARCHAR(400))),
        (N'id_usuario_autoriza', CAST(d.id_usuario_autoriza AS NVARCHAR(400)),     CAST(i.id_usuario_autoriza AS NVARCHAR(400))),
        (N'direccion_evento',    CAST(d.direccion_evento AS NVARCHAR(400)),        CAST(i.direccion_evento AS NVARCHAR(400))),
        (N'num_invitados',       CAST(d.num_invitados AS NVARCHAR(400)),           CAST(i.num_invitados AS NVARCHAR(400))),
        (N'notas',               CAST(d.notas AS NVARCHAR(400)),                   CAST(i.notas AS NVARCHAR(400)))
    ) AS c (campo, antes, despues)
    WHERE EXISTS (SELECT c.antes COLLATE Latin1_General_BIN2 EXCEPT SELECT c.despues COLLATE Latin1_General_BIN2);
END;
GO
