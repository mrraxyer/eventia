-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE Eventia;
GO

/* =====================================================================
   1. CATÁLOGOS
   ===================================================================== */

-- Categorías de artículos: Mobiliario, Audiovisual, Iluminación, etc.
CREATE TABLE Categoria (
    id_categoria   INT IDENTITY(1,1) NOT NULL,
    nombre         NVARCHAR(60)  NOT NULL,
    descripcion    NVARCHAR(200) NULL,
    activo         BIT NOT NULL CONSTRAINT DF_Categoria_activo DEFAULT (1),
    CONSTRAINT PK_Categoria        PRIMARY KEY (id_categoria),
    CONSTRAINT UQ_Categoria_nombre UNIQUE (nombre)
);
GO

-- Tipos de evento: Boda, XV años, Cumpleaños, Empresarial, etc.
CREATE TABLE TipoEvento (
    id_tipo_evento INT IDENTITY(1,1) NOT NULL,
    nombre         NVARCHAR(60) NOT NULL,
    activo         BIT NOT NULL CONSTRAINT DF_TipoEvento_activo DEFAULT (1),
    CONSTRAINT PK_TipoEvento        PRIMARY KEY (id_tipo_evento),
    CONSTRAINT UQ_TipoEvento_nombre UNIQUE (nombre)
);
GO

-- Estados del ciclo de una reservación. Los ID son fijos (sin IDENTITY)
-- porque los procedimientos almacenados los usan para las transiciones.
CREATE TABLE EstadoReservacion (
    id_estado_reservacion INT NOT NULL,
    nombre                NVARCHAR(30)  NOT NULL,
    descripcion           NVARCHAR(200) NULL,
    aparta_inventario     BIT NOT NULL CONSTRAINT DF_EstadoReservacion_aparta_inventario DEFAULT (0),
    es_final              BIT NOT NULL CONSTRAINT DF_EstadoReservacion_es_final DEFAULT (0),
    CONSTRAINT PK_EstadoReservacion        PRIMARY KEY (id_estado_reservacion),
    CONSTRAINT UQ_EstadoReservacion_nombre UNIQUE (nombre)
);
GO

CREATE TABLE MetodoPago (
    id_metodo_pago INT IDENTITY(1,1) NOT NULL,
    nombre         NVARCHAR(40) NOT NULL,
    activo         BIT NOT NULL CONSTRAINT DF_MetodoPago_activo DEFAULT (1),
    CONSTRAINT PK_MetodoPago        PRIMARY KEY (id_metodo_pago),
    CONSTRAINT UQ_MetodoPago_nombre UNIQUE (nombre)
);
GO

-- Zonas de entrega: determinan el costo del flete
CREATE TABLE ZonaEntrega (
    id_zona_entrega INT IDENTITY(1,1) NOT NULL,
    nombre          NVARCHAR(60)  NOT NULL,
    costo_flete     DECIMAL(10,2) NOT NULL,
    activo          BIT NOT NULL CONSTRAINT DF_ZonaEntrega_activo DEFAULT (1),
    CONSTRAINT PK_ZonaEntrega             PRIMARY KEY (id_zona_entrega),
    CONSTRAINT UQ_ZonaEntrega_nombre      UNIQUE (nombre),
    CONSTRAINT CK_ZonaEntrega_costo_flete CHECK (costo_flete >= 0)
);
GO

-- Puestos del personal: Vendedor, Almacenista, Chofer, Montador, DJ, Mesero
CREATE TABLE Puesto (
    id_puesto INT IDENTITY(1,1) NOT NULL,
    nombre    NVARCHAR(40) NOT NULL,
    activo    BIT NOT NULL CONSTRAINT DF_Puesto_activo DEFAULT (1),
    CONSTRAINT PK_Puesto        PRIMARY KEY (id_puesto),
    CONSTRAINT UQ_Puesto_nombre UNIQUE (nombre)
);
GO

-- Servicios con personal propio: DJ, montaje, meseros.
-- id_puesto indica qué puesto presta el servicio (NULL si no requiere personal).
CREATE TABLE Servicio (
    id_servicio INT IDENTITY(1,1) NOT NULL,
    id_puesto   INT NULL,
    nombre      NVARCHAR(60)  NOT NULL,
    descripcion NVARCHAR(200) NULL,
    unidad      NVARCHAR(10)  NOT NULL CONSTRAINT DF_Servicio_unidad DEFAULT (N'evento'),
    precio      DECIMAL(10,2) NOT NULL,
    activo      BIT NOT NULL CONSTRAINT DF_Servicio_activo DEFAULT (1),
    CONSTRAINT PK_Servicio        PRIMARY KEY (id_servicio),
    CONSTRAINT FK_Servicio_Puesto FOREIGN KEY (id_puesto) REFERENCES Puesto (id_puesto),
    CONSTRAINT UQ_Servicio_nombre UNIQUE (nombre),
    CONSTRAINT CK_Servicio_unidad CHECK (unidad IN (N'evento', N'hora', N'persona')),
    CONSTRAINT CK_Servicio_precio CHECK (precio > 0)
);
GO

