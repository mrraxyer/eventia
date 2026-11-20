using System.Collections.Generic;

namespace Eventia.Models
{
    /// <summary>Tabla Usuario sin contraseña (nunca viaja de regreso) más sus roles (UsuarioRol).</summary>
    public class Usuario
    {
        public int IdUsuario { get; set; }
        public int IdEmpleado { get; set; }
        public string NombreUsuario { get; set; } = "";
        public bool Activo { get; set; } = true;
        public List<int> Roles { get; set; } = new List<int>();
    }
}
