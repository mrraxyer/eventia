-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   11_DatosDemo.sql — Datos de prueba
   Requiere 01_CrearBase.sql y 02_CrearTablas.sql. Se puede ejecutar varias veces.

   Usuarios de prueba (contraseña de todos: Eventia2026):
     admin1      Administrador
     gerente1    Gerente
     vendedor1   Ventas
     almacen1    Almacén
     inactivo1   Ventas, pero desactivado: debe rechazarse con el error 50001

   Reservaciones de ejemplo: sus fechas se calculan desde el día en que
   se ejecuta el script, para que Inicio siempre tenga eventos próximos.
   También: categorías, artículos, un paquete, proveedores y servicios.
   ===================================================================== */
USE Eventia;
GO

SET NOCOUNT ON;

/* ---------------------------------------------------------------------
   Puestos del personal
   --------------------------------------------------------------------- */
INSERT INTO Puesto (nombre)
SELECT p.nombre
FROM (VALUES (N'Administrador'), (N'Gerente'), (N'Vendedor'), (N'Almacenista'),
             (N'Chofer'), (N'Montador'), (N'DJ'), (N'Mesero')) AS p(nombre)
WHERE NOT EXISTS (SELECT 1 FROM Puesto WHERE nombre = p.nombre);
GO

/* ---------------------------------------------------------------------
   Empleados, usuarios y roles de prueba.
   El hash se calcula sobre NVARCHAR (N'...'), igual que en usp_IniciarSesion.
   --------------------------------------------------------------------- */
DECLARE @demo TABLE (
    nombre_usuario VARCHAR(30),
    nombre         NVARCHAR(60),
    apellidos      NVARCHAR(80),
    telefono       VARCHAR(10),
    puesto         NVARCHAR(40),
    rol            NVARCHAR(30),
    activo         BIT
);

INSERT INTO @demo VALUES
    ('admin1',    N'Ana',    N'Torres Ruiz',     '5512345601', N'Administrador', N'Administrador', 1),
    ('gerente1',  N'Luis',   N'Mendoza Vega',    '5512345602', N'Gerente',       N'Gerente',       1),
    ('vendedor1', N'Sofía',  N'Ramírez Cruz',    '5512345603', N'Vendedor',      N'Ventas',        1),
    ('almacen1',  N'Carlos', N'Hernández Soto',  '5512345604', N'Almacenista',   N'Almacén',       1),
    ('inactivo1', N'Pedro',  N'Gómez Lara',      '5512345605', N'Vendedor',      N'Ventas',        0);

DECLARE @contrasena NVARCHAR(128) = N'Eventia2026';

BEGIN TRY
    BEGIN TRAN;

    -- Empleado: se identifica por teléfono porque no tiene otra llave natural.
    INSERT INTO Empleado (id_puesto, nombre, apellidos, telefono)
    SELECT pu.id_puesto, d.nombre, d.apellidos, d.telefono
    FROM @demo AS d
    JOIN Puesto AS pu ON pu.nombre = d.puesto
    WHERE NOT EXISTS (SELECT 1 FROM Empleado WHERE telefono = d.telefono);

    INSERT INTO Usuario (id_empleado, nombre_usuario, contrasena_hash, activo)
    SELECT e.id_empleado, d.nombre_usuario, HASHBYTES('SHA2_256', @contrasena), d.activo
    FROM @demo AS d
    JOIN Empleado AS e ON e.telefono = d.telefono
    WHERE NOT EXISTS (SELECT 1 FROM Usuario WHERE nombre_usuario = d.nombre_usuario);

    INSERT INTO UsuarioRol (id_usuario, id_rol)
    SELECT u.id_usuario, r.id_rol
    FROM @demo AS d
    JOIN Usuario AS u ON u.nombre_usuario = d.nombre_usuario
    JOIN Rol     AS r ON r.nombre = d.rol
    WHERE NOT EXISTS (SELECT 1 FROM UsuarioRol WHERE id_usuario = u.id_usuario AND id_rol = r.id_rol);

    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

/* ---------------------------------------------------------------------
   Catálogos para reservaciones
   --------------------------------------------------------------------- */
INSERT INTO TipoEvento (nombre)
SELECT v.nombre FROM (VALUES (N'Boda'), (N'XV años'), (N'Cumpleaños'), (N'Empresarial'), (N'Bautizo')) AS v(nombre)
WHERE NOT EXISTS (SELECT 1 FROM TipoEvento WHERE nombre = v.nombre);

