using System;

namespace Eventia.Models
{
    /// <summary>Tabla Proveedor.</summary>
    public class Proveedor
    {
        public int IdProveedor { get; set; }
        public string RazonSocial { get; set; } = "";
        public string Rfc { get; set; } = "";
        public string? Contacto { get; set; }
        public string Telefono { get; set; } = "";
        public string? Correo { get; set; }
        public bool Activo { get; set; } = true;
    }

    /// <summary>Encabezado de Compra (solo lectura: folio, usuario y total los pone usp_RegistrarCompra).</summary>
    public class Compra
    {
        public int IdCompra { get; set; }
        public string Folio { get; set; } = "";
        public int IdProveedor { get; set; }
        public string Proveedor { get; set; } = "";
        public DateTime FechaCompra { get; set; }
        public string Estado { get; set; } = "";
        public decimal Total { get; set; }
        public string Registro { get; set; } = "";
    }
}
