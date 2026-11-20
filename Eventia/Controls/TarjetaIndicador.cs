using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>Tarjeta con una etiqueta gris arriba y un número grande abajo ("Eventos del mes" / "18").</summary>
    public class TarjetaIndicador : PanelRedondeado
    {
        private string etiqueta = "Indicador";
        private string valor = "0";

        public TarjetaIndicador()
        {
            Padding = new Padding(24);
            Font = Tema.Numero; // fuente del número; la etiqueta siempre usa Tema.Pequeno
        }

        protected override Size DefaultSize => new Size(240, 140);

        [Category("Eventia"), DefaultValue("Indicador")]
        public string Etiqueta
        {
            get => etiqueta;
            set { etiqueta = value ?? ""; AccessibleName = etiqueta; Invalidate(); }
        }

        [Category("Eventia"), DefaultValue("0"), Description("Texto ya formateado: \"18\", \"$42,300\"…")]
        public string Valor
        {
            get => valor;
            set { valor = value ?? ""; AccessibleDescription = valor; Invalidate(); }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var area = new Rectangle(Padding.Left, Padding.Top, Width - Padding.Horizontal, Height - Padding.Vertical);
            const TextFormatFlags linea = TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding;
            TextRenderer.DrawText(e.Graphics, etiqueta, Tema.Pequeno, area, Tema.Gris, linea | TextFormatFlags.Left | TextFormatFlags.Top);
            TextRenderer.DrawText(e.Graphics, valor, Font, area, Tema.Tinta, linea | TextFormatFlags.Left | TextFormatFlags.Bottom);
        }
    }
}
