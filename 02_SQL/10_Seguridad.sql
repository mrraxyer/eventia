-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   10_Seguridad.sql — Logins, usuarios, roles y permisos por perfil
   ---------------------------------------------------------------------
   Un login de SQL Server por perfil de la app (CLAUDE.md › Seguridad),
   un rol de base de datos por perfil (rol_admin, rol_gerente, rol_ventas,
   rol_almacen) con GRANT según la matriz, DENY de respaldo, REVOKE de
   permisos sueltos y una demostración con EXECUTE AS USER / REVERT.
   Las contraseñas deben coincidir con appsettings.json; cámbialas en ambos
   lugares antes de entregar.

   Va después de 01–09: los GRANT necesitan que los objetos existan.
   Se puede ejecutar varias veces.
   ===================================================================== */
USE master; -- requiere 01_CrearBase.sql y 02_CrearTablas.sql

GO

IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'eventia_login')
    CREATE LOGIN eventia_login   WITH PASSWORD = N'Eventia.Login#2026',   DEFAULT_DATABASE = Eventia, CHECK_POLICY = ON;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'eventia_admin')
    CREATE LOGIN eventia_admin   WITH PASSWORD = N'Eventia.Admin#2026',   DEFAULT_DATABASE = Eventia, CHECK_POLICY = ON;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'eventia_gerente')
    CREATE LOGIN eventia_gerente WITH PASSWORD = N'Eventia.Gerente#2026', DEFAULT_DATABASE = Eventia, CHECK_POLICY = ON;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'eventia_ventas')
    CREATE LOGIN eventia_ventas  WITH PASSWORD = N'Eventia.Ventas#2026',  DEFAULT_DATABASE = Eventia, CHECK_POLICY = ON;
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'eventia_almacen')
    CREATE LOGIN eventia_almacen WITH PASSWORD = N'Eventia.Almacen#2026', DEFAULT_DATABASE = Eventia, CHECK_POLICY = ON;
GO

USE Eventia;
GO

IF USER_ID(N'eventia_login')   IS NULL CREATE USER eventia_login   FOR LOGIN eventia_login;
IF USER_ID(N'eventia_admin')   IS NULL CREATE USER eventia_admin   FOR LOGIN eventia_admin;
IF USER_ID(N'eventia_gerente') IS NULL CREATE USER eventia_gerente FOR LOGIN eventia_gerente;
IF USER_ID(N'eventia_ventas')  IS NULL CREATE USER eventia_ventas  FOR LOGIN eventia_ventas;
IF USER_ID(N'eventia_almacen') IS NULL CREATE USER eventia_almacen FOR LOGIN eventia_almacen;
GO

/* eventia_login solo puede validar credenciales: ningún otro permiso.
   El SP lee y actualiza Usuario por encadenamiento de propiedad (todo es de dbo). */
IF OBJECT_ID(N'dbo.usp_IniciarSesion', N'P') IS NULL
    THROW 50999, N'Falta dbo.usp_IniciarSesion: ejecuta 06–08_SP_*.sql y vuelve a correr este script.', 1;
GRANT EXECUTE ON OBJECT::dbo.usp_IniciarSesion TO eventia_login;
GO

/* =====================================================================
   ROLES DE BASE DE DATOS
   Un rol por perfil de la app; cada usuario de perfil es miembro de su rol.
   Los permisos se dan al ROL, nunca al usuario: para cambiar lo que puede
   hacer Ventas se toca rol_ventas y aplica a todos sus miembros.
   ===================================================================== */
IF DATABASE_PRINCIPAL_ID(N'rol_admin')   IS NULL CREATE ROLE rol_admin;
IF DATABASE_PRINCIPAL_ID(N'rol_gerente') IS NULL CREATE ROLE rol_gerente;
IF DATABASE_PRINCIPAL_ID(N'rol_ventas')  IS NULL CREATE ROLE rol_ventas;
IF DATABASE_PRINCIPAL_ID(N'rol_almacen') IS NULL CREATE ROLE rol_almacen;
GO
ALTER ROLE rol_admin   ADD MEMBER eventia_admin;
ALTER ROLE rol_gerente ADD MEMBER eventia_gerente;
ALTER ROLE rol_ventas  ADD MEMBER eventia_ventas;
ALTER ROLE rol_almacen ADD MEMBER eventia_almacen;
GO

