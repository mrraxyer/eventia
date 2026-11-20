using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Threading.Tasks;
using Eventia.Models;
using Eventia.Utils;

namespace Eventia.Data
{
    /// <summary>
    /// Inicio de sesión y administración de usuarios (patrón de catálogo; solo Administrador).
    /// Las contraseñas solo se envían: ningún SP las devuelve, ni siquiera su hash.
    /// </summary>
    public static class UsuarioRepositorio
    {
        /// <summary>
        /// Valida credenciales con usp_IniciarSesion (perfil "login") y llena Sesion.
        /// Credenciales inválidas llegan como SqlException 50001.
        /// </summary>
        public static async Task IniciarSesionAsync(string nombreUsuario, string contrasena)
        {
            Sesion.Cerrar(); // sin sesión, Db usa la cadena de eventia_login
            var filas = await Db.ConsultarAsync("dbo.usp_IniciarSesion",
                Db.P("@nombre_usuario", SqlDbType.VarChar, nombreUsuario, 30),
                Db.P("@contrasena", SqlDbType.NVarChar, contrasena, 128));

            // El SP devuelve una fila por rol (y lanza 50001/50002 si no hay ninguna).
            var f = filas.Rows[0];
            Sesion.Iniciar(
                (int)f["id_usuario"],
                (string)f["nombre_usuario"],
                (string)f["nombre_empleado"],
                filas.Rows.Cast<DataRow>().Select(r => (string)r["rol"]));
        }

        public static Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync("dbo.usp_UsuarioListar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public static async Task<Usuario> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync("dbo.usp_UsuarioObtener", Db.P("@id_usuario", SqlDbType.Int, id))).Rows[0];
            return new Usuario
            {
                IdUsuario = (int)f["id_usuario"],
                IdEmpleado = (int)f["id_empleado"],
                NombreUsuario = (string)f["nombre_usuario"],
                Activo = (bool)f["activo"],
                Roles = (f["roles"] as string ?? "").Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries).Select(int.Parse).ToList(),
            };
        }

        /// <summary>id_rol, nombre, descripcion.</summary>
        public static Task<DataTable> RolesAsync() => Db.ConsultarAsync("dbo.usp_RolListar");

        /// <summary>Empleados activos sin usuario, más el del usuario que se edita.</summary>
        public static Task<DataTable> EmpleadosSinUsuarioAsync(int? idUsuario) =>
            Db.ConsultarAsync("dbo.usp_EmpleadoListarSinUsuario", Db.P("@id_usuario", SqlDbType.Int, idUsuario));

        /// <summary>Alta si IdUsuario es 0 (contrasena obligatoria); en edición contrasena se ignora.</summary>
        public static async Task<int> GuardarAsync(Usuario u, string? contrasena)
        {
            var roles = new DataTable();
            roles.Columns.Add("id", typeof(int));
            foreach (var r in u.Roles) roles.Rows.Add(r);
            return Convert.ToInt32(await Db.EscalarAsync("dbo.usp_UsuarioGuardar",
                Db.P("@id_usuario", SqlDbType.Int, u.IdUsuario == 0 ? (object?)null : u.IdUsuario),
                Db.P("@id_empleado", SqlDbType.Int, u.IdEmpleado),
                Db.P("@nombre_usuario", SqlDbType.VarChar, u.NombreUsuario, 50),
                Db.P("@contrasena", SqlDbType.NVarChar, contrasena, 128),
                Db.Tabla("@roles", "dbo.tt_Ids", roles)));
        }

        public static Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync("dbo.usp_UsuarioCambiarActivo",
                Db.P("@id_usuario", SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));

        public static Task RestablecerContrasenaAsync(int id, string contrasena) =>
            Db.EjecutarAsync("dbo.usp_UsuarioRestablecerContrasena",
                Db.P("@id_usuario", SqlDbType.Int, id),
                Db.P("@contrasena", SqlDbType.NVarChar, contrasena, 128));
    }

    /// <summary>Auditoría (solo lectura, solo Administrador).</summary>
    public static class AuditoriaRepositorio
    {
        /// <summary>Las 1,000 más recientes que cumplan los filtros (null = sin filtro).</summary>
        public static Task<DataTable> ListarAsync(string? tabla, string? operacion, int? idUsuario, DateTime? desde, DateTime? hasta) =>
            Db.ConsultarAsync("dbo.usp_AuditoriaListar",
                Db.P("@tabla", SqlDbType.NVarChar, tabla, 60),
                Db.P("@operacion", SqlDbType.VarChar, operacion, 6),
                Db.P("@id_usuario", SqlDbType.Int, idUsuario),
                Db.P("@desde", SqlDbType.Date, desde?.Date),
                Db.P("@hasta", SqlDbType.Date, hasta?.Date));

        public static Task<DataTable> TablasAsync() => Db.ConsultarAsync("dbo.usp_AuditoriaTablas");
    }
}