INSERT INTO MetodoPago (nombre)
SELECT v.nombre FROM (VALUES (N'Efectivo'), (N'Transferencia'), (N'Tarjeta')) AS v(nombre)
WHERE NOT EXISTS (SELECT 1 FROM MetodoPago WHERE nombre = v.nombre);

INSERT INTO ZonaEntrega (nombre, costo_flete)
SELECT v.nombre, v.costo FROM (VALUES (N'Centro', 350.00), (N'Zona norte', 550.00), (N'Foránea', 900.00)) AS v(nombre, costo)
WHERE NOT EXISTS (SELECT 1 FROM ZonaEntrega WHERE nombre = v.nombre);

INSERT INTO Cliente (nombre, apellidos, telefono, correo)
SELECT v.nombre, v.apellidos, v.telefono, v.correo
FROM (VALUES
    (N'María',  N'López García',   '5587654301', N'maria.lopez@correo.com'),
    (N'Jorge',  N'Ramírez Díaz',   '5587654302', NULL),
    (N'Lucía',  N'Fernández Mora', '5587654303', N'lucia.fm@correo.com'),
    (N'Grupo',  N'Arce S.A.',      '5587654304', N'eventos@arce.com'),
    (N'Daniel', N'Castro Ríos',    '5587654305', NULL)
) AS v(nombre, apellidos, telefono, correo)
WHERE NOT EXISTS (SELECT 1 FROM Cliente WHERE telefono = v.telefono);
GO

/* ---------------------------------------------------------------------
   Reservaciones de ejemplo (folio EV-DEMO-NNNN), relativas a hoy:
     0001 María López · XV años     evento +4  Confirmada, con saldo      → chip "Confirmada"
     0002 Jorge Ramírez · Boda      evento +2  Confirmada, entrega en 2 d → chip "Saldo pendiente"
     0003 Lucía Fernández · Cumple  evento +6  Liquidada, pagada
     0004 Grupo Arce · Empresarial  evento +10 Pendiente, sin anticipo
     0005 Daniel Castro · Bautizo   evento +8  Cancelada (no aparece en Inicio)
   El subtotal se escribe directo porque aún no hay detalle de artículos.
   --------------------------------------------------------------------- */
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @vendedor INT = (SELECT id_usuario FROM Usuario WHERE nombre_usuario = 'vendedor1');

DECLARE @r TABLE (folio VARCHAR(12), telefono VARCHAR(10), tipo NVARCHAR(60), zona NVARCHAR(60),
                  estado INT, dias_evento INT, subtotal DECIMAL(12,2), invitados INT);
INSERT INTO @r VALUES
    ('EV-DEMO-0001', '5587654301', N'XV años',     N'Centro',     2,  4, 18500.00, 150),
    ('EV-DEMO-0002', '5587654302', N'Boda',        N'Zona norte', 2,  2, 32000.00, 220),
    ('EV-DEMO-0003', '5587654303', N'Cumpleaños',  N'Centro',     3,  6,  6200.00,  60),
    ('EV-DEMO-0004', '5587654304', N'Empresarial', N'Foránea',    1, 10, 24800.00, 120),
    ('EV-DEMO-0005', '5587654305', N'Bautizo',     N'Centro',     7,  8,  5400.00,  50);

