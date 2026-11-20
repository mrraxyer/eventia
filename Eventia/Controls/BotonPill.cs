using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    public enum VarianteBoton { Oscuro, Blanco, Lima }

    /// <summary>Botón en forma de píldora. Hereda de Button para conservar AcceptButton, teclado y accesibilidad.</summary>
    public class BotonPill : Button
    {
        private VarianteBoton variante;
        private bool sobre, presionado;

        public BotonPill()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint |
                     ControlStyles.ResizeRedraw, true);
            Font = Tema.TextoMedio;
            Cursor = Cursors.Hand;
        }

        protected override Size DefaultSize => new Size(160, 44);

        [Category("Eventia"), DefaultValue(VarianteBoton.Oscuro), Description("Oscuro, Blanco o Lima.")]
        public VarianteBoton Variante
        {
            get => variante;
            set { variante = value; Invalidate(); }
        }

        protected override void OnMouseEnter(System.EventArgs e) { sobre = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(System.EventArgs e) { sobre = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnEnabledChanged(System.EventArgs e) { sobre = presionado = false; Invalidate(); base.OnEnabledChanged(e); }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left) { presionado = true; Invalidate(); }
            base.OnMouseDown(e);
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            presionado = false;
            Invalidate();
            base.OnMouseUp(e);
        }

        private (Color fondo, Color texto, Color borde) Colores()
        {
            if (!Enabled)
                return variante == VarianteBoton.Blanco
                    ? (Tema.Pergamino, Tema.Gris, Tema.Borde)
                    : (Tema.Borde, Tema.Gris, Color.Empty);

            switch (variante)
            {
                case VarianteBoton.Oscuro:
                    return (presionado ? Dibujo.Mezclar(Tema.Tinta, Tema.Blanco, .25f) : sobre ? Tema.Carbon : Tema.Tinta,
                            Tema.Blanco, Color.Empty);
                case VarianteBoton.Blanco:
                    return (presionado ? Tema.Borde : sobre ? Tema.Pergamino : Tema.Blanco, Tema.Tinta, Tema.Borde);
                default:
                    return (Dibujo.Mezclar(Tema.Lima, Tema.Tinta, presionado ? .16f : sobre ? .08f : 0f), Tema.Tinta, Color.Empty);
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            Dibujo.FondoPadre(g, this);
            Dibujo.Suavizar(g);
            var (fondo, texto, borde) = Colores();

            using (var ruta = Dibujo.Pildora(new RectangleF(0, 0, Width, Height)))
                Dibujo.Rellenar(g, ruta, fondo);
            if (!borde.IsEmpty) Dibujo.Borde(g, Size, Height / 2f, borde);
            if (Focused && ShowFocusCues)
                Dibujo.Borde(g, Size, Height / 2f, variante == VarianteBoton.Oscuro ? Tema.Lima : Tema.Tinta, 2f);

            TextRenderer.DrawText(g, Text, Font, ClientRectangle, texto,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis);
        }
    }
}
