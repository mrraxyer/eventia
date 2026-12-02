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
   También: categorías, artículos, paquetes, proveedores, servicios y compras.
   La sección VOLUMEN DE PRUEBA completa los mínimos del §6 de la rúbrica.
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

/* =====================================================================
   VOLUMEN DE PRUEBA (§6 de la rúbrica)
   Mínimos: 10 por catálogo, 25 clientes, 30 artículos, 10 proveedores,
   10 empleados, 40 reservaciones y 100 detalles.
   Casos incluidos a propósito:
     - Clientes sin reservaciones y artículos que nunca se han rentado.
     - Registros inactivos: clientes, empleado, proveedor, servicio y artículos.
     - Valores límite: descuento de 10 % (máximo sin autorización) y de 30 %
       (máximo permitido), artículo con todas sus piezas en mantenimiento.
     - Eventos de -170 a +90 días; categorías con distinto número de artículos.
   EstadoReservacion (7) y Rol (4) no crecen: sus valores los fija el código.
   ===================================================================== */
INSERT INTO Puesto (nombre)
SELECT v.nombre FROM (VALUES (N'Decorador'), (N'Coordinador de eventos')) AS v(nombre)
WHERE NOT EXISTS (SELECT 1 FROM Puesto WHERE nombre = v.nombre);

INSERT INTO TipoEvento (nombre)
SELECT v.nombre FROM (VALUES (N'Graduación'), (N'Aniversario'), (N'Baby shower'), (N'Primera comunión'), (N'Posada')) AS v(nombre)
WHERE NOT EXISTS (SELECT 1 FROM TipoEvento WHERE nombre = v.nombre);

INSERT INTO MetodoPago (nombre)
SELECT v.nombre FROM (VALUES (N'Cheque'), (N'Depósito bancario'), (N'CoDi'), (N'Enlace de pago'),
                             (N'Mercado Pago'), (N'PayPal'), (N'Vale corporativo')) AS v(nombre)
WHERE NOT EXISTS (SELECT 1 FROM MetodoPago WHERE nombre = v.nombre);

INSERT INTO ZonaEntrega (nombre, costo_flete)
SELECT v.nombre, v.costo
FROM (VALUES (N'Recoge en bodega', 0.00), (N'Zona sur', 500.00), (N'Zona oriente', 480.00), (N'Zona poniente', 620.00),
             (N'Zona industrial', 450.00), (N'Campestre', 750.00), (N'Aeropuerto', 680.00)) AS v(nombre, costo)
WHERE NOT EXISTS (SELECT 1 FROM ZonaEntrega WHERE nombre = v.nombre);

INSERT INTO Categoria (nombre, descripcion)
SELECT v.nombre, v.descripcion
FROM (VALUES (N'Vajilla', N'Platos y cubiertos'), (N'Cristalería', N'Copas y vasos'), (N'Carpas', N'Toldos y carpas'),
             (N'Pistas y tarimas', N'Pistas de baile y escenarios'), (N'Decoración', N'Arcos, centros de mesa y letras'),
             (N'Climatización', N'Ventiladores y calefactores')) AS v(nombre, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM Categoria WHERE nombre = v.nombre);

INSERT INTO Servicio (id_puesto, nombre, unidad, precio, activo)
SELECT pu.id_puesto, v.nombre, v.unidad, v.precio, v.activo
FROM (VALUES (N'Decoración de salón',        N'Decorador',              N'evento',  2500.00, 1),
             (N'Coordinación de evento',     N'Coordinador de eventos', N'evento',  3500.00, 1),
             (N'Operador de iluminación',    N'Montador',               N'hora',     350.00, 1),
             (N'Karaoke con animador',       N'DJ',                     N'hora',     700.00, 1),
             (N'Capitán de meseros',         N'Mesero',                 N'persona',  900.00, 1),
             (N'Limpieza posterior',         NULL,                      N'evento',   800.00, 1),
             (N'Barra de bebidas',           N'Mesero',                 N'persona',   85.00, 1),
             (N'Proyección de diapositivas', NULL,                      N'evento',   600.00, 0)) AS v(nombre, puesto, unidad, precio, activo)
LEFT JOIN Puesto AS pu ON pu.nombre = v.puesto
WHERE NOT EXISTS (SELECT 1 FROM Servicio WHERE nombre = v.nombre);

