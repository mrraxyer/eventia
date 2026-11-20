using System;
using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>Botón del menú lateral (fondo Tinta): ícono + texto; el activo lleva píldora lima.</summary>
    public class BotonMenu : Button
    {
        private Image? icono;
        private bool activo, sobre;

        public BotonMenu()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint |
                     ControlStyles.ResizeRedraw, true);
            Font = Tema.Texto;
            Cursor = Cursors.Hand;
        }

        protected override Size DefaultSize => new Size(216, 44);

        [Category("Eventia"), DefaultValue(null), Description("Ícono monocromo de 20 px; se pinta del color del texto.")]
        public Image? Icono
        {
            get => icono;
            set { icono = value; Invalidate(); }
        }

        [Category("Eventia"), DefaultValue(false), Description("Sección que se está mostrando.")]
        public bool Activo
        {
            get => activo;
            set { activo = value; AccessibleDescription = value ? "Sección actual" : null; Invalidate(); }
        }

        protected override void OnMouseEnter(EventArgs e) { sobre = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { sobre = false; Invalidate(); base.OnMouseLeave(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            Dibujo.FondoPadre(g, this);
            Dibujo.Suavizar(g);

            if (activo || sobre)
                using (var ruta = Dibujo.Pildora(new RectangleF(0, 0, Width, Height)))
                    Dibujo.Rellenar(g, ruta, activo ? Tema.Lima : Tema.Carbon);

            var color = activo ? Tema.Tinta : sobre ? Tema.Blanco : Dibujo.Mezclar(Tema.Blanco, Tema.Tinta, .3f);
            int x = 16;
            if (icono != null)
            {
                Dibujo.Icono(g, icono, new Rectangle(x, (Height - 20) / 2, 20, 20), color);
                x += 20 + 12;
            }
            TextRenderer.DrawText(g, Text, activo ? Tema.TextoMedio : Font, new Rectangle(x, 0, Width - x - 12, Height), color,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis);

            if (Focused && ShowFocusCues)
                Dibujo.Borde(g, Size, Height / 2f, activo ? Tema.Tinta : Tema.Lima, 2f);
        }
    }
}
