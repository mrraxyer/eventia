using System;
using System.Collections.Generic;
using System.Linq;

namespace Eventia.Utils
{
    /// <summary>Usuario que inició sesión. Db la consulta para elegir la cadena de conexión.</summary>
    public static class Sesion
    {
        public static int IdUsuario { get; private set; }
        public static string NombreUsuario { get; private set; } = "";
        public static string NombreEmpleado { get; private set; } = "";
        public static IReadOnlyList<string> Roles { get; private set; } = [];

        public static bool Activa => IdUsuario > 0;

        public static void Iniciar(int idUsuario, string nombreUsuario, string nombreEmpleado, IEnumerable<string> roles)
        {
            IdUsuario = idUsuario;
            NombreUsuario = nombreUsuario;
            NombreEmpleado = nombreEmpleado;
            Roles = roles.ToList();
        }

        public static void Cerrar()
        {
            IdUsuario = 0;
            NombreUsuario = NombreEmpleado = "";
            Roles = [];
        }

        // Del rol con más permisos al de menos; cada uno con la clave de su cadena en appsettings.json.
        private static readonly (string rol, string perfil)[] Prioridad =
            { ("Administrador", "admin"), ("Gerente", "gerente"), ("Ventas", "ventas"), ("Almacén", "almacen") };

        /// <summary>
        /// El rol con el que trabaja la sesión: el de más permisos que tenga el usuario. La conexión a SQL Server es
        /// una sola (un login por perfil), así que menú y permisos se calculan solo con este rol; si no, un usuario
        /// Ventas + Almacén vería botones de Almacén que su login (eventia_ventas) no puede ejecutar.
        /// </summary>
        public static string? RolEfectivo =>
            Prioridad.Select(p => p.rol).FirstOrDefault(r => Roles.Contains(r, StringComparer.OrdinalIgnoreCase));

        public static bool TieneRol(string rol) => string.Equals(RolEfectivo, rol, StringComparison.OrdinalIgnoreCase);

        /// <summary>Clave de la cadena en appsettings.json (la del rol efectivo).</summary>
        public static string Perfil =>
            !Activa ? "login"
            : Prioridad.FirstOrDefault(p => p.rol == RolEfectivo).perfil
              ?? throw new InvalidOperationException("El usuario no tiene un rol válido.");
    }
}