INSERT INTO Vehiculo (placas, descripcion, capacidad_kg)
SELECT v.placas, v.descripcion, v.capacidad
FROM (VALUES ('NLE-1001', N'Camión 8 t con rampa', 8000), ('NLE-1002', N'Camión 5 t caja seca', 5000),
             ('NLE-1003', N'Camioneta 3.5 t azul', 3500), ('NLE-1004', N'Camioneta 3.5 t roja', 3500),
             ('NLE-1005', N'Camioneta 1 t blanca', 1000), ('NLE-1006', N'Panel 800 kg', 800),
             ('NLE-1007', N'Panel 700 kg', 700),          ('NLE-1008', N'Remolque 1.2 t', 1200)) AS v(placas, descripcion, capacidad)
WHERE NOT EXISTS (SELECT 1 FROM Vehiculo WHERE placas = v.placas);

INSERT INTO Empleado (id_puesto, nombre, apellidos, telefono, activo)
SELECT pu.id_puesto, v.nombre, v.apellidos, v.telefono, v.activo
FROM (VALUES (N'Chofer',    N'Óscar',  N'Salinas Garza', '5512345614', 1),
             (N'DJ',        N'Andrea', N'Nava Treviño',  '5512345615', 1),
             (N'Decorador', N'Paola',  N'Ibarra León',   '5512345616', 1),
             (N'Mesero',    N'Tomás',  N'Cantú Reyes',   '5512345617', 0)) AS v(puesto, nombre, apellidos, telefono, activo)
JOIN Puesto AS pu ON pu.nombre = v.puesto
WHERE NOT EXISTS (SELECT 1 FROM Empleado WHERE telefono = v.telefono);

-- 22 clientes más. Del 5587654320 en adelante no tienen reservaciones.
INSERT INTO Cliente (nombre, apellidos, telefono, correo, fecha_registro, activo)
SELECT v.nombre, v.apellidos, v.telefono, v.correo, DATEADD(DAY, -200, SYSDATETIME()), v.activo
FROM (VALUES
    (N'Valeria',  N'Guzmán Peña',       '5587654306', N'valeria.guzman@correo.com', 1),
    (N'Roberto',  N'Silva Cárdenas',    '5587654307', NULL,                         1),
    (N'Colegio',  N'Montes Altos A.C.', '5587654308', N'eventos@montesaltos.com',   1),
    (N'Fernanda', N'Ortiz Leal',        '5587654309', N'fer.ortiz@correo.com',      1),
    (N'Miguel',   N'Aguilar Rosas',     '5587654310', NULL,                         1),
    (N'Gabriela', N'Navarro Solís',     '5587654311', N'gaby.navarro@correo.com',   1),
    (N'Héctor',   N'Domínguez Paz',     '5587654312', NULL,                         1),
    (N'Patricia', N'Luna Robles',       '5587654313', N'paty.luna@correo.com',      1),
    (N'Emilio',   N'Vargas Téllez',     '5587654314', NULL,                         1),
    (N'Claudia',  N'Reyes Montoya',     '5587654315', N'claudia.reyes@correo.com',  1),
    (N'Andrés',   N'Cortés Villa',      '5587654316', NULL,                         1),
    (N'Mónica',   N'Salazar Prado',     '5587654317', N'monica.sp@correo.com',      1),
    (N'Ricardo',  N'Fuentes Lara',      '5587654318', NULL,                         1),
    (N'Beatriz',  N'Campos Niño',       '5587654319', N'betty.campos@correo.com',   0),
    (N'Sergio',   N'Medina Arias',      '5587654320', NULL,                         1),
    (N'Natalia',  N'Rojas Duarte',      '5587654321', N'natalia.rd@correo.com',     1),
    (N'Iker',     N'Bravo Santos',      '5587654322', NULL,                         1),
    (N'Adriana',  N'Pineda Cano',       '5587654323', N'adriana.pc@correo.com',     1),
    (N'Arturo',   N'Escobar Gil',       '5587654324', NULL,                         1),
    (N'Renata',   N'Maldonado Ruiz',    '5587654325', N'renata.mr@correo.com',      1),
    (N'Samuel',   N'Acosta Vera',       '5587654326', NULL,                         1),
    (N'Elena',    N'Quiroz Bernal',     '5587654327', NULL,                         0)
) AS v(nombre, apellidos, telefono, correo, activo)
WHERE NOT EXISTS (SELECT 1 FROM Cliente WHERE telefono = v.telefono);

