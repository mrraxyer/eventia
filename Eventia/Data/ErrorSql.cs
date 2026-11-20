using System;
using Microsoft.Data.SqlClient;

namespace Eventia.Data
{
    /// <summary>Traduce excepciones a texto para el usuario (regla 6 de CLAUDE.md).</summary>
    public static class ErrorSql
    {
        public const string Generico = "No se pudo completar la operación. Intenta de nuevo o avisa al administrador.";

        public static string Mensaje(Exception ex)
        {
            // Errores de negocio lanzados con THROW 50001–50999 desde los SP.
            if (ex is SqlException sql && sql.Number is >= 50001 and <= 50999)
                return sql.Errors[0].Message;

            Registrar(ex);
            return Generico;
        }

        /// <summary>Archivo con el detalle técnico de los errores genéricos (una app de ventanas no tiene consola).</summary>
        public static readonly string RutaRegistro = System.IO.Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Eventia", "errores.log");

        private static void Registrar(Exception ex)
        {
            System.Diagnostics.Debug.WriteLine(ex); // ventana Salida de Visual Studio
            try
            {
                System.IO.Directory.CreateDirectory(System.IO.Path.GetDirectoryName(RutaRegistro)!);
                System.IO.File.AppendAllText(RutaRegistro, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {ex}{Environment.NewLine}{Environment.NewLine}");
            }
            catch (System.IO.IOException) { } // no poder escribir el registro no debe tapar el error original
            catch (UnauthorizedAccessException) { }
        }
    }
}
