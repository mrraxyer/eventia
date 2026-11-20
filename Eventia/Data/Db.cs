using System;
using System.Collections.Generic;
using System.Data;
using System.IO;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Eventia.Utils;
using Microsoft.Data.SqlClient;

namespace Eventia.Data
{
    /// <summary>Único punto que conoce las cadenas de conexión. Cada perfil de la app usa su propio login de SQL Server.</summary>
    public static class Db
    {
        private static readonly Dictionary<string, string> Cadenas = CargarCadenas();

        private static Dictionary<string, string> CargarCadenas()
        {
            var ruta = Path.Combine(AppContext.BaseDirectory, "appsettings.json");
            var json = new JavaScriptSerializer()
                .Deserialize<Dictionary<string, Dictionary<string, string>>>(File.ReadAllText(ruta));
            return new Dictionary<string, string>(json["ConnectionStrings"], StringComparer.OrdinalIgnoreCase);
        }

        private static string CadenaActual()
        {
            var perfil = Sesion.Perfil;
            return Cadenas.TryGetValue(perfil, out var cadena)
                ? cadena
                : throw new InvalidOperationException($"Falta la cadena de conexión '{perfil}' en appsettings.json.");
        }

        /// <summary>Abre una conexión con el perfil de la sesión y registra el id_usuario para los triggers de auditoría.</summary>
        public static SqlConnection AbrirConexion()
        {
            var cn = new SqlConnection(CadenaActual());
            try
            {
                cn.Open();
                using var cmd = ComandoContexto(cn);
                cmd?.ExecuteNonQuery();
                return cn;
            }
            catch
            {
                cn.Dispose();
                throw;
            }
        }

        public static async Task<SqlConnection> AbrirConexionAsync()
        {
            var cn = new SqlConnection(CadenaActual());
            try
            {
                await cn.OpenAsync();
                using var cmd = ComandoContexto(cn);
                if (cmd != null) await cmd.ExecuteNonQueryAsync();
                return cn;
            }
            catch
            {
                cn.Dispose();
                throw;
            }
        }

        // eventia_login solo puede ejecutar usp_IniciarSesion; sin sesión no hay contexto que poner.
        // El pool limpia el session context al reutilizar la conexión, por eso se pone en cada apertura.
        private static SqlCommand? ComandoContexto(SqlConnection cn)
        {
            if (!Sesion.Activa) return null;
            var cmd = new SqlCommand("sp_set_session_context", cn) { CommandType = CommandType.StoredProcedure };
            cmd.Parameters.Add("@key", SqlDbType.NVarChar, 128).Value = "id_usuario";
            cmd.Parameters.Add("@value", SqlDbType.Variant).Value = Sesion.IdUsuario;
            return cmd;
        }

        /// <summary>Crea un parámetro con tipo explícito. Null se envía como DBNull.</summary>
        public static SqlParameter P(string nombre, SqlDbType tipo, object? valor, int tamano = 0) =>
            new(nombre, tipo, tamano) { Value = valor ?? DBNull.Value };

        /// <summary>Importe DECIMAL(10,2) (precios, costos, flete).</summary>
        public static SqlParameter Dinero(string nombre, decimal valor) =>
            new SqlParameter(nombre, SqlDbType.Decimal) { Precision = 10, Scale = 2, Value = valor };

        /// <summary>Parámetro de tipo tabla (03_Tipos.sql). Las columnas de la tabla deben ir en el orden del tipo.</summary>
        public static SqlParameter Tabla(string nombre, string tipoSql, DataTable valor) =>
            new SqlParameter(nombre, SqlDbType.Structured) { TypeName = tipoSql, Value = valor };

        private static SqlCommand ComandoSp(SqlConnection cn, string sp, SqlParameter[] parametros) =>
            Comando(cn, sp, CommandType.StoredProcedure, parametros);

        private static SqlCommand Comando(SqlConnection cn, string texto, CommandType tipo, SqlParameter[] parametros)
        {
            var cmd = new SqlCommand(texto, cn) { CommandType = tipo };
            cmd.Parameters.AddRange(parametros);
            return cmd;
        }

        /// <summary>Ejecuta un SP y devuelve su primer conjunto de resultados.</summary>
        public static Task<DataTable> ConsultarAsync(string sp, params SqlParameter[] parametros) =>
            LlenarAsync(sp, CommandType.StoredProcedure, parametros);

        /// <summary>
        /// Lectura de vistas con SELECT fijo escrito en el repositorio. Todo valor del usuario va en parámetros;
        /// los procesos que modifican datos usan SP (ConsultarAsync / EjecutarAsync).
        /// </summary>
        public static Task<DataTable> ConsultarSqlAsync(string sql, params SqlParameter[] parametros) =>
            LlenarAsync(sql, CommandType.Text, parametros);

        private static async Task<DataTable> LlenarAsync(string texto, CommandType tipo, SqlParameter[] parametros)
        {
            using var cn = await AbrirConexionAsync();
            using var cmd = Comando(cn, texto, tipo, parametros);
            using var rd = await cmd.ExecuteReaderAsync();
            var tabla = new DataTable();
            tabla.Load(rd);
            return tabla;
        }

        /// <summary>Ejecuta un SP y devuelve la primera columna de la primera fila (null si no hay).</summary>
        public static async Task<object?> EscalarAsync(string sp, params SqlParameter[] parametros)
        {
            using var cn = await AbrirConexionAsync();
            using var cmd = ComandoSp(cn, sp, parametros);
            var valor = await cmd.ExecuteScalarAsync();
            return valor is DBNull ? null : valor;
        }

        /// <summary>Ejecuta un SP sin resultados. Devuelve las filas afectadas. Los parámetros OUTPUT quedan en sus objetos.</summary>
        public static async Task<int> EjecutarAsync(string sp, params SqlParameter[] parametros)
        {
            using var cn = await AbrirConexionAsync();
            using var cmd = ComandoSp(cn, sp, parametros);
            return await cmd.ExecuteNonQueryAsync();
        }
    }
}