INSERT INTO Articulo (id_categoria, sku, nombre, precio_renta, costo_reposicion, existencia_total, existencia_mantenimiento, activo)
SELECT c.id_categoria, v.sku, v.nombre, v.precio, v.costo, v.total, v.mant, v.activo
FROM (VALUES
    ('MOB-SIL-PLE', N'Silla plegable negra',       N'Mobiliario',         15.00,   250.00, 400, 10, 1),
    ('MOB-MES-REC', N'Mesa rectangular 2.4 m',     N'Mobiliario',         90.00,  1600.00,  40,  0, 1),
    ('MOB-PER-ALT', N'Periquera con 4 bancos',     N'Mobiliario',        220.00,  3800.00,  12,  1, 1),
    ('MOB-SAL-LOU', N'Sala lounge blanca',         N'Mobiliario',        950.00, 14500.00,   4,  0, 1),
    ('MOB-SIL-RAT', N'Silla de ratán',             N'Mobiliario',         28.00,   480.00,  30,  0, 0),
    ('MAN-REC-BLA', N'Mantel rectangular blanco',  N'Mantelería',         40.00,   350.00,  60,  3, 1),
    ('MAN-CAM-DOR', N'Camino de mesa dorado',      N'Mantelería',         20.00,   150.00,  60,  0, 1),
    ('AUD-PAN-65',  N'Pantalla 65"',               N'Audiovisual',       900.00, 15000.00,   3,  0, 1),
    ('AUD-PRO-HD',  N'Proyector HD',               N'Audiovisual',       650.00, 11000.00,   3,  0, 1),
    ('AUD-DVD-001', N'Reproductor de DVD',         N'Audiovisual',        60.00,   900.00,   2,  0, 0),
    ('ILU-REF-LED', N'Reflector LED',              N'Iluminación',       120.00,  1400.00,  20,  2, 1),
    ('ILU-CAB-MOV', N'Cabeza móvil',               N'Iluminación',       380.00,  6500.00,   6,  0, 1),
    ('VAJ-PLA-TRI', N'Plato trinche',              N'Vajilla',             8.00,    70.00, 400, 12, 1),
    ('VAJ-PLA-POS', N'Plato para postre',          N'Vajilla',             6.00,    50.00, 400,  0, 1),
    ('VAJ-CUB-JGO', N'Juego de cubiertos',         N'Vajilla',            10.00,    90.00, 400,  0, 1),
    ('CRI-COP-AGU', N'Copa para agua',             N'Cristalería',         7.00,    60.00, 400, 15, 1),
    ('CRI-VAS-HIG', N'Vaso highball',              N'Cristalería',         5.00,    40.00, 400,  0, 1),
    ('CAR-TOL-36',  N'Toldo 3 × 6 m',              N'Carpas',            750.00,  9500.00,   6,  0, 1),
    ('CAR-CAR-10',  N'Carpa 10 × 10 m',            N'Carpas',           3800.00, 62000.00,   2,  0, 1),
    ('PIS-ILU-66',  N'Pista iluminada 6 × 6 m',    N'Pistas y tarimas', 4500.00, 85000.00,   1,  0, 1),
    ('PIS-TAR-21',  N'Tarima modular 2 × 1 m',     N'Pistas y tarimas',  260.00,  4200.00,  12,  0, 1),
    ('DEC-ARC-GLO', N'Arco para globos',           N'Decoración',        300.00,  1800.00,   5,  0, 1),
    ('DEC-CEN-FLO', N'Centro de mesa floral',      N'Decoración',        110.00,   450.00,  40,  0, 1),
    ('DEC-LET-XV',  N'Letras gigantes XV',         N'Decoración',        600.00,  5200.00,   2,  0, 1),
    ('CLI-VEN-IND', N'Ventilador industrial',      N'Climatización',     250.00,  3200.00,   8,  0, 1),
    ('CLI-CAL-PAT', N'Calefactor de patio',        N'Climatización',     350.00,  4800.00,   2,  2, 1)
) AS v(sku, nombre, categoria, precio, costo, total, mant, activo)
JOIN Categoria AS c ON c.nombre = v.categoria
WHERE NOT EXISTS (SELECT 1 FROM Articulo WHERE sku = v.sku);

