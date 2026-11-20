using System;

namespace Eventia.Models
{
    /// <summary>Fila de usp_ReservacionObtener: la reservación con su dinero (Pagos la usa para decidir qué se puede hacer).</summary>
    public class ReservacionDetalle
    {
        public int IdReservacion { get; set; }
        public string Folio { get; set; } = "";
        public string Cliente { get; set; } = "";
        public string Telefono { get; set; } = "";
        public string TipoEvento { get; set; } = "";
        public string Zona { get; set; } = "";
        public DateTime FechaEvento { get; set; }
        public DateTime FechaEntrega { get; set; }
        public DateTime FechaRecoleccion { get; set; }
        public string DireccionEvento { get; set; } = "";
        public int IdEstado { get; set; }
        public string Estado { get; set; } = "";
        public decimal Total { get; set; }
        public decimal Pagado { get; set; }
        public decimal Saldo { get; set; }
        public decimal DepositoGarantia { get; set; }
        public decimal DepositoPagado { get; set; }
        public decimal Cargos { get; set; }
        public string? Vehiculo { get; set; }

        public decimal DepositoPendiente => Math.Max(0, DepositoGarantia - DepositoPagado);
    }

    /// <summary>Vista previa de una cancelación (fn_ReembolsoCancelacion).</summary>
    public class ReembolsoCancelacion
    {
        public int DiasParaEvento { get; set; }
        public decimal Pagado { get; set; }
        public int Porcentaje { get; set; }
        public decimal Reembolso { get; set; }
        public decimal Deposito { get; set; }
    }
}
