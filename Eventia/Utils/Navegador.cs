using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows.Forms;
using Eventia.Controls;

namespace Eventia.Utils
{
    /// <summary>
    /// Cambia la sección que se ve en el panel de contenido. Cada visita crea una instancia nueva
    /// (los datos se recargan) y libera la anterior.
    /// </summary>
    public sealed class Navegador
    {
        private readonly Control contenedor;
        private readonly Dictionary<string, (BotonMenu boton, Func<Control> crear)> secciones =
            new Dictionary<string, (BotonMenu, Func<Control>)>();

        public Navegador(Control contenedor) => this.contenedor = contenedor;

        public string? Actual { get; private set; }

        public void Registrar(string seccion, BotonMenu boton, Func<Control> crear)
        {
            secciones[seccion] = (boton, crear);
            boton.Click += (_, _) => Ir(seccion);
        }

        /// <summary>false si el perfil no tiene esa sección (no se registró).</summary>
        public bool Existe(string seccion) => secciones.ContainsKey(seccion);

        public void Ir(string seccion)
        {
            if (!secciones.TryGetValue(seccion, out var destino)) return;

            var nueva = destino.crear();
            nueva.Dock = DockStyle.Fill;

            contenedor.SuspendLayout();
            foreach (var anterior in contenedor.Controls.Cast<Control>().ToList())
            {
                contenedor.Controls.Remove(anterior);
                anterior.Dispose();
            }
            contenedor.Controls.Add(nueva);
            contenedor.ResumeLayout();

            foreach (var (boton, _) in secciones.Values)
                boton.Activo = boton == destino.boton;
            Actual = seccion;
        }
    }
}
