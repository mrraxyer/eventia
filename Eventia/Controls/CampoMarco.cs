using System;
using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>
    /// Marco blanco redondeado con borde que se oscurece con el foco y se pone rojo si es inválido.
    /// Base de CampoTexto, CampoLista y CampoNumero para que todos los campos se vean y validen igual.
    /// </summary>
    public class CampoMarco : PanelRedondeado
    {
        private bool invalido;

        public CampoMarco()
        {
            Radio = Tema.RadioCampo;
            MostrarBorde = true;
        }

        protected override Size DefaultSize => new Size(280, 48);

        [Category("Eventia"), DefaultValue(14)]
        public new int Radio { get => base.Radio; set => base.Radio = value; }

        [Category("Eventia"), DefaultValue(true)]
        public new bool MostrarBorde { get => base.MostrarBorde; set => base.MostrarBorde = value; }

        /// <summary>Borde rojo (Tema.Error) hasta que se quite; tiene prioridad sobre el borde de foco.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public bool Invalido
        {
            get => invalido;
            set { invalido = value; ActualizarBorde(); }
        }

        /// <summary>El control interno que recibe el foco (TextBox, ComboBox, NumericUpDown).</summary>
        [Browsable(false)]
        public virtual Control Editor => this;

        private void ActualizarBorde() =>
            ColorBorde = invalido ? Tema.Error : ContainsFocus ? Tema.Tinta : Tema.Borde;

        protected override void OnEnter(EventArgs e) { base.OnEnter(e); ActualizarBorde(); }
        protected override void OnLeave(EventArgs e) { base.OnLeave(e); ActualizarBorde(); }

        protected override void OnEnabledChanged(EventArgs e)
        {
            base.OnEnabledChanged(e);
            ColorRelleno = Enabled ? Tema.Blanco : Tema.Pergamino;
            foreach (Control c in Controls) c.BackColor = ColorRelleno;
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            Editor.Focus();
            base.OnMouseDown(e);
        }
    }

    /// <summary>Lista desplegable (llaves foráneas, regla 7) con el aspecto de CampoTexto.</summary>
    public class CampoLista : CampoMarco
    {
        private readonly ComboBox lista = new ComboBox
        {
            DropDownStyle = ComboBoxStyle.DropDownList,
            FlatStyle = FlatStyle.Flat,
            BackColor = Tema.Blanco,
            ForeColor = Tema.Tinta,
            Font = Tema.Texto,
        };

        public CampoLista()
        {
            Controls.Add(lista);
        }

        [Browsable(false)]
        public ComboBox Lista => lista;

        public override Control Editor => lista;

        /// <summary>Valor elegido; null si no hay selección o se eligió la opción vacía.</summary>
        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public object? Valor
        {
            get => lista.SelectedIndex < 0 || lista.SelectedValue is DBNull ? null : lista.SelectedValue;
            set
            {
                if (value == null) lista.SelectedIndex = -1;
                else lista.SelectedValue = value;
            }
        }

        /// <summary>
        /// Llena la lista. opcionVacia agrega al inicio una opción con valor NULL ("(Sin puesto)").
        /// Si el valor guardado ya no está activo, agrégalo a los datos antes de llamar.
        /// </summary>
        public void Cargar(System.Data.DataTable datos, string columnaTexto, string columnaValor, string? opcionVacia = null)
        {
            if (opcionVacia != null && columnaTexto == columnaValor)
            {
                // Con una sola columna, la opción vacía pondría su valor NULL encima de su propio texto.
                datos.Columns.Add("texto_lista", typeof(string));
                foreach (System.Data.DataRow f in datos.Rows) f["texto_lista"] = f[columnaValor];
                columnaTexto = "texto_lista";
            }
            if (opcionVacia != null)
            {
                // DataTable.Load copia NOT NULL y solo-lectura de SQL; la fila vacía no tiene esos valores.
                foreach (System.Data.DataColumn c in datos.Columns)
                {
                    c.AllowDBNull = true;
                    c.ReadOnly = false;
                }
                var fila = datos.NewRow();
                fila[columnaTexto] = opcionVacia;
                fila[columnaValor] = DBNull.Value;
                datos.Rows.InsertAt(fila, 0);
            }
            lista.DisplayMember = columnaTexto;
            lista.ValueMember = columnaValor;
            lista.DataSource = datos;
            // Sin BindingContext (control aún sin formulario) la lista sigue vacía; al enlazarse elige la primera opción sola.
            if (lista.Items.Count > 0) lista.SelectedIndex = opcionVacia != null ? 0 : -1;
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            lista.Bounds = new Rectangle(12, (Height - lista.Height) / 2, Math.Max(0, Width - 24), lista.Height);
        }
    }

    /// <summary>Cantidad o importe (regla 8) con el aspecto de CampoTexto.</summary>
    public class CampoNumero : CampoMarco
    {
        private readonly NumericUpDown numero = new NumericUpDown
        {
            BorderStyle = BorderStyle.None,
            BackColor = Tema.Blanco,
            ForeColor = Tema.Tinta,
            Font = Tema.Texto,
            ThousandsSeparator = true,
            TextAlign = HorizontalAlignment.Right,
        };

        public CampoNumero()
        {
            Controls.Add(numero);
        }

        [Browsable(false)]
        public NumericUpDown Numero => numero;

        public override Control Editor => numero;

        [Browsable(false), DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        public decimal Valor
        {
            get => numero.Value;
            set => numero.Value = Math.Max(numero.Minimum, Math.Min(numero.Maximum, value));
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            numero.Bounds = new Rectangle(14, (Height - numero.Height) / 2, Math.Max(0, Width - 28), numero.Height);
        }
    }
}

namespace Eventia.Controls
{
    /// <summary>Fecha, o fecha y hora, con DateTimePicker (regla 8) y el aspecto de CampoTexto.</summary>
    public class CampoFecha : CampoMarco
    {
        private readonly System.Windows.Forms.DateTimePicker fecha = new System.Windows.Forms.DateTimePicker
        {
            Format = System.Windows.Forms.DateTimePickerFormat.Custom,
            CustomFormat = "dd/MM/yyyy",
            Font = Eventia.Utils.Tema.Texto,
        };

        public CampoFecha()
        {
            Controls.Add(fecha);
        }

        [System.ComponentModel.Browsable(false)]
        public System.Windows.Forms.DateTimePicker Selector => fecha;

        public override System.Windows.Forms.Control Editor => fecha;

        /// <summary>Muestra y edita también la hora (entrega y recolección).</summary>
        [System.ComponentModel.Category("Eventia"), System.ComponentModel.DefaultValue(false)]
        public bool ConHora
        {
            get => fecha.CustomFormat.Contains("HH");
            set => fecha.CustomFormat = value ? "dd/MM/yyyy  HH:mm" : "dd/MM/yyyy";
        }

        [System.ComponentModel.Browsable(false), System.ComponentModel.DesignerSerializationVisibility(System.ComponentModel.DesignerSerializationVisibility.Hidden)]
        public System.DateTime Valor
        {
            get => fecha.Value;
            set => fecha.Value = value;
        }

        protected override void OnLayout(System.Windows.Forms.LayoutEventArgs e)
        {
            base.OnLayout(e);
            fecha.Bounds = new System.Drawing.Rectangle(10, (Height - fecha.Height) / 2, System.Math.Max(0, Width - 20), fecha.Height);
        }
    }
}
