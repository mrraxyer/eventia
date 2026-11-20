namespace Eventia.Models
{
    /// <summary>Fila de Categoria, TipoEvento, MetodoPago o Puesto (Descripcion solo existe en Categoria).</summary>
    public class CatalogoSimple
    {
        public int Id { get; set; }
        public string Nombre { get; set; } = "";
        public string? Descripcion { get; set; }
        public bool Activo { get; set; } = true;
    }

    /// <summary>Tabla ZonaEntrega.</summary>
    public class ZonaEntrega
    {
        public int IdZonaEntrega { get; set; }
        public string Nombre { get; set; } = "";
        public decimal CostoFlete { get; set; }
        public bool Activo { get; set; } = true;
    }

    /// <summary>Tabla Servicio. IdPuesto null = no requiere personal.</summary>
    public class Servicio
    {
        public int IdServicio { get; set; }
        public int? IdPuesto { get; set; }
        public string Nombre { get; set; } = "";
        public string? Descripcion { get; set; }
        public string Unidad { get; set; } = "evento";
        public decimal Precio { get; set; }
        public bool Activo { get; set; } = true;
    }
}