BEGIN TRY
    BEGIN TRAN;

    -- Entrega el día del evento a las 9:00 y recolección al día siguiente a las 12:00.
    INSERT INTO Reservacion (folio, id_cliente, id_tipo_evento, id_zona_entrega, id_estado_reservacion,
                             id_usuario_registra, fecha_registro, fecha_evento, fecha_entrega, fecha_recoleccion,
                             direccion_evento, num_invitados, subtotal, costo_flete, deposito_garantia)
    SELECT d.folio, c.id_cliente, t.id_tipo_evento, z.id_zona_entrega, d.estado,
           @vendedor, DATEADD(DAY, -10, SYSDATETIME()),
           DATEADD(DAY, d.dias_evento, @hoy),
           DATEADD(HOUR, 9,  CAST(DATEADD(DAY, d.dias_evento, @hoy) AS DATETIME2(0))),
           DATEADD(HOUR, 36, CAST(DATEADD(DAY, d.dias_evento, @hoy) AS DATETIME2(0))),
           N'Salón de eventos, Calle Ejemplo 123', d.invitados, d.subtotal, z.costo_flete, ROUND(d.subtotal * 0.20, 2)
    FROM @r AS d
    JOIN Cliente     AS c ON c.telefono = d.telefono
    JOIN TipoEvento  AS t ON t.nombre   = d.tipo
    JOIN ZonaEntrega AS z ON z.nombre   = d.zona
    WHERE NOT EXISTS (SELECT 1 FROM Reservacion WHERE folio = d.folio);

    -- Anticipo del 30 % a las Confirmadas, Liquidada y Cancelada; la Liquidada además paga el resto y el depósito.
    INSERT INTO Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto)
    SELECT r.id_reservacion, (SELECT id_metodo_pago FROM MetodoPago WHERE nombre = N'Transferencia'), @vendedor, p.tipo, p.monto
    FROM Reservacion AS r
    CROSS APPLY (VALUES
        ('Anticipo',    ROUND(r.total * 0.30, 2), CASE WHEN r.id_estado_reservacion IN (2, 3, 7) THEN 1 ELSE 0 END),
        ('Liquidacion', r.total - ROUND(r.total * 0.30, 2), CASE WHEN r.id_estado_reservacion = 3 THEN 1 ELSE 0 END),
        ('Deposito',    r.deposito_garantia, CASE WHEN r.id_estado_reservacion = 3 THEN 1 ELSE 0 END)
    ) AS p(tipo, monto, aplica)
    WHERE r.folio LIKE 'EV-DEMO-%'
      AND p.aplica = 1
      AND p.monto > 0
      AND NOT EXISTS (SELECT 1 FROM Pago WHERE id_reservacion = r.id_reservacion AND tipo_pago = p.tipo);

    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

/* ---------------------------------------------------------------------
   Inventario de ejemplo: categorías, artículos, un paquete, proveedores
   y servicios. Las reservaciones demo apartan piezas para que la columna
   "Disponibles" de Inventario muestre algo:
     - Silla Tiffany: 120 piezas, 5 en mantenimiento. María (+4) aparta 100
       sueltas y Jorge (+2) 40 dentro de su paquete; no coinciden, así que
       entre +2 y +6 quedan 115 - 100 = 15.
     - Mantel redondo: Jorge aparta 4 dentro del paquete.
   --------------------------------------------------------------------- */
INSERT INTO Categoria (nombre, descripcion)
SELECT v.nombre, v.descripcion
FROM (VALUES (N'Mobiliario', N'Mesas, sillas y salas lounge'),
             (N'Mantelería', N'Manteles, caminos y cubremanteles'),
             (N'Audiovisual', N'Bocinas, micrófonos y pantallas'),
             (N'Iluminación', N'Luces, guirnaldas y reflectores')) AS v(nombre, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM Categoria WHERE nombre = v.nombre);

INSERT INTO Articulo (id_categoria, sku, nombre, precio_renta, costo_reposicion, existencia_total, existencia_mantenimiento)
SELECT c.id_categoria, v.sku, v.nombre, v.precio, v.costo, v.total, v.mant
FROM (VALUES
    ('MOB-SIL-TIF', N'Silla Tiffany blanca',      N'Mobiliario',  35.00,   650.00, 120, 5),
    ('MOB-MES-RED', N'Mesa redonda 10 personas',  N'Mobiliario', 120.00,  2400.00,  20, 0),
    ('MAN-RED-BLA', N'Mantel redondo blanco',     N'Mantelería',  45.00,   380.00,  30, 2),
    ('AUD-BOC-15',  N'Bocina activa 15"',         N'Audiovisual', 450.00, 7800.00,   6, 1),
    ('AUD-MIC-INA', N'Micrófono inalámbrico',     N'Audiovisual', 180.00, 2100.00,   8, 0),
    ('ILU-GUI-10',  N'Guirnalda de focos 10 m',   N'Iluminación', 150.00,  900.00,  15, 0)
) AS v(sku, nombre, categoria, precio, costo, total, mant)
JOIN Categoria AS c ON c.nombre = v.categoria
WHERE NOT EXISTS (SELECT 1 FROM Articulo WHERE sku = v.sku);

-- Paquete: 4 mesas + 40 sillas + 4 manteles. Sueltos = 4·120 + 40·35 + 4·45 = 2,060 → precio 1,850.
INSERT INTO Paquete (id_tipo_evento, nombre, descripcion, precio)
SELECT t.id_tipo_evento, N'Paquete 40 personas', N'Mesas, sillas y manteles para 40 invitados', 1850.00
FROM TipoEvento AS t
WHERE t.nombre = N'Boda' AND NOT EXISTS (SELECT 1 FROM Paquete WHERE nombre = N'Paquete 40 personas');

