-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   12_Verificacion.sql — Comprobación después de instalar (01 → 11)
   Solo lee (la prueba de inicio de sesión se deshace). Si algo falta,
   termina con THROW 50999 diciendo qué; si todo está bien, imprime
   "Verificación completa".
   ===================================================================== */
USE Eventia;
GO
SET NOCOUNT ON;

/* 1. Objetos que la app necesita. */
-- Los nombres de sys.* usan la intercalación del servidor: se comparan con COLLATE DATABASE_DEFAULT.
DECLARE @esperados TABLE (nombre SYSNAME, tipo CHAR(2));
INSERT INTO @esperados VALUES
    ('vw_SaldoReservacion', 'V'), ('vw_ResumenInicio', 'V'), ('vw_ProximosEventos', 'V'), ('vw_MasRentados', 'V'),
    ('vw_InventarioDisponible', 'V'), ('vw_PagosPorReservacion', 'V'),
    ('fn_TotalGastadoCliente', 'FN'), ('fn_PatronBusqueda', 'FN'), ('fn_DisponibleArticulo', 'FN'), ('fn_Configuracion', 'FN'),
    ('fn_SaldoReservacion', 'FN'), ('fn_DepositoPagado', 'FN'), ('fn_EsGerente', 'FN'), ('fn_ClasificacionCliente', 'FN'),
    ('fn_ReembolsoCancelacion', 'IF'),
    ('tr_Articulo_AuditarPrecio', 'TR'), ('trg_Reservacion_Historial', 'TR'), ('tr_Cliente_Auditar', 'TR'), ('tr_Pago_Auditar', 'TR'),
    ('tr_Usuario_Auditar', 'TR'), ('tr_UsuarioRol_Auditar', 'TR'), ('tr_Reservacion_Auditar', 'TR'),
    ('usp_IniciarSesion', 'P'), ('usp_RegistrarReservacion', 'P'), ('usp_ConfirmarReservacion', 'P'), ('usp_RegistrarPago', 'P'),
    ('usp_LiquidarReservacion', 'P'), ('usp_EntregarReservacion', 'P'), ('usp_RegistrarRecoleccion', 'P'),
    ('usp_CerrarReservacion', 'P'), ('usp_CancelarReservacion', 'P'), ('usp_RegistrarCompra', 'P'),
    ('usp_AjustarPrecioArticulo', 'P'), ('usp_UsuarioGuardar', 'P'), ('usp_ReporteIngresos', 'P');

DECLARE @faltan NVARCHAR(MAX) = (
    SELECT STRING_AGG(e.nombre, N', ') FROM @esperados AS e
    WHERE NOT EXISTS (SELECT 1 FROM sys.objects AS o WHERE o.name COLLATE DATABASE_DEFAULT = e.nombre AND o.type COLLATE DATABASE_DEFAULT = e.tipo AND o.schema_id = SCHEMA_ID('dbo')));
DECLARE @tipos_faltan NVARCHAR(MAX) = (
    SELECT STRING_AGG(t.nombre, N', ') FROM (VALUES (N'tt_DetalleCompra'), (N'tt_PaqueteArticulo'), (N'tt_DetalleArticulo'), (N'tt_DetallePaquete'),
                                                    (N'tt_DetalleServicio'), (N'tt_Personal'), (N'tt_Conteo'), (N'tt_Ids')) AS t(nombre)
    WHERE TYPE_ID(N'dbo.' + t.nombre) IS NULL);
IF @faltan IS NOT NULL OR @tipos_faltan IS NOT NULL
BEGIN
    DECLARE @msg NVARCHAR(2048) = CONCAT(N'Faltan objetos: ', @faltan, IIF(@tipos_faltan IS NULL, N'', N' · tipos: ' + @tipos_faltan));
    THROW 50999, @msg, 1;
END;

SELECT CASE o.type WHEN 'P' THEN 'Procedimientos' WHEN 'V' THEN 'Vistas' WHEN 'FN' THEN 'Funciones escalares'
                   WHEN 'IF' THEN 'Funciones de tabla' WHEN 'TR' THEN 'Triggers' WHEN 'U' THEN 'Tablas' END AS objeto,
       COUNT(*) AS cantidad
FROM sys.objects AS o
WHERE o.schema_id = SCHEMA_ID('dbo') AND o.type IN ('P', 'V', 'FN', 'IF', 'TR', 'U')
GROUP BY o.type
UNION ALL
SELECT 'Tipos tabla', COUNT(*) FROM sys.table_types WHERE schema_id = SCHEMA_ID('dbo');

/* 2. Datos base que el código usa por id o clave. */
IF (SELECT COUNT(*) FROM dbo.EstadoReservacion WHERE id_estado_reservacion BETWEEN 1 AND 7) <> 7
    THROW 50999, N'EstadoReservacion debe tener los ids 1 a 7.', 1;
