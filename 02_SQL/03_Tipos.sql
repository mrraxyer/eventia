-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   03_Tipos.sql — Tipos tabla para enviar detalles completos a un SP
   Requiere 01_CrearBase.sql. Ejecutar antes de 06–08_SP_*.sql.
   Un tipo no se puede alterar si un SP lo usa: para cambiarlo, borra
   primero los SP que lo reciben (usp_RegistrarCompra, usp_PaqueteGuardar,
   usp_RegistrarReservacion).
   ===================================================================== */
USE Eventia;
GO

-- Renglones de una compra a proveedor (usp_RegistrarCompra).
-- La llave primaria impide mandar el mismo artículo dos veces.
IF TYPE_ID(N'dbo.tt_DetalleCompra') IS NULL
    CREATE TYPE dbo.tt_DetalleCompra AS TABLE (
        id_articulo    INT           NOT NULL PRIMARY KEY,
        cantidad       INT           NOT NULL,
        costo_unitario DECIMAL(10,2) NOT NULL
    );
GO

-- Contenido de un paquete (usp_PaqueteGuardar).
IF TYPE_ID(N'dbo.tt_PaqueteArticulo') IS NULL
    CREATE TYPE dbo.tt_PaqueteArticulo AS TABLE (
        id_articulo INT NOT NULL PRIMARY KEY,
        cantidad    INT NOT NULL
    );
GO

-- Renglones de una reservación (usp_RegistrarReservacion). El precio no viaja:
-- el SP copia el vigente de Articulo, Paquete o Servicio.
IF TYPE_ID(N'dbo.tt_DetalleArticulo') IS NULL
    CREATE TYPE dbo.tt_DetalleArticulo AS TABLE (
        id_articulo INT NOT NULL PRIMARY KEY,
        cantidad    INT NOT NULL
    );
GO

IF TYPE_ID(N'dbo.tt_DetallePaquete') IS NULL
    CREATE TYPE dbo.tt_DetallePaquete AS TABLE (
        id_paquete INT NOT NULL PRIMARY KEY,
        cantidad   INT NOT NULL
    );
GO

-- cantidad decimal: los servicios se cobran por evento, hora o persona (ReservacionServicio.cantidad).
IF TYPE_ID(N'dbo.tt_DetalleServicio') IS NULL
    CREATE TYPE dbo.tt_DetalleServicio AS TABLE (
        id_servicio INT          NOT NULL PRIMARY KEY,
        cantidad    DECIMAL(6,2) NOT NULL
    );
GO

-- Personal asignado al entregar (usp_EntregarReservacion → AsignacionPersonal).
IF TYPE_ID(N'dbo.tt_Personal') IS NULL
    CREATE TYPE dbo.tt_Personal AS TABLE (
        id_empleado INT          NOT NULL PRIMARY KEY,
        tarea       NVARCHAR(60) NOT NULL
    );
GO

-- Conteo al recolectar (usp_RegistrarRecoleccion): lo que volvió bien y dañado; lo faltante se calcula.
IF TYPE_ID(N'dbo.tt_Conteo') IS NULL
    CREATE TYPE dbo.tt_Conteo AS TABLE (
        id_articulo     INT NOT NULL PRIMARY KEY,
        cantidad_buena  INT NOT NULL,
        cantidad_danada INT NOT NULL
    );
GO

-- Lista de ids (roles de un usuario en usp_UsuarioGuardar).
IF TYPE_ID(N'dbo.tt_Ids') IS NULL
    CREATE TYPE dbo.tt_Ids AS TABLE (id INT NOT NULL PRIMARY KEY);
GO