/* ---------------------------------------------------------------------
   REVOKE: versiones anteriores de este script daban permisos directo a los
   usuarios eventia_*. Se retiran para que solo cuente lo que da el rol.
   (eventia_login conserva su único permiso.)
   --------------------------------------------------------------------- */
DECLARE @revocar NVARCHAR(MAX) = N'';
SELECT @revocar += N'REVOKE ' + p.permission_name + N' ON '
       + CASE p.class WHEN 1 THEN N'OBJECT::' + QUOTENAME(OBJECT_SCHEMA_NAME(p.major_id)) + N'.' + QUOTENAME(OBJECT_NAME(p.major_id))
                      WHEN 6 THEN N'TYPE::dbo.' + QUOTENAME(TYPE_NAME(p.major_id)) END
       + N' FROM ' + QUOTENAME(u.name) + N';' + CHAR(10)
FROM sys.database_permissions AS p
JOIN sys.database_principals  AS u ON u.principal_id = p.grantee_principal_id
WHERE u.name IN (N'eventia_admin', N'eventia_gerente', N'eventia_ventas', N'eventia_almacen')
  AND p.class IN (1, 6) AND p.state = 'G';
EXEC sys.sp_executesql @revocar;
GO

/* ---------------------------------------------------------------------
   GRANT según la matriz de CLAUDE.md (una fila por objeto):
     1 todos      · 2 Gerente y Admin · 3 Almacén, Gerente y Admin
     4 Ventas, Gerente y Admin         · 5 solo Admin
   - Listar de catálogos: todos (llenan combos en otras pantallas).
   - Inventario: todos consultan; Almacén, Gerente y Admin editan.
   - Ajustar precio, compras, cancelar y reportes completos: Gerente y Admin.
   - Ventas ve solo los reportes 2 (vw_MasRentados) y 5 (usp_ReporteClientes).
   - Seguridad (usuarios y auditoría): solo Admin.
   - Un SP que recibe un tipo tabla necesita EXECUTE también sobre el tipo.
   --------------------------------------------------------------------- */