IF (SELECT COUNT(*) FROM dbo.Rol WHERE nombre IN (N'Administrador', N'Gerente', N'Ventas', N'Almacén')) <> 4
    THROW 50999, N'Faltan roles de la app en la tabla Rol.', 1;
IF EXISTS (SELECT 1 FROM (VALUES ('ANTICIPO_MIN_PCT'), ('DESCUENTO_SIN_AUT_PCT'), ('DEPOSITO_PCT'), ('REEMBOLSO_TOTAL_DIAS'),
                                 ('REEMBOLSO_PARCIAL_DIAS'), ('DIAS_MAX_ANTICIPACION')) AS c(clave)
           WHERE dbo.fn_Configuracion(c.clave) IS NULL)
    THROW 50999, N'Falta un parámetro numérico en Configuracion.', 1;

/* 3. Usuarios de prueba y su rol (11_DatosDemo.sql). */
SELECT u.nombre_usuario, r.nombre AS rol, u.activo
FROM dbo.Usuario AS u
JOIN dbo.UsuarioRol AS ur ON ur.id_usuario = u.id_usuario
JOIN dbo.Rol        AS r  ON r.id_rol      = ur.id_rol
ORDER BY u.id_usuario;

/* 4. Prueba de humo: las vistas responden y el inicio de sesión funciona (se deshace). */
SELECT * FROM dbo.vw_ResumenInicio;
SELECT TOP (3) folio, cliente, fecha_evento, estado_texto FROM dbo.vw_ProximosEventos ORDER BY fecha_evento;
IF EXISTS (SELECT 1 FROM dbo.Usuario WHERE nombre_usuario = 'vendedor1')
BEGIN
    BEGIN TRAN;
    EXEC dbo.usp_IniciarSesion 'vendedor1', N'Eventia2026';
    ROLLBACK;
END;

/* 5. Permisos por rol de base de datos (10_Seguridad.sql). */
SELECT r.name AS rol,
       SUM(IIF(p.state = 'G', 1, 0)) AS permisos_concedidos,
       SUM(IIF(p.state = 'D', 1, 0)) AS permisos_negados,
       (SELECT STRING_AGG(CAST(m.name AS NVARCHAR(128)), N', ') FROM sys.database_role_members AS rm
        JOIN sys.database_principals AS m ON m.principal_id = rm.member_principal_id
        WHERE rm.role_principal_id = r.principal_id) AS miembros
FROM sys.database_principals  AS r
LEFT JOIN sys.database_permissions AS p ON p.grantee_principal_id = r.principal_id
WHERE r.type = 'R' AND r.name LIKE 'rol[_]%'
GROUP BY r.name, r.principal_id
ORDER BY r.name;
IF (SELECT COUNT(*) FROM sys.database_principals WHERE type = 'R' AND name IN ('rol_admin', 'rol_gerente', 'rol_ventas', 'rol_almacen', 'rol_consulta')) <> 5
    THROW 50999, N'Faltan los roles de base de datos: ejecuta 10_Seguridad.sql.', 1;

/* 6. Volumen de datos demo (§6 de la rúbrica): todas las filas deben decir "Sí". */
SELECT v.tabla, v.registros, v.minimo, IIF(v.registros >= v.minimo, N'Sí', N'NO') AS cumple
FROM (VALUES
    (N'Categoria',          (SELECT COUNT(*) FROM dbo.Categoria),          10),
    (N'TipoEvento',         (SELECT COUNT(*) FROM dbo.TipoEvento),         10),
    (N'MetodoPago',         (SELECT COUNT(*) FROM dbo.MetodoPago),         10),
    (N'ZonaEntrega',        (SELECT COUNT(*) FROM dbo.ZonaEntrega),        10),
    (N'Puesto',             (SELECT COUNT(*) FROM dbo.Puesto),             10),
    (N'Servicio',           (SELECT COUNT(*) FROM dbo.Servicio),           10),
    (N'Paquete',            (SELECT COUNT(*) FROM dbo.Paquete),            10),
    (N'Vehiculo',           (SELECT COUNT(*) FROM dbo.Vehiculo),           10),
    (N'Cliente',            (SELECT COUNT(*) FROM dbo.Cliente),            25),
    (N'Articulo',           (SELECT COUNT(*) FROM dbo.Articulo),           30),
    (N'Proveedor',          (SELECT COUNT(*) FROM dbo.Proveedor),          10),
    (N'Empleado',           (SELECT COUNT(*) FROM dbo.Empleado),           10),
    (N'Reservacion',        (SELECT COUNT(*) FROM dbo.Reservacion),        40),
    (N'DetalleReservacion', (SELECT COUNT(*) FROM dbo.DetalleReservacion), 100)
) AS v(tabla, registros, minimo);

PRINT N'Verificación completa: objetos, datos base, usuarios de prueba y permisos en orden.';
GO
