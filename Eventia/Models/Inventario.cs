namespace Eventia.Models
{
    /// <summary>Tabla Articulo. PrecioRenta y ExistenciaTotal solo se envían en el alta (ver usp_ArticuloGuardar).</summary>
    public class Articulo
    {
        public int IdArticulo { get; set; }
        public int IdCategoria { get; set; }
        public string Sku { get; set; } = "";
        public string Nombre { get; set; } = "";
        public string? Descripcion { get; set; }
        public decimal PrecioRenta { get; set; }
        public decimal CostoReposicion { get; set; }
        public int ExistenciaTotal { get; set; }
        public int ExistenciaMantenimiento { get; set; }
        public bool Activo { get; set; } = true;
    }

    /// <summary>Tabla Paquete. Su contenido (PaqueteArticulo) viaja aparte como tipo tabla.</summary>
    public class Paquete
    {
        public int IdPaquete { get; set; }
        public int? IdTipoEvento { get; set; }
        public string Nombre { get; set; } = "";
        public string? Descripcion { get; set; }
        public decimal Precio { get; set; }
        public bool Activo { get; set; } = true;
    }
}
