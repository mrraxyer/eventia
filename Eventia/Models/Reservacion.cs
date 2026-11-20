using System;

namespace Eventia.Models
{
    /// <summary>
    /// Encabezado que la pantalla manda a usp_RegistrarReservacion. Folio, subtotal, flete, depósito,
    /// estado y usuario que registra los pone el SP; el total es columna calculada.
    /// </summary>
    public class NuevaReservacion
    {
        public int IdCliente { get; set; }
        public int IdTipoEvento { get; set; }
        public int IdZonaEntrega { get; set; }
        public DateTime FechaEvento { get; set; }
        public DateTime FechaEntrega { get; set; }
        public DateTime FechaRecoleccion { get; set; }
        public string DireccionEvento { get; set; } = "";
        public int NumInvitados { get; set; }
        public decimal DescuentoPct { get; set; }
        public int? IdUsuarioAutoriza { get; set; }
        public string? Notas { get; set; }
    }

    /// <summary>Parámetros de Configuracion que usa el resumen de la reservación.</summary>
    public class ConfiguracionReservacion
    {
        public decimal AnticipoMinPct { get; set; }
        public decimal DescuentoSinAutPct { get; set; }
        public decimal DepositoPct { get; set; }
        public int DiasMaxAnticipacion { get; set; }

        /// <summary>Arriba de este % se pide autorización: el de Configuracion, sin pasar el 10 % que fija la tabla.</summary>
        public decimal LimiteSinAutorizacion => Math.Min(DescuentoSinAutPct, 10m);
    }
}