INSERT INTO PaqueteArticulo (id_paquete, id_articulo, cantidad)
SELECT p.id_paquete, a.id_articulo, v.cantidad
FROM (VALUES ('MOB-MES-RED', 4), ('MOB-SIL-TIF', 40), ('MAN-RED-BLA', 4)) AS v(sku, cantidad)
JOIN Articulo AS a ON a.sku = v.sku
JOIN Paquete  AS p ON p.nombre = N'Paquete 40 personas'
WHERE NOT EXISTS (SELECT 1 FROM PaqueteArticulo WHERE id_paquete = p.id_paquete AND id_articulo = a.id_articulo);

INSERT INTO Proveedor (razon_social, rfc, contacto, telefono, correo)
SELECT v.razon, v.rfc, v.contacto, v.tel, v.correo
FROM (VALUES (N'Muebles para Eventos del Centro', 'MEC100101AB1', N'Laura Vázquez', '5544332211', N'ventas@mueblescentro.mx'),
             (N'Audio Profesional MX',            'APM150505CD2', N'Raúl Ortega',   '5544332212', NULL)) AS v(razon, rfc, contacto, tel, correo)
WHERE NOT EXISTS (SELECT 1 FROM Proveedor WHERE rfc = v.rfc);

INSERT INTO ProveedorArticulo (id_proveedor, id_articulo, costo_unitario, dias_entrega)
SELECT p.id_proveedor, a.id_articulo, v.costo, v.dias
FROM (VALUES ('MEC100101AB1', 'MOB-SIL-TIF', 590.00, 7), ('MEC100101AB1', 'MOB-MES-RED', 2200.00, 10),
             ('APM150505CD2', 'AUD-BOC-15', 7300.00, 5)) AS v(rfc, sku, costo, dias)
JOIN Proveedor AS p ON p.rfc = v.rfc
JOIN Articulo  AS a ON a.sku = v.sku
WHERE NOT EXISTS (SELECT 1 FROM ProveedorArticulo WHERE id_proveedor = p.id_proveedor AND id_articulo = a.id_articulo);

INSERT INTO Servicio (id_puesto, nombre, unidad, precio)
SELECT pu.id_puesto, v.nombre, v.unidad, v.precio
FROM (VALUES (N'DJ con equipo', N'DJ', N'hora', 900.00),
             (N'Mesero', N'Mesero', N'persona', 650.00),
             (N'Montaje y desmontaje', N'Montador', N'evento', 1200.00)) AS v(nombre, puesto, unidad, precio)
LEFT JOIN Puesto AS pu ON pu.nombre = v.puesto
WHERE NOT EXISTS (SELECT 1 FROM Servicio WHERE nombre = v.nombre);

-- Lo que apartan las reservaciones demo.
INSERT INTO DetalleReservacion (id_reservacion, id_articulo, cantidad, precio_unitario)
SELECT r.id_reservacion, a.id_articulo, v.cantidad, a.precio_renta
FROM (VALUES ('EV-DEMO-0001', 'MOB-SIL-TIF', 100), ('EV-DEMO-0001', 'MOB-MES-RED', 10),
             ('EV-DEMO-0003', 'AUD-BOC-15', 2)) AS v(folio, sku, cantidad)
JOIN Reservacion AS r ON r.folio = v.folio
JOIN Articulo    AS a ON a.sku = v.sku
WHERE NOT EXISTS (SELECT 1 FROM DetalleReservacion WHERE id_reservacion = r.id_reservacion AND id_articulo = a.id_articulo);

INSERT INTO ReservacionPaquete (id_reservacion, id_paquete, cantidad, precio_unitario)
SELECT r.id_reservacion, p.id_paquete, 1, p.precio
FROM Reservacion AS r
JOIN Paquete     AS p ON p.nombre = N'Paquete 40 personas'
WHERE r.folio = 'EV-DEMO-0002'
  AND NOT EXISTS (SELECT 1 FROM ReservacionPaquete WHERE id_reservacion = r.id_reservacion AND id_paquete = p.id_paquete);
GO

/* ---------------------------------------------------------------------
   Entregas de ejemplo: camionetas, personal de campo y una reservación
   ya Entregada (EV-DEMO-0006: evento ayer, recolección hoy a las 12:00)
   para que la pestaña "Por recolectar" tenga algo. EV-DEMO-0003 (Liquidada)
   aparece en "Por entregar".
   --------------------------------------------------------------------- */
