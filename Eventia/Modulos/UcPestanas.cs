using System;
using System.Collections.Generic;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Sección con título y pestañas (Catálogos, Inventario, Compras). Cada pestaña se crea la primera vez
    /// que se abre y se conserva al cambiar de pestaña (filtros y selección se mantienen).
    /// </summary>
    public class UcPestanas : UserControl
    {
        private readonly FlowLayoutPanel barra = new FlowLayoutPanel();
        private readonly Panel contenido = new Panel();
        private readonly List<(BotonPill boton, Func<Control> crear, Control? control)> pestanas =
            new List<(BotonPill, Func<Control>, Control?)>();

        public UcPestanas() : this("Sección") { }

        public UcPestanas(string titulo)
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;
            Padding = new Padding(20, 20, 20, 0);

            var lblTitulo = new Label { Text = titulo, Font = Tema.Encabezado, AutoSize = true, Dock = DockStyle.Top };
            barra.Dock = DockStyle.Top;
            barra.AutoSize = true; // con muchas pestañas o ventana angosta, baja a otra línea en vez de esconderlas
            barra.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            barra.WrapContents = true;
            barra.Padding = new Padding(0, 10, 0, 0);
            contenido.Dock = DockStyle.Fill;

            Controls.Add(contenido);
            Controls.Add(barra);
            Controls.Add(lblTitulo);
        }

        public void AgregarPestana(string titulo, Func<Control> crear)
        {
            var boton = new BotonPill { Text = titulo, Size = new Size(TextRenderer.MeasureText(titulo, Tema.TextoMedio).Width + 40, 36), Margin = new Padding(0, 0, 8, 8) };
            int indice = pestanas.Count;
            boton.Click += (_, _) => Mostrar(indice);
            pestanas.Add((boton, crear, null));
            barra.Controls.Add(boton);
            if (indice == 0) Mostrar(0);
            else boton.Variante = VarianteBoton.Blanco;
        }

        public void Mostrar(int indice)
        {
            for (int i = 0; i < pestanas.Count; i++)
            {
                var (boton, crear, control) = pestanas[i];
                bool activa = i == indice;
                boton.Variante = activa ? VarianteBoton.Lima : VarianteBoton.Blanco;
                boton.AccessibleDescription = activa ? "Pestaña actual" : null;
                if (activa && control == null)
                {
                    // Las pestañas internas no llevan margen propio: el de la sección ya lo da.
                    control = crear();
                    control.Dock = DockStyle.Fill;
                    control.Padding = new Padding(0, 8, 0, 20);
                    contenido.Controls.Add(control);
                    pestanas[i] = (boton, crear, control);
                }
                if (control != null) control.Visible = activa;
            }
        }
    }
}
