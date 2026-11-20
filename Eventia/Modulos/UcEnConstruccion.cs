using System.Drawing;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>Lugar de una sección que todavía no se programa.</summary>
    public class UcEnConstruccion : UserControl
    {
        public UcEnConstruccion() : this("Sección") { }

        public UcEnConstruccion(string seccion)
        {
            BackColor = Tema.Pergamino;
            Padding = new Padding(20);

            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Padding = new Padding(32) };
            var mensaje = new Label
            {
                Dock = DockStyle.Fill,
                TextAlign = ContentAlignment.MiddleCenter,
                Font = Tema.Texto,
                ForeColor = Tema.Gris,
                Text = "Esta sección está en construcción.",
            };
            var titulo = new Label { Dock = DockStyle.Top, AutoSize = true, Font = Tema.Encabezado, ForeColor = Tema.Tinta, Text = seccion };
            tarjeta.Controls.Add(mensaje);
            tarjeta.Controls.Add(titulo);
            Controls.Add(tarjeta);
        }
    }
}