INSERT INTO Vehiculo (placas, descripcion, capacidad_kg)
SELECT v.placas, v.descripcion, v.capacidad
FROM (VALUES ('NLE-4521', N'Camioneta 3.5 t blanca', 3500), ('NLE-7788', N'Camioneta 1.5 t gris', 1500)) AS v(placas, descripcion, capacidad)
WHERE NOT EXISTS (SELECT 1 FROM Vehiculo WHERE placas = v.placas);

INSERT INTO Empleado (id_puesto, nombre, apellidos, telefono)
SELECT pu.id_puesto, v.nombre, v.apellidos, v.telefono
FROM (VALUES (N'Chofer', N'Raúl', N'Pérez Luna', '5512345611'),
             (N'Montador', N'Iván', N'Soto Ríos', '5512345612'),
             (N'Montador', N'Diego', N'Mora Paz', '5512345613')) AS v(puesto, nombre, apellidos, telefono)
JOIN Puesto AS pu ON pu.nombre = v.puesto
WHERE NOT EXISTS (SELECT 1 FROM Empleado WHERE telefono = v.telefono);
GO

DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @ayer DATE = DATEADD(DAY, -1, @hoy);
DECLARE @vendedor INT = (SELECT id_usuario FROM Usuario WHERE nombre_usuario = 'vendedor1');

IF NOT EXISTS (SELECT 1 FROM Reservacion WHERE folio = 'EV-DEMO-0006')
BEGIN
    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO Reservacion (folio, id_cliente, id_tipo_evento, id_zona_entrega, id_estado_reservacion,
                                 id_usuario_registra, id_vehiculo, fecha_registro, fecha_evento, fecha_entrega, fecha_recoleccion,
                                 direccion_evento, num_invitados, subtotal, costo_flete, deposito_garantia)
        SELECT 'EV-DEMO-0006', c.id_cliente, t.id_tipo_evento, z.id_zona_entrega, 4,
               @vendedor, (SELECT id_vehiculo FROM Vehiculo WHERE placas = 'NLE-4521'),
               DATEADD(DAY, -10, SYSDATETIME()), @ayer,
               DATEADD(HOUR, 9, CAST(@ayer AS DATETIME2(0))), DATEADD(HOUR, 12, CAST(@hoy AS DATETIME2(0))),
               N'Terraza Las Lomas, Calle Ejemplo 45', 40, 940.00, z.costo_flete, 188.00
        FROM Cliente AS c, TipoEvento AS t, ZonaEntrega AS z
        WHERE c.telefono = '5587654301' AND t.nombre = N'Cumpleaños' AND z.nombre = N'Centro';

        DECLARE @id INT = SCOPE_IDENTITY();

        INSERT INTO DetalleReservacion (id_reservacion, id_articulo, cantidad, precio_unitario)
        SELECT @id, a.id_articulo, v.cantidad, a.precio_renta
        FROM (VALUES ('MOB-SIL-TIF', 20), ('MOB-MES-RED', 2)) AS v(sku, cantidad)
        JOIN Articulo AS a ON a.sku = v.sku;

        DECLARE @total DECIMAL(12,2) = (SELECT total FROM Reservacion WHERE id_reservacion = @id);
        DECLARE @mp INT = (SELECT id_metodo_pago FROM MetodoPago WHERE nombre = N'Efectivo');
        INSERT INTO Pago (id_reservacion, id_metodo_pago, id_usuario, tipo_pago, monto)
        VALUES (@id, @mp, @vendedor, 'Anticipo', ROUND(@total * 0.30, 2)),
               (@id, @mp, @vendedor, 'Liquidacion', @total - ROUND(@total * 0.30, 2)),
               (@id, @mp, @vendedor, 'Deposito', 188.00);

        INSERT INTO AsignacionPersonal (id_reservacion, id_empleado, tarea)
        SELECT @id, id_empleado, N'Chofer' FROM Empleado WHERE telefono = '5512345611';

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* Comprobación rápida: debe devolver 5 filas con su rol. */
SELECT u.nombre_usuario, e.nombre + N' ' + e.apellidos AS empleado, r.nombre AS rol, u.activo
FROM Usuario u
JOIN Empleado e    ON e.id_empleado = u.id_empleado
JOIN UsuarioRol ur ON ur.id_usuario = u.id_usuario
JOIN Rol r         ON r.id_rol = ur.id_rol
ORDER BY u.id_usuario;
GO
