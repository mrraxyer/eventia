-- Opciones con las que SQL Server guarda cada objeto; sin QUOTED_IDENTIFIER ON un SP falla
-- al escribir en tablas con índice filtrado (Cliente).
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE master;
GO

IF DB_ID(N'Eventia') IS NOT NULL
BEGIN
    ALTER DATABASE Eventia SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Eventia;
END
GO

-- Intercalación
CREATE DATABASE Eventia COLLATE Modern_Spanish_CI_AS;
GO

USE Eventia;
GO