DECLARE @permisos TABLE (objeto SYSNAME, clase NVARCHAR(10), permiso NVARCHAR(20), grupo TINYINT);
INSERT INTO @permisos (objeto, clase, permiso, grupo)
SELECT v.objeto, N'OBJECT', IIF(v.objeto LIKE N'vw[_]%', N'SELECT', N'EXECUTE'), v.grupo
FROM (VALUES
    (N'vw_ResumenInicio', 1), (N'vw_ProximosEventos', 1),
    (N'usp_ClienteListar', 4), (N'usp_ClienteObtener', 4), (N'usp_ClienteGuardar', 4), (N'usp_ClienteCambiarActivo', 4), (N'usp_ClienteHistorial', 4),
    (N'usp_CategoriaListar', 1), (N'usp_CategoriaObtener', 2), (N'usp_CategoriaGuardar', 2), (N'usp_CategoriaCambiarActivo', 2),
    (N'usp_TipoEventoListar', 1), (N'usp_TipoEventoObtener', 2), (N'usp_TipoEventoGuardar', 2), (N'usp_TipoEventoCambiarActivo', 2),
    (N'usp_ZonaEntregaListar', 1), (N'usp_ZonaEntregaObtener', 2), (N'usp_ZonaEntregaGuardar', 2), (N'usp_ZonaEntregaCambiarActivo', 2),
    (N'usp_ServicioListar', 1), (N'usp_ServicioObtener', 2), (N'usp_ServicioGuardar', 2), (N'usp_ServicioCambiarActivo', 2),
    (N'usp_MetodoPagoListar', 1), (N'usp_MetodoPagoObtener', 2), (N'usp_MetodoPagoGuardar', 2), (N'usp_MetodoPagoCambiarActivo', 2),
    (N'usp_PuestoListar', 1), (N'usp_PuestoObtener', 2), (N'usp_PuestoGuardar', 2), (N'usp_PuestoCambiarActivo', 2),
    (N'usp_ArticuloListar', 1), (N'usp_ArticuloObtener', 1), (N'usp_ArticuloGuardar', 3), (N'usp_ArticuloCambiarActivo', 3),
    (N'usp_PaqueteListar', 1), (N'usp_PaqueteObtener', 1), (N'usp_PaqueteArticulos', 1), (N'usp_PaqueteGuardar', 3), (N'usp_PaqueteCambiarActivo', 3),
    (N'usp_AjustarPrecioArticulo', 2),
    (N'usp_ProveedorListar', 2), (N'usp_ProveedorObtener', 2), (N'usp_ProveedorGuardar', 2), (N'usp_ProveedorCambiarActivo', 2),
    (N'usp_CompraListar', 2), (N'usp_CompraObtener', 2), (N'usp_CompraDetalle', 2), (N'usp_ArticuloListarParaCompra', 2),
    (N'usp_RegistrarCompra', 2), (N'usp_RecibirCompra', 2), (N'usp_CancelarCompra', 2),
    (N'usp_ConfiguracionReservacion', 4), (N'usp_AutorizarDescuento', 4), (N'usp_ReservacionListar', 4),
    (N'usp_PaqueteListarParaReservacion', 4), (N'usp_ServicioListarParaReservacion', 4),
    (N'usp_RegistrarReservacion', 4), (N'usp_ConfirmarReservacion', 4),
    (N'usp_ReservacionObtener', 4), (N'usp_ReservacionPagos', 4), (N'usp_RegistrarPago', 4), (N'usp_LiquidarReservacion', 4),
    (N'usp_CerrarReservacion', 4), (N'usp_CalcularReembolso', 4), (N'usp_CancelarReservacion', 2),
    (N'usp_EntregaListar', 1), (N'usp_VehiculoListarParaEntrega', 3), (N'usp_EmpleadoListarParaEntrega', 3),
    (N'usp_EntregarReservacion', 3), (N'usp_ReservacionArticulosEntregados', 3), (N'usp_RegistrarRecoleccion', 3),
    (N'usp_ReporteIngresos', 2), (N'vw_MasRentados', 4), (N'usp_ReporteFechasDemanda', 2), (N'usp_ReporteArticulosAgotados', 2),
    (N'usp_ReportePerdidas', 2), (N'usp_ReporteClientes', 4), (N'usp_ReporteActividadEmpleados', 2),
    (N'usp_UsuarioListar', 5), (N'usp_UsuarioObtener', 5), (N'usp_UsuarioGuardar', 5), (N'usp_UsuarioCambiarActivo', 5),
    (N'usp_UsuarioRestablecerContrasena', 5), (N'usp_RolListar', 5), (N'usp_EmpleadoListarSinUsuario', 5),
    (N'usp_AuditoriaListar', 5), (N'usp_AuditoriaTablas', 5),
    -- Funciones escalares que la app consulta directo (Pagos y detalle del cliente).
    (N'fn_SaldoReservacion', 4), (N'fn_ClasificacionCliente', 4)
) AS v(objeto, grupo);

INSERT INTO @permisos VALUES
    (N'tt_PaqueteArticulo', N'TYPE', N'EXECUTE', 3),
    (N'tt_DetalleCompra',   N'TYPE', N'EXECUTE', 2),
    (N'tt_DetalleArticulo', N'TYPE', N'EXECUTE', 4),
    (N'tt_DetallePaquete',  N'TYPE', N'EXECUTE', 4),
    (N'tt_DetalleServicio', N'TYPE', N'EXECUTE', 4),
    (N'tt_Personal',        N'TYPE', N'EXECUTE', 3),
    (N'tt_Conteo',          N'TYPE', N'EXECUTE', 3),
    (N'tt_Ids',             N'TYPE', N'EXECUTE', 5);

DECLARE @faltan NVARCHAR(MAX) = (
    SELECT STRING_AGG(objeto, N', ') FROM @permisos
    WHERE (clase = N'OBJECT' AND OBJECT_ID(N'dbo.' + objeto) IS NULL)
       OR (clase = N'TYPE'   AND TYPE_ID(N'dbo.' + objeto) IS NULL));
IF @faltan IS NOT NULL
BEGIN
    DECLARE @msg NVARCHAR(2048) = N'Faltan objetos (ejecuta 03 a 09 antes de este script): ' + @faltan;
    THROW 50999, @msg, 1;
END;

DECLARE @roles TABLE (grupo TINYINT, rol SYSNAME);
INSERT INTO @roles VALUES
    (1, N'rol_admin'), (1, N'rol_gerente'), (1, N'rol_ventas'), (1, N'rol_almacen'),
    (2, N'rol_admin'), (2, N'rol_gerente'),
    (3, N'rol_admin'), (3, N'rol_gerente'), (3, N'rol_almacen'),
    (4, N'rol_admin'), (4, N'rol_gerente'), (4, N'rol_ventas'),
    (5, N'rol_admin');

DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'GRANT ' + p.permiso + N' ON ' + p.clase + N'::dbo.' + QUOTENAME(p.objeto) + N' TO ' + QUOTENAME(r.rol) + N';' + CHAR(10)
FROM @permisos AS p
JOIN @roles    AS r ON r.grupo = p.grupo;
EXEC sys.sp_executesql @sql;
GO

/* ---------------------------------------------------------------------
   DENY: segunda barrera para lo que nunca debe pasar, aunque alguien
   conceda después un permiso amplio sobre las tablas. No afecta a los SP:
   dentro de ellos rige el encadenamiento de propiedad (todo es de dbo).
   --------------------------------------------------------------------- */
-- El precio de renta solo lo cambia usp_AjustarPrecioArticulo (Gerente o Administrador).
DENY UPDATE ON OBJECT::dbo.Articulo (precio_renta) TO rol_ventas, rol_almacen;
-- La bitácora no se edita ni se borra.
DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.Auditoria TO rol_admin, rol_gerente, rol_ventas, rol_almacen;
-- Regla 12: bajas lógicas. Nadie borra filas directamente.
DENY DELETE ON SCHEMA::dbo TO rol_admin, rol_gerente, rol_ventas, rol_almacen;
-- El hash de las contraseñas no se lee fuera de los SP.
DENY SELECT ON OBJECT::dbo.Usuario (contrasena_hash) TO rol_admin, rol_gerente, rol_ventas, rol_almacen, eventia_login;
GO

/* ---------------------------------------------------------------------
   rol_consulta: solo lectura de catálogos y vistas (§8 de la rúbrica), sin
   usuarios ni auditoría. La app no lo usa: su usuario no tiene login y se
   prueba con EXECUTE AS. El DENY de EXECUTE cubre también los SP.
   --------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'rol_consulta') IS NULL CREATE ROLE rol_consulta;
IF USER_ID(N'eventia_consulta') IS NULL CREATE USER eventia_consulta WITHOUT LOGIN;
ALTER ROLE rol_consulta ADD MEMBER eventia_consulta;
GRANT SELECT ON OBJECT::dbo.vw_SaldoReservacion     TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.vw_ResumenInicio        TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.vw_ProximosEventos      TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.vw_MasRentados          TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.vw_InventarioDisponible TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.vw_PagosPorReservacion  TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.Categoria   TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.TipoEvento  TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.ZonaEntrega TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.Servicio    TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.MetodoPago  TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.Puesto      TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.Articulo    TO rol_consulta;
GRANT SELECT ON OBJECT::dbo.Paquete     TO rol_consulta;
DENY INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::dbo TO rol_consulta;
GO

/* =====================================================================
   DEMOSTRACIÓN: EXECUTE AS USER / REVERT
   Se cambia de identidad dentro de la base para comprobar la matriz.
   HAS_PERMS_BY_NAME devuelve 1 si puede y 0 si no; el UPDATE de prueba no
   cambia nada (WHERE 1 = 0) y además se deshace.
   ===================================================================== */
PRINT N'--- Como eventia_ventas ---';
EXECUTE AS USER = N'eventia_ventas';
SELECT USER_NAME() AS usuario_efectivo,
       HAS_PERMS_BY_NAME(N'dbo.usp_RegistrarReservacion', N'OBJECT', N'EXECUTE')          AS registrar_reservacion,
       HAS_PERMS_BY_NAME(N'dbo.usp_ReporteClientes', N'OBJECT', N'EXECUTE')              AS reporte_clientes,
       HAS_PERMS_BY_NAME(N'dbo.vw_MasRentados', N'OBJECT', N'SELECT')                    AS reporte_mas_rentados,
       HAS_PERMS_BY_NAME(N'dbo.usp_ReporteIngresos', N'OBJECT', N'EXECUTE')              AS reporte_ingresos,
       HAS_PERMS_BY_NAME(N'dbo.usp_AjustarPrecioArticulo', N'OBJECT', N'EXECUTE')        AS ajustar_precio,
       HAS_PERMS_BY_NAME(N'dbo.Articulo', N'OBJECT', N'UPDATE', N'precio_renta', N'COLUMN') AS update_precio_renta;
