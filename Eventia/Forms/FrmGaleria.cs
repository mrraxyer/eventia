#if DEBUG
using System.Data;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>Solo Debug: muestra todos los controles propios para revisarlos a ojo. Se abre con el argumento "galeria".</summary>
    public class FrmGaleria : Form
    {
        private static readonly Bitmap Icono = CrearIconoDemo();

        public FrmGaleria()
        {
            Text = "Galería de controles";
            BackColor = Tema.Pergamino;
            Font = Tema.Texto;
            ClientSize = new Size(1340, 860);
            StartPosition = FormStartPosition.CenterScreen;
            VentanaOscura.Aplicar(this);

            var contenido = new FlowLayoutPanel
            {
                Dock = DockStyle.Fill,
                AutoScroll = true,
                FlowDirection = FlowDirection.TopDown,
                WrapContents = false,
                Padding = new Padding(32),
            };
            Controls.Add(contenido);
            Controls.Add(CrearMenu()); // se agrega después para que se acomode primero a la izquierda

            contenido.Controls.Add(Titulo("Botones"));
            contenido.Controls.Add(Fila(
                new BotonPill { Text = "Guardar" },
                new BotonPill { Text = "Cancelar", Variante = VarianteBoton.Blanco },
                new BotonPill { Text = "Nueva reservación", Variante = VarianteBoton.Lima, Width = 200 },
                new BotonPill { Text = "Desactivado", Enabled = false },
                new BotonPill { Text = "Desactivado", Variante = VarianteBoton.Blanco, Enabled = false }));

            contenido.Controls.Add(Titulo("Campos"));
            contenido.Controls.Add(Fila(
                new CampoTexto { Placeholder = "Usuario", Icono = Icono },
                new CampoTexto { Placeholder = "Contraseña", Icono = Icono, EsContrasena = true, Text = "secreto123" },
                new CampoTexto { Placeholder = "Sin ícono" }));

            contenido.Controls.Add(Titulo("Tarjetas y paneles"));
            var recorte = new PanelRedondeado { ColorRelleno = Tema.Carbon, Size = new Size(240, 140) };
            recorte.Controls.Add(new Panel { BackColor = Tema.Lima, Bounds = new Rectangle(-10, -10, 90, 90) });
            recorte.Controls.Add(new Label { Text = "Recorte de hijos", ForeColor = Tema.Blanco, AutoSize = true, Location = new Point(24, 100) });
            contenido.Controls.Add(Fila(
                new TarjetaIndicador { Etiqueta = "Eventos del mes", Valor = "18" },
                new TarjetaIndicador { Etiqueta = "Por cobrar", Valor = "$42,300", MostrarBorde = true },
                new TarjetaIndicador { Etiqueta = "Bienvenida", Valor = "Hola", ColorRelleno = Tema.Lima },
                recorte));

            contenido.Controls.Add(Titulo("Chips de estado"));
            string[] estados = { "Pendiente", "Confirmada", "Liquidada", "Entregada", "Recolectada", "Cerrada", "Cancelada" };
            contenido.Controls.Add(Fila(estados
                .Select((nombre, i) => (Control)new ChipEstado { Text = nombre, Estilo = ChipEstado.EstiloPara(i + 1) })
                .Append(new ChipEstado { Text = "Saldo pendiente", Estilo = ChipEstado.EstiloPara("Saldo pendiente") })
                .ToArray()));

            contenido.Controls.Add(Titulo("Tabla"));
            var tablaFondo = new PanelRedondeado { Size = new Size(820, 260), Padding = new Padding(16) };
            var grid = new DataGridView { Dock = DockStyle.Fill, ReadOnly = true, AllowUserToAddRows = false };
            EstiloGrid.Aplicar(grid);
            grid.DataSource = DatosDemo();
            tablaFondo.Controls.Add(grid);
            contenido.Controls.Add(tablaFondo);
        }

        private Control CrearMenu()
        {
            var menu = new Panel { Dock = DockStyle.Left, Width = 248, BackColor = Tema.Tinta };
            string[] secciones = { "Inicio", "Reservaciones", "Clientes", "Pagos", "Entregas", "Inventario" };
            for (int i = 0; i < secciones.Length; i++)
            {
                var boton = new BotonMenu { Text = secciones[i], Icono = Icono, Activo = i == 0, Location = new Point(16, 32 + i * 52) };
                boton.Click += (s, _) => { foreach (var b in menu.Controls.OfType<BotonMenu>()) b.Activo = b == s; };
                menu.Controls.Add(boton);
            }
            return menu;
        }

        private static Label Titulo(string texto) => new Label
        {
            Text = texto,
            Font = Tema.Subtitulo,
            ForeColor = Tema.Tinta,
            AutoSize = true,
            Margin = new Padding(0, 8, 0, 12),
        };

        private static FlowLayoutPanel Fila(params Control[] controles)
        {
            var fila = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Margin = new Padding(0, 0, 0, 16) };
            foreach (var c in controles) c.Margin = new Padding(0, 0, 12, 0);
            fila.Controls.AddRange(controles);
            return fila;
        }

        private static DataTable DatosDemo()
        {
            var t = new DataTable();
            t.Columns.Add("Folio");
            t.Columns.Add("Cliente");
            t.Columns.Add("Fecha de entrega");
            t.Columns.Add("Estado");
            t.Columns.Add("Total");
            t.Rows.Add("R-0001", "María López", "21/11/2026", "Confirmada", "$12,500.00");
            t.Rows.Add("R-0002", "Eventos Sol", "22/11/2026", "Pendiente", "$8,300.00");
            t.Rows.Add("R-0003", "Juan Pérez", "28/11/2026", "Liquidada", "$21,000.00");
            t.Rows.Add("R-0004", "Colegio Arce", "05/12/2026", "Cancelada", "$4,750.00");
            return t;
        }

        // Los íconos reales vivirán en Resources/; este sustituto solo sirve para ver la alineación y el teñido.
        private static Bitmap CrearIconoDemo()
        {
            var bmp = new Bitmap(20, 20);
            using (var g = Graphics.FromImage(bmp))
            using (var pen = new Pen(Color.Black, 1.8f))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.DrawRectangle(pen, 3, 4, 14, 13);
                g.DrawLine(pen, 3, 8, 17, 8);
                g.DrawLine(pen, 7, 2, 7, 5);
                g.DrawLine(pen, 13, 2, 13, 5);
            }
            return bmp;
        }
    }
}
#endif
