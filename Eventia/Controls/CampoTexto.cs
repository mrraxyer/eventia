using System;
using System.ComponentModel;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>Campo redondeado blanco con ícono, placeholder y modo contraseña con botón de ojo.</summary>
    [DefaultEvent("TextChanged"), DefaultProperty("Text")]
    public class CampoTexto : CampoMarco
    {
        private const int EM_SETCUEBANNER = 0x1501;

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);

        // Inicializados antes del constructor base, que ya consulta Text.
        private readonly TextBox caja = new TextBox();
        private readonly BotonOjo ojo = new BotonOjo();
        private Image? icono;
        private string placeholder = "";
        private bool esContrasena;

        public CampoTexto()
        {
            Cursor = Cursors.IBeam;

            caja.BorderStyle = BorderStyle.None;
            caja.BackColor = Tema.Blanco;
            caja.ForeColor = Tema.Tinta;
            caja.Font = Tema.Texto;
            caja.TextChanged += (_, _) => OnTextChanged(EventArgs.Empty);
            caja.HandleCreated += (_, _) => AplicarPlaceholder();

            ojo.Visible = false;
            ojo.Click += (_, _) =>
            {
                caja.UseSystemPasswordChar = !caja.UseSystemPasswordChar;
                ojo.TextoVisible = !caja.UseSystemPasswordChar;
            };

            Controls.Add(caja);
            Controls.Add(ojo);
        }

        [Browsable(true), EditorBrowsable(EditorBrowsableState.Always), DesignerSerializationVisibility(DesignerSerializationVisibility.Visible)]
        public override string Text
        {
            get => caja.Text;
            set => caja.Text = value;
        }

        /// <summary>El TextBox interno, para eventos como KeyDown o propiedades como MaxLength.</summary>
        [Browsable(false)]
        public TextBox CajaTexto => caja;

        public override Control Editor => caja;

        [Category("Eventia"), DefaultValue(null), Description("Ícono monocromo de 20 px a la izquierda; se pinta gris.")]
        public Image? Icono
        {
            get => icono;
            set { icono = value; PerformLayout(); Invalidate(); }
        }

        [Category("Eventia"), DefaultValue(""), Description("Texto de ayuda cuando el campo está vacío.")]
        public string Placeholder
        {
            get => placeholder;
            set { placeholder = value ?? ""; AplicarPlaceholder(); }
        }

        [Category("Eventia"), DefaultValue(false), Description("Oculta el texto y muestra el botón de ojo.")]
        public bool EsContrasena
        {
            get => esContrasena;
            set
            {
                esContrasena = value;
                caja.UseSystemPasswordChar = value;
                ojo.TextoVisible = false;
                ojo.Visible = value;
                PerformLayout();
            }
        }

        // Cue banner nativo de Windows: .NET Framework no tiene TextBox.PlaceholderText. wParam 1 = visible también con foco.
        private void AplicarPlaceholder()
        {
            if (caja.IsHandleCreated) SendMessage(caja.Handle, EM_SETCUEBANNER, (IntPtr)1, placeholder);
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            int izquierda = icono != null ? 16 + 20 + 10 : 16;
            int derecha = esContrasena ? 8 + 32 + 4 : 16;
            ojo.Bounds = new Rectangle(Width - 8 - 32, (Height - 32) / 2, 32, 32);
            caja.Bounds = new Rectangle(izquierda, (Height - caja.Height) / 2, Math.Max(0, Width - izquierda - derecha), caja.Height);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (icono != null)
                Dibujo.Icono(e.Graphics, icono, new Rectangle(16, (Height - 20) / 2, 20, 20), Tema.Gris);
        }

        /// <summary>Botón de ojo dibujado a mano (estilo Lucide) para no depender de recursos.</summary>
        private sealed class BotonOjo : Button
        {
            private bool textoVisible;

            public BotonOjo()
            {
                SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
                Cursor = Cursors.Hand;
                AccessibleName = "Mostrar contraseña";
            }

            public bool TextoVisible
            {
                get => textoVisible;
                set
                {
                    textoVisible = value;
                    AccessibleName = value ? "Ocultar contraseña" : "Mostrar contraseña";
                    Invalidate();
                }
            }

            protected override void OnPaint(PaintEventArgs e)
            {
                var g = e.Graphics;
                Dibujo.FondoPadre(g, this);
                Dibujo.Suavizar(g);
                float cx = Width / 2f, cy = Height / 2f;
                using (var pen = new Pen(Focused && ShowFocusCues ? Tema.Tinta : Tema.Gris, 1.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                using (var ruta = new GraphicsPath())
                {
                    ruta.AddBezier(cx - 9, cy, cx - 5, cy - 6.5f, cx + 5, cy - 6.5f, cx + 9, cy);
                    ruta.AddBezier(cx + 9, cy, cx + 5, cy + 6.5f, cx - 5, cy + 6.5f, cx - 9, cy);
                    g.DrawPath(pen, ruta);
                    g.DrawEllipse(pen, cx - 2.6f, cy - 2.6f, 5.2f, 5.2f);
                    if (textoVisible) g.DrawLine(pen, cx - 8, cy + 8, cx + 8, cy - 8);
                }
            }
        }
    }
}