/* =====================================================================
   2. ENTIDADES MAESTRAS
   ===================================================================== */

CREATE TABLE Cliente (
    id_cliente     INT IDENTITY(1,1) NOT NULL,
    nombre         NVARCHAR(60)  NOT NULL,
    apellidos      NVARCHAR(80)  NOT NULL,
    telefono       VARCHAR(10)   NOT NULL,
    correo         NVARCHAR(100) NULL,      -- opcional: no todos los clientes dan correo
    rfc            VARCHAR(13)   NULL,      -- opcional: solo si pide factura
    direccion      NVARCHAR(250) NULL,
    fecha_registro DATETIME2(0)  NOT NULL CONSTRAINT DF_Cliente_fecha_registro DEFAULT (SYSDATETIME()),
    activo         BIT NOT NULL CONSTRAINT DF_Cliente_activo DEFAULT (1),
    CONSTRAINT PK_Cliente          PRIMARY KEY (id_cliente),
    CONSTRAINT UQ_Cliente_telefono UNIQUE (telefono),
    CONSTRAINT CK_Cliente_telefono CHECK (LEN(telefono) = 10 AND telefono NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_Cliente_correo   CHECK (correo IS NULL OR correo LIKE N'%_@_%._%'),
    CONSTRAINT CK_Cliente_rfc      CHECK (rfc IS NULL OR LEN(rfc) IN (12, 13))
);
GO

-- El correo es opcional pero, si existe, no se repite.
-- Un UNIQUE normal solo admite un NULL, por eso se usa un índice filtrado.
CREATE UNIQUE INDEX UX_Cliente_correo ON Cliente (correo) WHERE correo IS NOT NULL;
GO

CREATE TABLE Empleado (
    id_empleado   INT IDENTITY(1,1) NOT NULL,
    id_puesto     INT NOT NULL,
    nombre        NVARCHAR(60) NOT NULL,
    apellidos     NVARCHAR(80) NOT NULL,
    telefono      VARCHAR(10)  NOT NULL,
    correo        NVARCHAR(100) NULL,
    fecha_ingreso DATE NOT NULL CONSTRAINT DF_Empleado_fecha_ingreso DEFAULT (CAST(SYSDATETIME() AS DATE)),
    activo        BIT  NOT NULL CONSTRAINT DF_Empleado_activo DEFAULT (1),
    CONSTRAINT PK_Empleado          PRIMARY KEY (id_empleado),
    CONSTRAINT FK_Empleado_Puesto   FOREIGN KEY (id_puesto) REFERENCES Puesto (id_puesto),
    CONSTRAINT CK_Empleado_telefono CHECK (LEN(telefono) = 10 AND telefono NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_Empleado_correo   CHECK (correo IS NULL OR correo LIKE N'%_@_%._%')
);
GO

-- Roles de la aplicación (Administrador, Gerente, Ventas, Almacén).
-- Se corresponden con los roles de base de datos de 10_Seguridad.sql.
CREATE TABLE Rol (
    id_rol      INT IDENTITY(1,1) NOT NULL,
    nombre      NVARCHAR(30)  NOT NULL,
    descripcion NVARCHAR(200) NULL,
    CONSTRAINT PK_Rol        PRIMARY KEY (id_rol),
    CONSTRAINT UQ_Rol_nombre UNIQUE (nombre)
);
GO

-- No todo empleado entra al sistema (choferes, meseros): Usuario es aparte.
CREATE TABLE Usuario (
    id_usuario      INT IDENTITY(1,1) NOT NULL,
    id_empleado     INT NOT NULL,
    nombre_usuario  VARCHAR(30)   NOT NULL,
    contrasena_hash VARBINARY(64) NOT NULL,   -- SHA2_256 de la contraseña, nunca texto plano
    ultimo_acceso   DATETIME2(0)  NULL,       -- NULL mientras no inicie sesión
    fecha_creacion  DATETIME2(0)  NOT NULL CONSTRAINT DF_Usuario_fecha_creacion DEFAULT (SYSDATETIME()),
    activo          BIT NOT NULL CONSTRAINT DF_Usuario_activo DEFAULT (1),
    CONSTRAINT PK_Usuario                PRIMARY KEY (id_usuario),
    CONSTRAINT FK_Usuario_Empleado       FOREIGN KEY (id_empleado) REFERENCES Empleado (id_empleado),
    CONSTRAINT UQ_Usuario_nombre_usuario UNIQUE (nombre_usuario),
    CONSTRAINT UQ_Usuario_id_empleado    UNIQUE (id_empleado),     -- un usuario por empleado
    CONSTRAINT CK_Usuario_nombre_usuario CHECK (LEN(nombre_usuario) >= 4)
);
GO

CREATE TABLE Proveedor (
    id_proveedor INT IDENTITY(1,1) NOT NULL,
    razon_social NVARCHAR(120) NOT NULL,
    rfc          VARCHAR(13)   NOT NULL,
    contacto     NVARCHAR(100) NULL,
    telefono     VARCHAR(10)   NOT NULL,
    correo       NVARCHAR(100) NULL,
    activo       BIT NOT NULL CONSTRAINT DF_Proveedor_activo DEFAULT (1),
    CONSTRAINT PK_Proveedor          PRIMARY KEY (id_proveedor),
    CONSTRAINT UQ_Proveedor_rfc      UNIQUE (rfc),
    CONSTRAINT CK_Proveedor_rfc      CHECK (LEN(rfc) IN (12, 13)),
    CONSTRAINT CK_Proveedor_telefono CHECK (LEN(telefono) = 10 AND telefono NOT LIKE '%[^0-9]%')
);
GO

-- Artículos rentables por cantidad (100 sillas iguales = un registro).
-- existencia_total: piezas que posee el negocio.
-- existencia_mantenimiento: piezas dañadas que no se pueden rentar.
-- La disponibilidad por fecha se calcula con una función, no se guarda.
CREATE TABLE Articulo (
    id_articulo              INT IDENTITY(1,1) NOT NULL,
    id_categoria             INT NOT NULL,
    sku                      VARCHAR(20)   NOT NULL,
    nombre                   NVARCHAR(100) NOT NULL,
    descripcion              NVARCHAR(250) NULL,
    precio_renta             DECIMAL(10,2) NOT NULL,
    costo_reposicion         DECIMAL(10,2) NOT NULL,
    existencia_total         INT NOT NULL CONSTRAINT DF_Articulo_existencia_total DEFAULT (0),
    existencia_mantenimiento INT NOT NULL CONSTRAINT DF_Articulo_existencia_mantenimiento DEFAULT (0),
    activo                   BIT NOT NULL CONSTRAINT DF_Articulo_activo DEFAULT (1),
    CONSTRAINT PK_Articulo                  PRIMARY KEY (id_articulo),
    CONSTRAINT FK_Articulo_Categoria        FOREIGN KEY (id_categoria) REFERENCES Categoria (id_categoria),
    CONSTRAINT UQ_Articulo_sku              UNIQUE (sku),
    CONSTRAINT CK_Articulo_precio_renta     CHECK (precio_renta > 0),
    CONSTRAINT CK_Articulo_costo_reposicion CHECK (costo_reposicion > 0),
    CONSTRAINT CK_Articulo_existencias      CHECK (existencia_total >= 0
                                                   AND existencia_mantenimiento >= 0
                                                   AND existencia_mantenimiento <= existencia_total)
);
GO

-- Paquetes con precio especial (p. ej. "Paquete 100 personas").
-- id_tipo_evento es opcional: un paquete puede servir a cualquier evento.
CREATE TABLE Paquete (
    id_paquete     INT IDENTITY(1,1) NOT NULL,
    id_tipo_evento INT NULL,
    nombre         NVARCHAR(80)  NOT NULL,
    descripcion    NVARCHAR(250) NULL,
    precio         DECIMAL(10,2) NOT NULL,
    activo         BIT NOT NULL CONSTRAINT DF_Paquete_activo DEFAULT (1),
    CONSTRAINT PK_Paquete            PRIMARY KEY (id_paquete),
    CONSTRAINT FK_Paquete_TipoEvento FOREIGN KEY (id_tipo_evento) REFERENCES TipoEvento (id_tipo_evento),
    CONSTRAINT UQ_Paquete_nombre     UNIQUE (nombre),
    CONSTRAINT CK_Paquete_precio     CHECK (precio > 0)
);
GO

CREATE TABLE Vehiculo (
    id_vehiculo  INT IDENTITY(1,1) NOT NULL,
    placas       VARCHAR(10)   NOT NULL,
    descripcion  NVARCHAR(100) NOT NULL,
    capacidad_kg INT NOT NULL,
    activo       BIT NOT NULL CONSTRAINT DF_Vehiculo_activo DEFAULT (1),
    CONSTRAINT PK_Vehiculo              PRIMARY KEY (id_vehiculo),
    CONSTRAINT UQ_Vehiculo_placas       UNIQUE (placas),
    CONSTRAINT CK_Vehiculo_capacidad_kg CHECK (capacidad_kg > 0)
);
GO

/* =====================================================================
   3. RELACIONES MUCHOS A MUCHOS
   ===================================================================== */

-- Qué artículos y cuántos incluye cada paquete
CREATE TABLE PaqueteArticulo (
    id_paquete  INT NOT NULL,
    id_articulo INT NOT NULL,
    cantidad    INT NOT NULL,
    CONSTRAINT PK_PaqueteArticulo          PRIMARY KEY (id_paquete, id_articulo),
    CONSTRAINT FK_PaqueteArticulo_Paquete  FOREIGN KEY (id_paquete)  REFERENCES Paquete (id_paquete),
    CONSTRAINT FK_PaqueteArticulo_Articulo FOREIGN KEY (id_articulo) REFERENCES Articulo (id_articulo),
    CONSTRAINT CK_PaqueteArticulo_cantidad CHECK (cantidad > 0)
);
GO

-- Qué proveedor surte cada artículo y a qué costo
CREATE TABLE ProveedorArticulo (
    id_proveedor   INT NOT NULL,
    id_articulo    INT NOT NULL,
    costo_unitario DECIMAL(10,2) NOT NULL,
    dias_entrega   INT NULL,                -- NULL si el proveedor no lo especifica
    CONSTRAINT PK_ProveedorArticulo                PRIMARY KEY (id_proveedor, id_articulo),
    CONSTRAINT FK_ProveedorArticulo_Proveedor      FOREIGN KEY (id_proveedor) REFERENCES Proveedor (id_proveedor),
    CONSTRAINT FK_ProveedorArticulo_Articulo       FOREIGN KEY (id_articulo)  REFERENCES Articulo (id_articulo),
    CONSTRAINT CK_ProveedorArticulo_costo_unitario CHECK (costo_unitario > 0),
    CONSTRAINT CK_ProveedorArticulo_dias_entrega   CHECK (dias_entrega IS NULL OR dias_entrega >= 0)
);
GO

-- Un usuario puede tener uno o más roles
CREATE TABLE UsuarioRol (
    id_usuario       INT NOT NULL,
    id_rol           INT NOT NULL,
    fecha_asignacion DATETIME2(0) NOT NULL CONSTRAINT DF_UsuarioRol_fecha_asignacion DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_UsuarioRol         PRIMARY KEY (id_usuario, id_rol),
    CONSTRAINT FK_UsuarioRol_Usuario FOREIGN KEY (id_usuario) REFERENCES Usuario (id_usuario),
    CONSTRAINT FK_UsuarioRol_Rol     FOREIGN KEY (id_rol)     REFERENCES Rol (id_rol)
);
GO

/* =====================================================================
   4. PROCESOS Y DETALLES
   ===================================================================== */

-- 4.1 RESERVACIÓN (encabezado) ----------------------------------------
-- El inventario queda ocupado de fecha_entrega a fecha_recoleccion.
-- total es columna calculada para que siempre sea consistente.
CREATE TABLE Reservacion (
    id_reservacion        INT IDENTITY(1,1) NOT NULL,
    folio                 VARCHAR(12)   NOT NULL,          -- EV-2026-0001
    id_cliente            INT NOT NULL,
    id_tipo_evento        INT NOT NULL,
    id_zona_entrega       INT NOT NULL,
    id_estado_reservacion INT NOT NULL CONSTRAINT DF_Reservacion_id_estado_reservacion DEFAULT (1),
    id_usuario_registra   INT NOT NULL,
    id_usuario_autoriza   INT NULL,                        -- solo si el descuento lo requiere
    id_vehiculo           INT NULL,                        -- se asigna al preparar la entrega
    fecha_registro        DATETIME2(0)  NOT NULL CONSTRAINT DF_Reservacion_fecha_registro DEFAULT (SYSDATETIME()),
    fecha_evento          DATE          NOT NULL,
    fecha_entrega         DATETIME2(0)  NOT NULL,
    fecha_recoleccion     DATETIME2(0)  NOT NULL,
    direccion_evento      NVARCHAR(250) NOT NULL,
    num_invitados         INT           NOT NULL,
    subtotal              DECIMAL(12,2) NOT NULL CONSTRAINT DF_Reservacion_subtotal DEFAULT (0),
    descuento_pct         DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Reservacion_descuento_pct DEFAULT (0),
    costo_flete           DECIMAL(10,2) NOT NULL CONSTRAINT DF_Reservacion_costo_flete DEFAULT (0),
    deposito_garantia     DECIMAL(10,2) NOT NULL CONSTRAINT DF_Reservacion_deposito_garantia DEFAULT (0),
    total AS CAST(subtotal * (1 - descuento_pct / 100) + costo_flete AS DECIMAL(12,2)) PERSISTED,
    notas                 NVARCHAR(500) NULL,
    CONSTRAINT PK_Reservacion                      PRIMARY KEY (id_reservacion),
    CONSTRAINT FK_Reservacion_Cliente              FOREIGN KEY (id_cliente)            REFERENCES Cliente (id_cliente),
    CONSTRAINT FK_Reservacion_TipoEvento           FOREIGN KEY (id_tipo_evento)        REFERENCES TipoEvento (id_tipo_evento),
    CONSTRAINT FK_Reservacion_ZonaEntrega          FOREIGN KEY (id_zona_entrega)       REFERENCES ZonaEntrega (id_zona_entrega),
    CONSTRAINT FK_Reservacion_EstadoReservacion    FOREIGN KEY (id_estado_reservacion) REFERENCES EstadoReservacion (id_estado_reservacion),
    CONSTRAINT FK_Reservacion_Usuario_registra     FOREIGN KEY (id_usuario_registra)   REFERENCES Usuario (id_usuario),
    CONSTRAINT FK_Reservacion_Usuario_autoriza     FOREIGN KEY (id_usuario_autoriza)   REFERENCES Usuario (id_usuario),
    CONSTRAINT FK_Reservacion_Vehiculo             FOREIGN KEY (id_vehiculo)           REFERENCES Vehiculo (id_vehiculo),
    CONSTRAINT UQ_Reservacion_folio                UNIQUE (folio),
    -- El evento no puede quedar en una fecha anterior al registro
    CONSTRAINT CK_Reservacion_fecha_evento         CHECK (fecha_evento >= CAST(fecha_registro AS DATE)),
    -- Se entrega antes de recolectar, y el evento cae entre ambas fechas
    CONSTRAINT CK_Reservacion_rango_fechas         CHECK (fecha_entrega < fecha_recoleccion
                                                          AND CAST(fecha_entrega AS DATE) <= fecha_evento
                                                          AND CAST(fecha_recoleccion AS DATE) >= fecha_evento),
    CONSTRAINT CK_Reservacion_num_invitados        CHECK (num_invitados > 0),
    CONSTRAINT CK_Reservacion_importes             CHECK (subtotal >= 0 AND costo_flete >= 0 AND deposito_garantia >= 0),
    CONSTRAINT CK_Reservacion_descuento_pct        CHECK (descuento_pct BETWEEN 0 AND 30),
    -- Un descuento mayor a 10 % exige quién lo autorizó
    CONSTRAINT CK_Reservacion_descuento_autorizado CHECK (descuento_pct <= 10 OR id_usuario_autoriza IS NOT NULL)
);
GO

-- Acelera la búsqueda de reservaciones que se traslapan en fechas
CREATE INDEX IX_Reservacion_fechas
    ON Reservacion (fecha_entrega, fecha_recoleccion)
    INCLUDE (id_estado_reservacion, id_vehiculo);
GO

-- 4.2 DETALLES DE LA RESERVACIÓN --------------------------------------
-- precio_unitario se copia al reservar: un cambio de precio posterior
-- no altera reservaciones ya hechas.

-- Artículos sueltos
CREATE TABLE DetalleReservacion (
    id_detalle_reservacion INT IDENTITY(1,1) NOT NULL,
    id_reservacion         INT NOT NULL,
    id_articulo            INT NOT NULL,
    cantidad               INT NOT NULL,
    precio_unitario        DECIMAL(10,2) NOT NULL,
    importe AS CAST(cantidad * precio_unitario AS DECIMAL(12,2)) PERSISTED,
    CONSTRAINT PK_DetalleReservacion                 PRIMARY KEY (id_detalle_reservacion),
    CONSTRAINT FK_DetalleReservacion_Reservacion     FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_DetalleReservacion_Articulo        FOREIGN KEY (id_articulo)    REFERENCES Articulo (id_articulo),
    CONSTRAINT UQ_DetalleReservacion_articulo        UNIQUE (id_reservacion, id_articulo),
    CONSTRAINT CK_DetalleReservacion_cantidad        CHECK (cantidad > 0),
    CONSTRAINT CK_DetalleReservacion_precio_unitario CHECK (precio_unitario >= 0)
);
GO

CREATE INDEX IX_DetalleReservacion_articulo ON DetalleReservacion (id_articulo) INCLUDE (cantidad);
GO

-- Paquetes (su contenido sale de PaqueteArticulo)
CREATE TABLE ReservacionPaquete (
    id_reservacion  INT NOT NULL,
    id_paquete      INT NOT NULL,
    cantidad        INT NOT NULL,
    precio_unitario DECIMAL(10,2) NOT NULL,
    importe AS CAST(cantidad * precio_unitario AS DECIMAL(12,2)) PERSISTED,
    CONSTRAINT PK_ReservacionPaquete                 PRIMARY KEY (id_reservacion, id_paquete),
    CONSTRAINT FK_ReservacionPaquete_Reservacion     FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_ReservacionPaquete_Paquete         FOREIGN KEY (id_paquete)     REFERENCES Paquete (id_paquete),
    CONSTRAINT CK_ReservacionPaquete_cantidad        CHECK (cantidad > 0),
    CONSTRAINT CK_ReservacionPaquete_precio_unitario CHECK (precio_unitario >= 0)
);
GO

-- Servicios (cantidad = eventos, horas o personas según Servicio.unidad)
CREATE TABLE ReservacionServicio (
    id_reservacion  INT NOT NULL,
    id_servicio     INT NOT NULL,
    cantidad        DECIMAL(6,2) NOT NULL,
    precio_unitario DECIMAL(10,2) NOT NULL,
    importe AS CAST(cantidad * precio_unitario AS DECIMAL(12,2)) PERSISTED,
    CONSTRAINT PK_ReservacionServicio                 PRIMARY KEY (id_reservacion, id_servicio),
    CONSTRAINT FK_ReservacionServicio_Reservacion     FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_ReservacionServicio_Servicio        FOREIGN KEY (id_servicio)    REFERENCES Servicio (id_servicio),
    CONSTRAINT CK_ReservacionServicio_cantidad        CHECK (cantidad > 0),
    CONSTRAINT CK_ReservacionServicio_precio_unitario CHECK (precio_unitario >= 0)
);
GO

-- Personal asignado al evento (N:M Reservacion–Empleado).
-- Que un empleado no esté en dos eventos a la vez se valida en el SP.
CREATE TABLE AsignacionPersonal (
    id_reservacion INT NOT NULL,
    id_empleado    INT NOT NULL,
    tarea          NVARCHAR(60) NOT NULL,      -- Chofer, Montaje, DJ, Mesero…
    CONSTRAINT PK_AsignacionPersonal             PRIMARY KEY (id_reservacion, id_empleado),
    CONSTRAINT FK_AsignacionPersonal_Reservacion FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_AsignacionPersonal_Empleado    FOREIGN KEY (id_empleado)    REFERENCES Empleado (id_empleado)
);
GO

-- 4.3 PAGOS ------------------------------------------------------------
-- El monto siempre es positivo; tipo_pago indica si entra o sale dinero
-- (Reembolso y DevolucionDeposito son salidas).
CREATE TABLE Pago (
    id_pago        INT IDENTITY(1,1) NOT NULL,
    id_reservacion INT NOT NULL,
    id_metodo_pago INT NOT NULL,
    id_usuario     INT NOT NULL,
    fecha_pago     DATETIME2(0)  NOT NULL CONSTRAINT DF_Pago_fecha_pago DEFAULT (SYSDATETIME()),
    tipo_pago      VARCHAR(20)   NOT NULL,
    monto          DECIMAL(12,2) NOT NULL,
    referencia     NVARCHAR(60)  NULL,         -- folio de transferencia o terminal
    CONSTRAINT PK_Pago             PRIMARY KEY (id_pago),
    CONSTRAINT FK_Pago_Reservacion FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_Pago_MetodoPago  FOREIGN KEY (id_metodo_pago) REFERENCES MetodoPago (id_metodo_pago),
    CONSTRAINT FK_Pago_Usuario     FOREIGN KEY (id_usuario)     REFERENCES Usuario (id_usuario),
    CONSTRAINT CK_Pago_tipo_pago   CHECK (tipo_pago IN ('Anticipo', 'Liquidacion', 'Deposito',
                                                       'Cargo', 'Reembolso', 'DevolucionDeposito')),
    CONSTRAINT CK_Pago_monto       CHECK (monto > 0)
);
GO

-- 4.4 RECOLECCIÓN (encabezado y detalle) -------------------------------
-- Una recolección por reservación.
CREATE TABLE Recoleccion (
    id_recoleccion    INT IDENTITY(1,1) NOT NULL,
    id_reservacion    INT NOT NULL,
    id_usuario        INT NOT NULL,
    fecha_recoleccion DATETIME2(0)  NOT NULL CONSTRAINT DF_Recoleccion_fecha_recoleccion DEFAULT (SYSDATETIME()),
    total_cargos      DECIMAL(12,2) NOT NULL CONSTRAINT DF_Recoleccion_total_cargos DEFAULT (0),
    observaciones     NVARCHAR(500) NULL,
    CONSTRAINT PK_Recoleccion              PRIMARY KEY (id_recoleccion),
    CONSTRAINT FK_Recoleccion_Reservacion  FOREIGN KEY (id_reservacion) REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_Recoleccion_Usuario      FOREIGN KEY (id_usuario)     REFERENCES Usuario (id_usuario),
    CONSTRAINT UQ_Recoleccion_reservacion  UNIQUE (id_reservacion),
    CONSTRAINT CK_Recoleccion_total_cargos CHECK (total_cargos >= 0)
);
GO

-- Conteo por artículo: lo que se entregó, lo que volvió bien y dañado.
-- Lo faltante se calcula; el cargo se cobra con el costo de reposición.
CREATE TABLE DetalleRecoleccion (
    id_detalle_recoleccion INT IDENTITY(1,1) NOT NULL,
    id_recoleccion         INT NOT NULL,
    id_articulo            INT NOT NULL,
    cantidad_entregada     INT NOT NULL,
    cantidad_buena         INT NOT NULL,
    cantidad_danada        INT NOT NULL CONSTRAINT DF_DetalleRecoleccion_cantidad_danada DEFAULT (0),
    cantidad_faltante AS (cantidad_entregada - cantidad_buena - cantidad_danada) PERSISTED,
    cargo                  DECIMAL(12,2) NOT NULL CONSTRAINT DF_DetalleRecoleccion_cargo DEFAULT (0),
    CONSTRAINT PK_DetalleRecoleccion             PRIMARY KEY (id_detalle_recoleccion),
    CONSTRAINT FK_DetalleRecoleccion_Recoleccion FOREIGN KEY (id_recoleccion) REFERENCES Recoleccion (id_recoleccion),
    CONSTRAINT FK_DetalleRecoleccion_Articulo    FOREIGN KEY (id_articulo)    REFERENCES Articulo (id_articulo),
    CONSTRAINT UQ_DetalleRecoleccion_articulo    UNIQUE (id_recoleccion, id_articulo),
    CONSTRAINT CK_DetalleRecoleccion_cantidades  CHECK (cantidad_entregada > 0
                                                        AND cantidad_buena >= 0
                                                        AND cantidad_danada >= 0
                                                        AND cantidad_buena + cantidad_danada <= cantidad_entregada),
    CONSTRAINT CK_DetalleRecoleccion_cargo       CHECK (cargo >= 0)
);
GO

-- 4.5 COMPRA A PROVEEDORES (encabezado y detalle) ----------------------
CREATE TABLE Compra (
    id_compra    INT IDENTITY(1,1) NOT NULL,
    folio        VARCHAR(12)   NOT NULL,       -- CO-2026-0001
    id_proveedor INT NOT NULL,
    id_usuario   INT NOT NULL,
    fecha_compra DATETIME2(0)  NOT NULL CONSTRAINT DF_Compra_fecha_compra DEFAULT (SYSDATETIME()),
    estado       VARCHAR(12)   NOT NULL CONSTRAINT DF_Compra_estado DEFAULT ('Registrada'),
    total        DECIMAL(12,2) NOT NULL CONSTRAINT DF_Compra_total DEFAULT (0),
    CONSTRAINT PK_Compra           PRIMARY KEY (id_compra),
    CONSTRAINT FK_Compra_Proveedor FOREIGN KEY (id_proveedor) REFERENCES Proveedor (id_proveedor),
    CONSTRAINT FK_Compra_Usuario   FOREIGN KEY (id_usuario)   REFERENCES Usuario (id_usuario),
    CONSTRAINT UQ_Compra_folio     UNIQUE (folio),
    CONSTRAINT CK_Compra_estado    CHECK (estado IN ('Registrada', 'Recibida', 'Cancelada')),
    CONSTRAINT CK_Compra_total     CHECK (total >= 0)
);
GO

CREATE TABLE DetalleCompra (
    id_detalle_compra INT IDENTITY(1,1) NOT NULL,
    id_compra         INT NOT NULL,
    id_articulo       INT NOT NULL,
    cantidad          INT NOT NULL,
    costo_unitario    DECIMAL(10,2) NOT NULL,
    importe AS CAST(cantidad * costo_unitario AS DECIMAL(12,2)) PERSISTED,
    CONSTRAINT PK_DetalleCompra                PRIMARY KEY (id_detalle_compra),
    CONSTRAINT FK_DetalleCompra_Compra         FOREIGN KEY (id_compra)   REFERENCES Compra (id_compra),
    CONSTRAINT FK_DetalleCompra_Articulo       FOREIGN KEY (id_articulo) REFERENCES Articulo (id_articulo),
    CONSTRAINT UQ_DetalleCompra_articulo       UNIQUE (id_compra, id_articulo),
    CONSTRAINT CK_DetalleCompra_cantidad       CHECK (cantidad > 0),
    CONSTRAINT CK_DetalleCompra_costo_unitario CHECK (costo_unitario > 0)
);
GO

/* =====================================================================
   5. AUDITORÍA Y SOPORTE
   ===================================================================== */

-- Lo llena un trigger cada vez que cambia el estado de una reservación
CREATE TABLE HistorialEstadoReservacion (
    id_historial       INT IDENTITY(1,1) NOT NULL,
    id_reservacion     INT NOT NULL,
    id_estado_anterior INT NULL,                -- NULL en el primer registro
    id_estado_nuevo    INT NOT NULL,
    id_usuario         INT NULL,                -- NULL si el cambio no vino de la aplicación
    fecha_cambio       DATETIME2(0) NOT NULL CONSTRAINT DF_HistorialEstadoReservacion_fecha_cambio DEFAULT (SYSDATETIME()),
    comentario         NVARCHAR(250) NULL,
    CONSTRAINT PK_HistorialEstadoReservacion                PRIMARY KEY (id_historial),
    CONSTRAINT FK_HistorialEstadoReservacion_Reservacion    FOREIGN KEY (id_reservacion)     REFERENCES Reservacion (id_reservacion),
    CONSTRAINT FK_HistorialEstadoReservacion_Estado_anterior FOREIGN KEY (id_estado_anterior) REFERENCES EstadoReservacion (id_estado_reservacion),
    CONSTRAINT FK_HistorialEstadoReservacion_Estado_nuevo   FOREIGN KEY (id_estado_nuevo)    REFERENCES EstadoReservacion (id_estado_reservacion),
    CONSTRAINT FK_HistorialEstadoReservacion_Usuario        FOREIGN KEY (id_usuario)         REFERENCES Usuario (id_usuario),
    CONSTRAINT CK_HistorialEstadoReservacion_cambio         CHECK (id_estado_anterior IS NULL OR id_estado_anterior <> id_estado_nuevo)
);
GO

-- Bitácora central de cambios sensibles (precios, descuentos, cancelaciones).
-- id_usuario es el usuario de la aplicación (SESSION_CONTEXT);
-- usuario_bd es el inicio de sesión de SQL Server.
CREATE TABLE Auditoria (
    id_auditoria   BIGINT IDENTITY(1,1) NOT NULL,
    tabla_afectada NVARCHAR(60)  NOT NULL,
    operacion      VARCHAR(6)    NOT NULL,
    id_registro    NVARCHAR(40)  NOT NULL,
    campo          NVARCHAR(60)  NULL,          -- NULL en INSERT/DELETE de fila completa
    valor_anterior NVARCHAR(400) NULL,
    valor_nuevo    NVARCHAR(400) NULL,
    id_usuario     INT NULL,
    usuario_bd     NVARCHAR(128) NOT NULL CONSTRAINT DF_Auditoria_usuario_bd DEFAULT (SUSER_SNAME()),
    fecha          DATETIME2(0)  NOT NULL CONSTRAINT DF_Auditoria_fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Auditoria           PRIMARY KEY (id_auditoria),
    CONSTRAINT FK_Auditoria_Usuario   FOREIGN KEY (id_usuario) REFERENCES Usuario (id_usuario),
    CONSTRAINT CK_Auditoria_operacion CHECK (operacion IN ('INSERT', 'UPDATE', 'DELETE'))
);
GO

-- Parámetros del negocio que pueden cambiar sin modificar código
CREATE TABLE Configuracion (
    clave              VARCHAR(40)   NOT NULL,
    valor              NVARCHAR(100) NOT NULL,
    descripcion        NVARCHAR(250) NULL,
    fecha_modificacion DATETIME2(0)  NOT NULL CONSTRAINT DF_Configuracion_fecha_modificacion DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Configuracion PRIMARY KEY (clave)
);
GO

/* =====================================================================
   6. DATOS BASE DEL SISTEMA
   Valores que el modelo necesita para funcionar. Los datos de prueba
   (clientes, artículos, reservaciones) van en 11_DatosDemo.sql.
   ===================================================================== */

INSERT INTO EstadoReservacion (id_estado_reservacion, nombre, descripcion, aparta_inventario, es_final) VALUES
    (1, N'Pendiente',   N'Registrada, sin anticipo; no aparta inventario',          0, 0),
    (2, N'Confirmada',  N'Anticipo pagado; el inventario queda apartado',            1, 0),
    (3, N'Liquidada',   N'Saldo y depósito pagados; lista para entregar',            1, 0),
    (4, N'Entregada',   N'Mobiliario y equipo en el lugar del evento',               1, 0),
    (5, N'Recolectada', N'Inventario de regreso; faltantes y daños registrados',     0, 0),
    (6, N'Cerrada',     N'Cargos cobrados y depósito devuelto',                      0, 1),
    (7, N'Cancelada',   N'Cancelada antes de la entrega; inventario liberado',       0, 1);
GO

INSERT INTO Configuracion (clave, valor, descripcion) VALUES
    ('ANTICIPO_MIN_PCT',          N'30', N'Porcentaje mínimo del total para confirmar una reservación'),
    ('DESCUENTO_SIN_AUT_PCT',     N'10', N'Descuento máximo que Ventas puede aplicar sin autorización'),
    ('DEPOSITO_PCT',              N'20', N'Depósito en garantía como porcentaje del subtotal'),
    ('REEMBOLSO_TOTAL_DIAS',      N'15', N'Días de anticipación para reembolso del 100 % del anticipo'),
    ('REEMBOLSO_PARCIAL_DIAS',    N'7',  N'Días de anticipación para reembolso del 50 % del anticipo'),
    ('DIAS_MAX_ANTICIPACION',     N'365', N'Días máximos de anticipación para reservar');
GO

INSERT INTO Rol (nombre, descripcion) VALUES
    (N'Administrador', N'Configuración, usuarios, permisos y auditoría'),
    (N'Gerente',       N'Autoriza descuentos y cancelaciones, ajusta precios, consulta reportes'),
    (N'Ventas',        N'Atiende clientes, registra reservaciones y pagos'),
    (N'Almacén',       N'Prepara entregas y registra recolecciones');
GO