-- 9 paquetes más; el precio es 10 % menor que la suma de sus artículos sueltos.
DECLARE @pq TABLE (paquete NVARCHAR(80), tipo NVARCHAR(60), sku VARCHAR(20), cantidad INT);
INSERT INTO @pq VALUES
    (N'Paquete 80 personas',      NULL,                'MOB-SIL-PLE', 80),
    (N'Paquete 80 personas',      NULL,                'MOB-MES-REC', 10),
    (N'Paquete 80 personas',      NULL,                'MAN-REC-BLA', 10),
    (N'Paquete 160 personas',     NULL,                'MOB-SIL-PLE', 160),
    (N'Paquete 160 personas',     NULL,                'MOB-MES-REC', 20),
    (N'Paquete 160 personas',     NULL,                'MAN-REC-BLA', 20),
    (N'Vajilla 100 personas',     NULL,                'VAJ-PLA-TRI', 100),
    (N'Vajilla 100 personas',     NULL,                'VAJ-CUB-JGO', 100),
    (N'Vajilla 100 personas',     NULL,                'CRI-COP-AGU', 100),
    (N'Lounge',                   N'Empresarial',      'MOB-SAL-LOU', 2),
    (N'Lounge',                   N'Empresarial',      'MOB-PER-ALT', 4),
    (N'Conferencia',              N'Empresarial',      'AUD-PRO-HD',  1),
    (N'Conferencia',              N'Empresarial',      'AUD-MIC-INA', 2),
    (N'Fiesta XV',                N'XV años',          'DEC-LET-XV',  1),
    (N'Fiesta XV',                N'XV años',          'ILU-CAB-MOV', 4),
    (N'Jardín con carpa',         N'Boda',             'CAR-CAR-10',  1),
    (N'Jardín con carpa',         N'Boda',             'ILU-GUI-10',  6),
    (N'Graduación con escenario', N'Graduación',       'PIS-TAR-21',  8),
    (N'Graduación con escenario', N'Graduación',       'AUD-BOC-15',  2),
    (N'Comunión básica',          N'Primera comunión', 'DEC-CEN-FLO', 5),
    (N'Comunión básica',          N'Primera comunión', 'CAR-TOL-36',  1);

INSERT INTO Paquete (id_tipo_evento, nombre, precio)
SELECT t.id_tipo_evento, q.paquete, SUM(q.cantidad * a.precio_renta) * 0.90
FROM @pq AS q
JOIN Articulo        AS a ON a.sku    = q.sku
LEFT JOIN TipoEvento AS t ON t.nombre = q.tipo
WHERE NOT EXISTS (SELECT 1 FROM Paquete WHERE nombre = q.paquete)
GROUP BY t.id_tipo_evento, q.paquete;

-- Solo a paquetes sin contenido: no revierte lo que se haya editado en la app.
INSERT INTO PaqueteArticulo (id_paquete, id_articulo, cantidad)
SELECT p.id_paquete, a.id_articulo, q.cantidad
FROM @pq AS q
JOIN Paquete  AS p ON p.nombre = q.paquete
JOIN Articulo AS a ON a.sku    = q.sku
WHERE NOT EXISTS (SELECT 1 FROM PaqueteArticulo WHERE id_paquete = p.id_paquete);

-- 8 proveedores más; cada uno surte los artículos de una categoría al 90 % del costo de reposición.
DECLARE @pv TABLE (rfc VARCHAR(13), razon NVARCHAR(120), contacto NVARCHAR(100), tel VARCHAR(10), categoria NVARCHAR(60), dias INT, activo BIT);
INSERT INTO @pv VALUES
    ('TMN120312EF3', N'Textiles y Manteles del Norte', N'Rosa Elizondo',  '5544332213', N'Mantelería',          6, 1),
    ('LEP140822GH4', N'Luz y Escena Profesional',      N'Hugo Barrera',   '5544332214', N'Iluminación',         8, 1),
    ('VHM110909IJ5', N'Vajillas Hoteleras de México',  N'Irma Tamez',     '5544332215', N'Vajilla',             5, 1),
    ('CFI160117KL6', N'Cristalería Fina Industrial',   NULL,              '5544332216', N'Cristalería',         5, 1),
    ('CTR130630MN7', N'Carpas y Toldos Regios',        N'Mario Villegas', '5544332217', N'Carpas',             20, 1),
    ('PTE171205OP8', N'Pistas y Tarimas Express',      N'Nora Galván',    '5544332218', N'Pistas y tarimas',   25, 1),
    ('DCE180214QR9', N'Decora Creativa Eventos',       N'Elsa Marín',     '5544332219', N'Decoración',       NULL, 1),
    ('CAE100428ST1', N'Clima y Aire para Eventos',     NULL,              '5544332220', N'Climatización',      12, 0);

INSERT INTO Proveedor (razon_social, rfc, contacto, telefono, activo)
SELECT v.razon, v.rfc, v.contacto, v.tel, v.activo
FROM @pv AS v
WHERE NOT EXISTS (SELECT 1 FROM Proveedor WHERE rfc = v.rfc);