BEGIN TRY
    BEGIN TRAN;
    UPDATE dbo.Articulo SET precio_renta = precio_renta WHERE 1 = 0;
    ROLLBACK;
    PRINT N'UPDATE de precio_renta: permitido (no debería)';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    PRINT N'UPDATE de precio_renta: ' + ERROR_MESSAGE();
END CATCH;
BEGIN TRY
    EXEC dbo.usp_ReporteIngresos;
END TRY
BEGIN CATCH
    PRINT N'usp_ReporteIngresos: ' + ERROR_MESSAGE();
END CATCH;
REVERT;

PRINT N'--- Como eventia_gerente ---';
EXECUTE AS USER = N'eventia_gerente';
SELECT USER_NAME() AS usuario_efectivo,
       HAS_PERMS_BY_NAME(N'dbo.usp_AjustarPrecioArticulo', N'OBJECT', N'EXECUTE') AS ajustar_precio,
       HAS_PERMS_BY_NAME(N'dbo.usp_ReporteIngresos', N'OBJECT', N'EXECUTE')       AS reporte_ingresos,
       HAS_PERMS_BY_NAME(N'dbo.usp_UsuarioGuardar', N'OBJECT', N'EXECUTE')        AS administrar_usuarios;
REVERT;

PRINT N'--- Como eventia_almacen ---';
EXECUTE AS USER = N'eventia_almacen';
SELECT USER_NAME() AS usuario_efectivo,
       HAS_PERMS_BY_NAME(N'dbo.usp_RegistrarRecoleccion', N'OBJECT', N'EXECUTE') AS registrar_recoleccion,
       HAS_PERMS_BY_NAME(N'dbo.usp_RegistrarPago', N'OBJECT', N'EXECUTE')        AS registrar_pago,
       HAS_PERMS_BY_NAME(N'dbo.usp_ReporteClientes', N'OBJECT', N'EXECUTE')      AS reporte_clientes;
REVERT;

PRINT N'--- Como eventia_admin ---';
EXECUTE AS USER = N'eventia_admin';
SELECT USER_NAME() AS usuario_efectivo,
       HAS_PERMS_BY_NAME(N'dbo.usp_UsuarioGuardar', N'OBJECT', N'EXECUTE')                     AS administrar_usuarios,
       HAS_PERMS_BY_NAME(N'dbo.Auditoria', N'OBJECT', N'DELETE')                               AS borrar_auditoria,
       HAS_PERMS_BY_NAME(N'dbo.Usuario', N'OBJECT', N'SELECT', N'contrasena_hash', N'COLUMN') AS leer_hash;
REVERT;

PRINT N'--- Como eventia_consulta ---';
EXECUTE AS USER = N'eventia_consulta';
SELECT USER_NAME() AS usuario_efectivo,
       HAS_PERMS_BY_NAME(N'dbo.vw_PagosPorReservacion', N'OBJECT', N'SELECT')    AS leer_vista,
       HAS_PERMS_BY_NAME(N'dbo.Articulo', N'OBJECT', N'SELECT')                  AS leer_catalogo,
       HAS_PERMS_BY_NAME(N'dbo.Articulo', N'OBJECT', N'UPDATE')                  AS modificar_catalogo,
       HAS_PERMS_BY_NAME(N'dbo.usp_RegistrarReservacion', N'OBJECT', N'EXECUTE') AS registrar_reservacion,
       HAS_PERMS_BY_NAME(N'dbo.Auditoria', N'OBJECT', N'SELECT')                 AS leer_auditoria;
REVERT;
PRINT N'Identidad restaurada: ' + USER_NAME();
GO

SELECT r.name AS rol, m.name AS miembro
FROM sys.database_role_members AS rm
JOIN sys.database_principals AS r ON r.principal_id = rm.role_principal_id
JOIN sys.database_principals AS m ON m.principal_id = rm.member_principal_id
WHERE r.name = 'db_owner';


GRANT SELECT ON OBJECT::dbo.vw_InventarioDisponible TO rol_admin, rol_gerente, rol_ventas, rol_almacen;
GRANT SELECT ON OBJECT::dbo.vw_PagosPorReservacion  TO rol_admin, rol_gerente, rol_ventas;
GO
SELECT TOP (5) * FROM dbo.vw_InventarioDisponible;
SELECT TOP (5) * FROM dbo.vw_PagosPorReservacion;
