SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE Eventia;
GO
-- 1. Agregar columna
ALTER TABLE dbo.Empleado ADD fecha_baja DATE NULL;
GO
-- 2. Agregar CHECK (va en otro lote porque usa la columna recién creada)
ALTER TABLE dbo.Empleado
    ADD CONSTRAINT CK_Empleado_fecha_baja CHECK (fecha_baja IS NULL OR fecha_baja >= fecha_ingreso);
GO
-- 3. Agregar columna NOT NULL con DEFAULT (las filas existentes quedan en 0)
ALTER TABLE dbo.Vehiculo
    ADD kilometraje INT NOT NULL CONSTRAINT DF_Vehiculo_kilometraje DEFAULT (0);
GO

-- 4. Agregar relación nueva (autorrelación Empleado -> Empleado)
ALTER TABLE dbo.Empleado
    ADD id_supervisor INT NULL
        CONSTRAINT FK_Empleado_Supervisor FOREIGN KEY REFERENCES dbo.Empleado (id_empleado);
GO
-- 5. Modificar longitud
ALTER TABLE dbo.Servicio ALTER COLUMN descripcion NVARCHAR(400) NULL;
GO
-- 6. Modificar tipo de dato
ALTER TABLE dbo.Usuario ALTER COLUMN ultimo_acceso DATETIME2(3) NULL;
GO
-- 7. Retirar un constraint por nombre
ALTER TABLE dbo.Servicio DROP CONSTRAINT CK_Servicio_unidad;
GO
-- 8. Crear de nuevo el constraint con la regla ampliada
ALTER TABLE dbo.Servicio
    ADD CONSTRAINT CK_Servicio_unidad CHECK (unidad IN (N'evento', N'hora', N'persona', N'dia'));
GO

-- Comprobación
SELECT name AS constraint_creado FROM sys.objects
WHERE name IN ('CK_Empleado_fecha_baja', 'DF_Vehiculo_kilometraje', 'FK_Empleado_Supervisor', 'CK_Servicio_unidad');
SELECT COL_LENGTH('dbo.Servicio', 'descripcion') / 2 AS longitud_descripcion;  -- 400