INSERT INTO ProveedorArticulo (id_proveedor, id_articulo, costo_unitario, dias_entrega)
SELECT p.id_proveedor, a.id_articulo, a.costo_reposicion * 0.90, v.dias
FROM @pv AS v
JOIN Proveedor AS p ON p.rfc          = v.rfc
JOIN Categoria AS c ON c.nombre       = v.categoria
JOIN Articulo  AS a ON a.id_categoria = c.id_categoria
WHERE NOT EXISTS (SELECT 1 FROM ProveedorArticulo WHERE id_proveedor = p.id_proveedor);
GO

/* ---------------------------------------------------------------------
   Compras de ejemplo: 2 piezas de cada artículo que surte el proveedor.
   Las Recibidas ya están contadas en existencia_total.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM Compra WHERE folio = 'CO-DEMO-0001')
BEGIN
    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO Compra (folio, id_proveedor, id_usuario, fecha_compra, estado, total)
        SELECT v.folio, p.id_proveedor, u.id_usuario, DATEADD(DAY, v.dias, SYSDATETIME()), v.estado,
               (SELECT SUM(2 * costo_unitario) FROM ProveedorArticulo WHERE id_proveedor = p.id_proveedor)
        FROM (VALUES ('CO-DEMO-0001', 'MEC100101AB1', -185, 'Recibida'),
                     ('CO-DEMO-0002', 'APM150505CD2', -160, 'Recibida'),
                     ('CO-DEMO-0003', 'TMN120312EF3', -140, 'Recibida'),
                     ('CO-DEMO-0004', 'CAE100428ST1', -120, 'Cancelada'),
                     ('CO-DEMO-0005', 'LEP140822GH4',  -95, 'Recibida'),
                     ('CO-DEMO-0006', 'VHM110909IJ5',  -70, 'Recibida'),
                     ('CO-DEMO-0007', 'CFI160117KL6',  -50, 'Recibida'),
                     ('CO-DEMO-0008', 'CTR130630MN7',  -30, 'Recibida'),
                     ('CO-DEMO-0009', 'PTE171205OP8',  -12, 'Registrada'),
                     ('CO-DEMO-0010', 'DCE180214QR9',   -2, 'Registrada')) AS v(folio, rfc, dias, estado)
        JOIN Proveedor AS p ON p.rfc = v.rfc
        JOIN Usuario   AS u ON u.nombre_usuario = 'gerente1';

        INSERT INTO DetalleCompra (id_compra, id_articulo, cantidad, costo_unitario)
        SELECT c.id_compra, pa.id_articulo, 2, pa.costo_unitario
        FROM Compra            AS c
        JOIN ProveedorArticulo AS pa ON pa.id_proveedor = c.id_proveedor
        WHERE c.folio LIKE 'CO-DEMO-%';

        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        THROW;
    END CATCH;
END;
GO

/* ---------------------------------------------------------------------
   Reservaciones EV-DEMO-0007 a 0040 (34): con las 6 anteriores suman 40.
   - Cada una lleva sillas plegables (una por invitado), mesas y manteles
     rectangulares (uno por cada 8) y un artículo extra: 4 renglones.
   - Con 100 invitados o más se agrega el servicio de montaje.
   - Los eventos están separados al menos 3 días y los futuros empiezan en
     +12: no hay sobreventa ni cambian los ejemplos 0001–0006.
   - Cerradas y Recolectadas tienen conteo; "danadas" son sillas que
     volvieron dañadas y se cobran del depósito (ya cuentan en mantenimiento).
   - Las Canceladas lo fueron con menos de 7 días: no llevan reembolso.
   --------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM Reservacion WHERE folio = 'EV-DEMO-0007')
BEGIN
    DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @vendedor INT = (SELECT id_usuario FROM Usuario WHERE nombre_usuario = 'vendedor1');
    DECLARE @gerente  INT = (SELECT id_usuario FROM Usuario WHERE nombre_usuario = 'gerente1');
    DECLARE @almacen  INT = (SELECT id_usuario FROM Usuario WHERE nombre_usuario = 'almacen1');

    DECLARE @r TABLE (folio VARCHAR(12) PRIMARY KEY, telefono VARCHAR(10), tipo NVARCHAR(60), zona NVARCHAR(60), metodo NVARCHAR(40),
                      estado INT, dias INT, invitados INT, descuento DECIMAL(5,2), extra VARCHAR(20), cant_extra INT, danadas INT);
    INSERT INTO @r VALUES
        ('EV-DEMO-0007', '5587654306', N'Boda',             N'Centro',           N'Transferencia',     6, -170, 200,  0, 'CAR-CAR-10',    1, 0),
        ('EV-DEMO-0008', '5587654307', N'Cumpleaños',       N'Zona sur',         N'Efectivo',          6, -163,  40,  0, 'AUD-BOC-15',    1, 0),
        ('EV-DEMO-0009', '5587654308', N'Graduación',       N'Zona oriente',     N'Cheque',            6, -155, 180, 10, 'PIS-TAR-21',    8, 2),
        ('EV-DEMO-0010', '5587654309', N'Bautizo',          N'Centro',           N'Tarjeta',           6, -148,  60,  0, 'DEC-CEN-FLO',   8, 0),
        ('EV-DEMO-0011', '5587654310', N'Aniversario',      N'Campestre',        N'Transferencia',     7, -140,  80,  0, 'ILU-GUI-10',    4, 0),
        ('EV-DEMO-0012', '5587654306', N'Cumpleaños',       N'Centro',           N'Efectivo',          6, -131,  50,  0, 'AUD-MIC-INA',   1, 0),
        ('EV-DEMO-0013', '5587654311', N'XV años',          N'Zona norte',       N'Depósito bancario', 6, -124, 150,  0, 'DEC-LET-XV',    1, 1),
        ('EV-DEMO-0014', '5587654308', N'Empresarial',      N'Zona industrial',  N'Cheque',            6, -116, 120, 30, 'AUD-PRO-HD',    2, 0),
        ('EV-DEMO-0015', '5587654312', N'Baby shower',      N'Zona poniente',    N'CoDi',              6, -108,  30,  0, 'DEC-ARC-GLO',   1, 0),
        ('EV-DEMO-0016', '5587654313', N'Boda',             N'Foránea',          N'Transferencia',     6, -101, 220,  0, 'PIS-ILU-66',    1, 3),
        ('EV-DEMO-0017', '5587654306', N'Aniversario',      N'Centro',           N'Tarjeta',           6,  -93,  90,  0, 'MOB-SAL-LOU',   2, 0),
        ('EV-DEMO-0018', '5587654314', N'Primera comunión', N'Zona sur',         N'Efectivo',          6,  -86,  70,  0, 'CAR-TOL-36',    2, 0),
        ('EV-DEMO-0019', '5587654319', N'Cumpleaños',       N'Zona norte',       N'Mercado Pago',      7,  -78,  45,  0, 'AUD-BOC-15',    2, 0),
        ('EV-DEMO-0020', '5587654308', N'Empresarial',      N'Zona industrial',  N'Cheque',            6,  -71, 160, 10, 'AUD-PAN-65',    2, 0),
        ('EV-DEMO-0021', '5587654315', N'Boda',             N'Campestre',        N'Transferencia',     6,  -63, 250,  0, 'CAR-CAR-10',    2, 1),
        ('EV-DEMO-0022', '5587654306', N'Bautizo',          N'Centro',           N'Tarjeta',           6,  -56,  55,  0, 'DEC-CEN-FLO',   7, 0),
        ('EV-DEMO-0023', '5587654316', N'Cumpleaños',       N'Recoge en bodega', N'Efectivo',          6,  -48,   8,  0, 'CRI-VAS-HIG',   8, 0),
        ('EV-DEMO-0024', '5587654308', N'Graduación',       N'Zona oriente',     N'Cheque',            6,  -41, 300,  5, 'ILU-CAB-MOV',   4, 0),
        ('EV-DEMO-0025', '5587654317', N'XV años',          N'Zona poniente',    N'Enlace de pago',    6,  -33, 140,  0, 'ILU-REF-LED',  10, 0),
        ('EV-DEMO-0026', '5587654306', N'Empresarial',      N'Aeropuerto',       N'Transferencia',     7,  -26, 100,  0, 'MOB-PER-ALT',   6, 0),
        ('EV-DEMO-0027', '5587654309', N'Aniversario',      N'Centro',           N'PayPal',            6,  -19,  75,  0, 'MAN-CAM-DOR',  10, 0),
        ('EV-DEMO-0028', '5587654308', N'Empresarial',      N'Zona industrial',  N'Vale corporativo',  6,  -12, 110, 15, 'VAJ-PLA-TRI', 110, 0),
        ('EV-DEMO-0029', '5587654311', N'Cumpleaños',       N'Zona norte',       N'Efectivo',          5,   -7,  65,  0, 'CLI-VEN-IND',   3, 0),
        ('EV-DEMO-0030', '5587654318', N'Bautizo',          N'Zona sur',         N'Tarjeta',           5,   -4,  50,  0, 'DEC-CEN-FLO',   6, 1),
        ('EV-DEMO-0031', '5587654312', N'Posada',           N'Zona poniente',    N'Transferencia',     3,   12, 120,  0, 'AUD-BOC-15',    4, 0),
        ('EV-DEMO-0032', '5587654313', N'Aniversario',      N'Campestre',        N'Transferencia',     2,   16, 100,  0, 'ILU-GUI-10',   10, 0),
        ('EV-DEMO-0033', '5587654307', N'Cumpleaños',       N'Centro',           N'Efectivo',          1,   20,  40,  0, 'DEC-ARC-GLO',   1, 0),
        ('EV-DEMO-0034', '5587654314', N'Boda',             N'Foránea',          N'Tarjeta',           2,   27, 240,  0, 'PIS-ILU-66',    1, 0),
        ('EV-DEMO-0035', '5587654308', N'Empresarial',      N'Zona industrial',  N'Cheque',            3,   34, 150, 10, 'AUD-PAN-65',    3, 0),
        ('EV-DEMO-0036', '5587654315', N'Bautizo',          N'Zona sur',         N'Efectivo',          1,   41,  70,  0, 'CAR-TOL-36',    2, 0),
        ('EV-DEMO-0037', '5587654316', N'XV años',          N'Zona norte',       N'Transferencia',     2,   50, 180,  0, 'DEC-LET-XV',    1, 0),
        ('EV-DEMO-0038', '5587654317', N'Baby shower',      N'Centro',           N'Tarjeta',           1,   60,  35,  0, 'MOB-SAL-LOU',   1, 0),
        ('EV-DEMO-0039', '5587654318', N'Graduación',       N'Zona oriente',     N'Transferencia',     2,   75, 280,  0, 'PIS-TAR-21',   12, 0),
        ('EV-DEMO-0040', '5587654309', N'Boda',             N'Campestre',        N'Transferencia',     1,   90, 200,  0, 'CAR-CAR-10',    2, 0);

    DECLARE @d TABLE (folio VARCHAR(12), id_articulo INT, cantidad INT, precio DECIMAL(10,2));
    INSERT INTO @d
    SELECT r.folio, a.id_articulo, x.cantidad, a.precio_renta
    FROM @r AS r
    CROSS APPLY (VALUES ('MOB-SIL-PLE', r.invitados), ('MOB-MES-REC', (r.invitados + 7) / 8),
                        ('MAN-REC-BLA', (r.invitados + 7) / 8), (r.extra, r.cant_extra)) AS x(sku, cantidad)
    JOIN Articulo AS a ON a.sku = x.sku;

    DECLARE @id_montaje INT, @precio_montaje DECIMAL(10,2);
    SELECT @id_montaje = id_servicio, @precio_montaje = precio FROM Servicio WHERE nombre = N'Montaje y desmontaje';

    BEGIN TRY
        BEGIN TRAN;

        INSERT INTO Reservacion (folio, id_cliente, id_tipo_evento, id_zona_entrega, id_estado_reservacion,
                                 id_usuario_registra, id_usuario_autoriza, id_vehiculo, fecha_registro, fecha_evento, fecha_entrega,
                                 fecha_recoleccion, direccion_evento, num_invitados, subtotal, descuento_pct, costo_flete, deposito_garantia)
        SELECT r.folio, c.id_cliente, t.id_tipo_evento, z.id_zona_entrega, r.estado,
               @vendedor, IIF(r.descuento > 10, @gerente, NULL),
               IIF(r.estado IN (5, 6), (SELECT id_vehiculo FROM Vehiculo WHERE placas = 'NLE-1001'), NULL),
               DATEADD(DAY, IIF(r.dias > 0, -5, r.dias - 20), SYSDATETIME()), f.evento,
               DATEADD(HOUR, 9,  CAST(f.evento AS DATETIME2(0))),
               DATEADD(HOUR, 36, CAST(f.evento AS DATETIME2(0))),
               N'Salón de eventos, Calle Ejemplo ' + RIGHT(r.folio, 2), r.invitados, s.subtotal, r.descuento, z.costo_flete, ROUND(s.subtotal * 0.20, 2)
        FROM @r AS r
        JOIN Cliente     AS c ON c.telefono = r.telefono
        JOIN TipoEvento  AS t ON t.nombre   = r.tipo
        JOIN ZonaEntrega AS z ON z.nombre   = r.zona
        CROSS APPLY (SELECT DATEADD(DAY, r.dias, @hoy) AS evento) AS f
        CROSS APPLY (SELECT SUM(d.cantidad * d.precio) + IIF(r.invitados >= 100, @precio_montaje, 0) AS subtotal
                     FROM @d AS d WHERE d.folio = r.folio) AS s;

        INSERT INTO DetalleReservacion (id_reservacion, id_articulo, cantidad, precio_unitario)
        SELECT re.id_reservacion, d.id_articulo, d.cantidad, d.precio
        FROM @d AS d
        JOIN Reservacion AS re ON re.folio = d.folio;

        INSERT INTO ReservacionServicio (id_reservacion, id_servicio, cantidad, precio_unitario)
        SELECT re.id_reservacion, @id_montaje, 1, @precio_montaje
        FROM @r AS r
        JOIN Reservacion AS re ON re.folio = r.folio
        WHERE r.invitados >= 100;

        INSERT INTO AsignacionPersonal (id_reservacion, id_empleado, tarea)
        SELECT re.id_reservacion, e.id_empleado, v.tarea
        FROM @r AS r
        JOIN Reservacion AS re ON re.folio = r.folio
        CROSS JOIN (VALUES ('5512345614', N'Chofer'), ('5512345612', N'Montaje')) AS v(telefono, tarea)
        JOIN Empleado AS e ON e.telefono = v.telefono
        WHERE r.estado IN (5, 6);

        -- Conteo al recolectar: todo vuelve bien salvo las sillas dañadas.
        INSERT INTO Recoleccion (id_reservacion, id_usuario, fecha_recoleccion, total_cargos)
        SELECT re.id_reservacion, @almacen, re.fecha_recoleccion, r.danadas * a.costo_reposicion
        FROM @r AS r
        JOIN Reservacion AS re ON re.folio = r.folio
        JOIN Articulo    AS a  ON a.sku = 'MOB-SIL-PLE'
        WHERE r.estado IN (5, 6);

        INSERT INTO DetalleRecoleccion (id_recoleccion, id_articulo, cantidad_entregada, cantidad_buena, cantidad_danada, cargo)
        SELECT rc.id_recoleccion, dr.id_articulo, dr.cantidad, dr.cantidad - x.danadas, x.danadas, x.danadas * a.costo_reposicion
        FROM @r AS r
        JOIN Reservacion        AS re ON re.folio = r.folio
        JOIN Recoleccion        AS rc ON rc.id_reservacion = re.id_reservacion
        JOIN DetalleReservacion AS dr ON dr.id_reservacion = re.id_reservacion
        JOIN Articulo           AS a  ON a.id_articulo = dr.id_articulo
        CROSS APPLY (SELECT IIF(a.sku = 'MOB-SIL-PLE', r.danadas, 0) AS danadas) AS x;

        -- Anticipo al registrar, saldo y depósito al día siguiente; al cerrar, cargos y devolución del depósito.
        INSERT INTO Pago (id_reservacion, id_metodo_pago, id_usuario, fecha_pago, tipo_pago, monto)
        SELECT re.id_reservacion, m.id_metodo_pago, @vendedor, p.fecha, p.tipo, p.monto
        FROM @r AS r
        JOIN Reservacion      AS re ON re.folio = r.folio
        JOIN MetodoPago       AS m  ON m.nombre = r.metodo
        LEFT JOIN Recoleccion AS rc ON rc.id_reservacion = re.id_reservacion
        CROSS APPLY (VALUES
            ('Anticipo',           re.fecha_registro,                      ROUND(re.total * 0.30, 2),             IIF(r.estado <> 1, 1, 0)),
            ('Liquidacion',        DATEADD(DAY, 1, re.fecha_registro),     re.total - ROUND(re.total * 0.30, 2),  IIF(r.estado IN (3, 5, 6), 1, 0)),
            ('Deposito',           DATEADD(DAY, 1, re.fecha_registro),     re.deposito_garantia,                  IIF(r.estado IN (3, 5, 6), 1, 0)),
            ('Cargo',              DATEADD(HOUR, 2, re.fecha_recoleccion), rc.total_cargos,                       IIF(r.estado = 6, 1, 0)),
            ('DevolucionDeposito', DATEADD(HOUR, 2, re.fecha_recoleccion), re.deposito_garantia - rc.total_cargos, IIF(r.estado = 6, 1, 0))
        ) AS p(tipo, fecha, monto, aplica)
        WHERE p.aplica = 1 AND p.monto > 0;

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
