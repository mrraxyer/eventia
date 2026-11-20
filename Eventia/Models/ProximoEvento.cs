using System;

namespace Eventia.Models
{
    /// <summary>Fila de vw_ProximosEventos.</summary>
    public class ProximoEvento
    {
        public int IdReservacion { get; set; }
        public string Folio { get; set; } = "";
        public string Cliente { get; set; } = "";
        public string TipoEvento { get; set; } = "";
        public DateTime FechaEvento { get; set; }
        public int IdEstadoReservacion { get; set; }
        public string EstadoTexto { get; set; } = "";
    }
}
