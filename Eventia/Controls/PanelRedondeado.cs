using System;
using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>Panel con esquinas redondeadas. Recorta su región para que los hijos no se salgan de las esquinas.</summary>
    public class PanelRedondeado : Panel
    {
        private int radio = Tema.RadioTarjeta;
        private bool mostrarBorde;
        private Color colorBorde = Tema.Borde;

        public PanelRedondeado()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            base.BackColor = Tema.Blanco;
        }

        [Category("Eventia"), DefaultValue(28), Description("Radio de las esquinas en píxeles.")]
        public int Radio
        {
            get => radio;
            set { radio = Math.Max(0, value); ActualizarRegion(); Invalidate(); }
        }

        // Es el BackColor real: así los Label hijos heredan el color del relleno.
        [Category("Eventia"), DefaultValue(typeof(Color), "255, 255, 255"), Description("Color de relleno.")]
        public Color ColorRelleno
        {
            get => base.BackColor;
            set => base.BackColor = value;
        }

        [Browsable(false), EditorBrowsable(EditorBrowsableState.Never), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public override Color BackColor
        {
            get => base.BackColor;
            set => base.BackColor = value;
        }

        [Category("Eventia"), DefaultValue(false), Description("Dibuja un borde de 1 px.")]
        public bool MostrarBorde
        {
            get => mostrarBorde;
            set { mostrarBorde = value; Invalidate(); }
        }

        [Category("Eventia"), DefaultValue(typeof(Color), "210, 210, 200"), Description("Color del borde.")]
        public Color ColorBorde
        {
            get => colorBorde;
            set { colorBorde = value; Invalidate(); }
        }

        protected override void OnSizeChanged(EventArgs e)
        {
            base.OnSizeChanged(e);
            ActualizarRegion();
        }

        // La región es 1 px más grande que la figura: la región no tiene antialiasing y recortaría el borde suavizado.
        private void ActualizarRegion()
        {
            if (Width <= 0 || Height <= 0) return;
            var anterior = Region;
            using (var ruta = Dibujo.Redondeado(new RectangleF(-1, -1, Width + 2, Height + 2), radio + 1))
                Region = new Region(ruta);
            anterior?.Dispose();
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            PintarFondoPadre(e.Graphics);
            var g = e.Graphics;
            Dibujo.Suavizar(g);
            using (var ruta = Dibujo.Redondeado(new RectangleF(0, 0, Width, Height), radio))
                Dibujo.Rellenar(g, ruta, ColorRelleno);
            if (mostrarBorde) Dibujo.Borde(g, Size, radio, colorBorde);
        }

        /// <summary>Pinta lo que hay detrás (las esquinas) con el fondo real del padre, aunque también sea redondeado.</summary>
        protected void PintarFondoPadre(Graphics g)
        {
            if (Parent == null) return;
            var estado = g.Save();
            g.TranslateTransform(-Left, -Top);
            var pe = new PaintEventArgs(g, Bounds);
            InvokePaintBackground(Parent, pe);
            InvokePaint(Parent, pe);
            g.Restore(estado);
        }
    }
}
