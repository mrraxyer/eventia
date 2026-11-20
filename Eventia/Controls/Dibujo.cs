using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

namespace Eventia.Controls
{
    /// <summary>Rutinas de dibujo compartidas por los controles propios.</summary>
    internal static class Dibujo
    {
        /// <summary>Rectángulo con esquinas redondeadas. Un radio mayor que la mitad del alto da una píldora.</summary>
        public static GraphicsPath Redondeado(RectangleF r, float radio)
        {
            var p = new GraphicsPath();
            float d = Math.Min(radio * 2, Math.Min(r.Width, r.Height));
            if (d <= 0)
            {
                p.AddRectangle(r);
                return p;
            }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        /// <summary>
        /// Limpia con el color del padre. Button ignora BackColor = Transparent cuando se pinta a mano,
        /// así que los botones redondos pintan sus esquinas con esto.
        /// </summary>
        public static void FondoPadre(Graphics g, System.Windows.Forms.Control c)
        {
            var p = c.Parent;
            while (p != null && p.BackColor.A < 255) p = p.Parent;
            g.Clear(p?.BackColor ?? Utils.Tema.Pergamino);
        }

        public static GraphicsPath Pildora(RectangleF r) => Redondeado(r, r.Height / 2);

        // PixelOffsetMode.HighQuality: el píxel (0,0) cubre [0,1], así los trazos de 1 px en x.5 quedan nítidos.
        public static void Suavizar(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        }

        public static void Rellenar(Graphics g, GraphicsPath ruta, Color color)
        {
            using (var b = new SolidBrush(color)) g.FillPath(b, ruta);
        }

        /// <summary>Borde de 1 px dentro del rectángulo del control.</summary>
        public static void Borde(Graphics g, Size tamano, float radio, Color color, float grosor = 1f)
        {
            float m = grosor / 2;
            using (var ruta = Redondeado(new RectangleF(m, m, tamano.Width - grosor, tamano.Height - grosor), Math.Max(0, radio - m)))
            using (var pen = new Pen(color, grosor))
                g.DrawPath(pen, ruta);
        }

        public static Color Mezclar(Color a, Color b, float t) => Color.FromArgb(
            (int)(a.R + (b.R - a.R) * t),
            (int)(a.G + (b.G - a.G) * t),
            (int)(a.B + (b.B - a.B) * t));

        /// <summary>Dibuja un ícono monocromo (PNG con transparencia) pintado del color indicado.</summary>
        public static void Icono(Graphics g, Image icono, Rectangle destino, Color color)
        {
            var matriz = new ColorMatrix(new[]
            {
                new float[] { 0, 0, 0, 0, 0 },
                new float[] { 0, 0, 0, 0, 0 },
                new float[] { 0, 0, 0, 0, 0 },
                new float[] { 0, 0, 0, color.A / 255f, 0 },
                new float[] { color.R / 255f, color.G / 255f, color.B / 255f, 0, 1 },
            });
            using (var atributos = new ImageAttributes())
            {
                atributos.SetColorMatrix(matriz);
                g.DrawImage(icono, destino, 0, 0, icono.Width, icono.Height, GraphicsUnit.Pixel, atributos);
            }
        }
    }
}
