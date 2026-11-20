namespace Eventia.Models
{
    /// <summary>Tabla Cliente.</summary>
    public class Cliente
    {
        public int IdCliente { get; set; }
        public string Nombre { get; set; } = "";
        public string Apellidos { get; set; } = "";
        public string Telefono { get; set; } = "";
        public string? Correo { get; set; }
        public string? Rfc { get; set; }
        public string? Direccion { get; set; }
        public bool Activo { get; set; } = true;

        /// <summary>Solo lectura: lo calcula fn_TotalGastadoCliente al obtener el cliente.</summary>
        public decimal TotalGastado { get; set; }
    }
}
