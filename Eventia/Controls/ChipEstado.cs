using System;
using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    public enum EstiloChip { Gris, Lima }

    /// <summary>Píldora con texto de estado. El ancho se ajusta al texto.</summary>
    public class ChipEstado : Control
    {
        private const int IdConfirmada = 2; // id fijo en EstadoReservacion (CLAUDE.md)
        private EstiloChip estilo;

        public ChipEstado()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint |
                     ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            SetStyle(ControlStyles.Selectable, false);
            BackColor = Color.Transparent;
            Font = Tema.Pequeno;
        }

        protected override Size DefaultSize => new Size(100, 28);

        [Category("Eventia"), DefaultValue(EstiloChip.Gris), Description("Lima para Confirmada; Gris para lo demás.")]
        public EstiloChip Estilo
        {
            get => estilo;
            set { estilo = value; Invalidate(); }
        }

        public static EstiloChip EstiloPara(int idEstadoReservacion) =>
            idEstadoReservacion == IdConfirmada ? EstiloChip.Lima : EstiloChip.Gris;

        public static EstiloChip EstiloPara(string? texto) =>
            string.Equals(texto?.Trim(), "Confirmada", StringComparison.OrdinalIgnoreCase) ? EstiloChip.Lima : EstiloChip.Gris;

        protected override void OnTextChanged(EventArgs e) { AjustarAncho(); base.OnTextChanged(e); }
        protected override void OnFontChanged(EventArgs e) { AjustarAncho(); base.OnFontChanged(e); }

        private void AjustarAncho() =>
            Width = TextRenderer.MeasureText(Text, Font, Size.Empty, TextFormatFlags.NoPadding).Width + 24;

        protected override void OnPaint(PaintEventArgs e) => Dibujar(e.Graphics, ClientRectangle, Text, estilo, Font);

        /// <summary>
        /// Dibuja un chip en cualquier rectángulo; las tablas lo usan en CellPainting para la columna de estado.
        /// El ancho se ajusta al texto y se alinea a la izquierda del rectángulo.
        /// </summary>
        public static void Dibujar(Graphics g, Rectangle area, string texto, EstiloChip estilo, Font fuente, bool ajustarAlTexto = false)
        {
            var r = area;
            if (ajustarAlTexto)
            {
                int ancho = Math.Min(area.Width, TextRenderer.MeasureText(texto, fuente, Size.Empty, TextFormatFlags.NoPadding).Width + 24);
                r = new Rectangle(area.X, area.Y + (area.Height - 28) / 2, ancho, Math.Min(28, area.Height));
            }
            var estado = g.Save();
            Dibujo.Suavizar(g);
            using (var ruta = Dibujo.Pildora(new RectangleF(r.X, r.Y, r.Width, r.Height)))
            {
                Dibujo.Rellenar(g, ruta, estilo == EstiloChip.Lima ? Tema.Lima : Tema.Pergamino);
                if (estilo == EstiloChip.Gris)
                    using (var borde = Dibujo.Redondeado(new RectangleF(r.X + .5f, r.Y + .5f, r.Width - 1, r.Height - 1), (r.Height - 1) / 2f))
                    using (var pen = new Pen(Tema.Borde))
                        g.DrawPath(pen, borde);
            }
            g.Restore(estado);
            TextRenderer.DrawText(g, texto, fuente, r, Tema.Tinta,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding);
        }
    }
}
