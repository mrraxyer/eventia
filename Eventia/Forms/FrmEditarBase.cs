using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Utils;

namespace Eventia.Forms
{
    public enum ModoEdicion { Nuevo, Edicion }

    /// <summary>
    /// Diálogo de alta/edición que repiten todos los catálogos (Frm&lt;Entidad&gt;Editar, CLAUDE.md › Patrón de catálogos).
    /// Da: título según el modo, pestañas, campos en rejilla de 2 columnas con mensaje de error debajo,
    /// validación de obligatorios y el flujo de Guardar (desactiva botones, muestra errores de SQL, cierra con OK).
    /// </summary>
    public class FrmEditarBase : Form
    {
        private const int Margen = 24, AnchoColumna = 300, SeparacionColumnas = 16, AltoFilaCampo = 92;
        private const int AltoEncabezado = 64, AltoPestanas = 48, AltoPie = 76;

        private readonly Label lblTitulo = new Label();
        private readonly FlowLayoutPanel barraPestanas = new FlowLayoutPanel();
        private readonly Panel contenido = new Panel();
        private readonly List<(BotonPill boton, Panel panel)> pestanas = new List<(BotonPill, Panel)>();
        private readonly Dictionary<CampoMarco, Label> errores = new Dictionary<CampoMarco, Label>();
        private readonly List<(CampoMarco campo, Func<bool> vacio)> obligatorios = new List<(CampoMarco, Func<bool>)>();
        protected readonly BotonPill BtnGuardar = new BotonPill();
        protected readonly BotonPill BtnCancelar = new BotonPill();

        // Solo para el diseñador.
        public FrmEditarBase() : this("registro", null) { }

        /// <param name="femenino">"Nueva categoría" en lugar de "Nuevo categoría".</param>
        protected FrmEditarBase(string entidad, int? id, bool femenino = false)
        {
            Id = id;
            Modo = id == null ? ModoEdicion.Nuevo : ModoEdicion.Edicion;
            Text = (Modo == ModoEdicion.Nuevo ? (femenino ? "Nueva " : "Nuevo ") : "Editar ") + entidad;
            ConstruirVentana();
        }

        public ModoEdicion Modo { get; }

        /// <summary>Llave del registro en edición; null en alta.</summary>
        protected int? Id { get; }

        /// <summary>Llave que devolvió el SP al guardar; la lista la usa para seleccionar la fila.</summary>
        public int? IdGuardado { get; private set; }

        /// <summary>
        /// Se llama al abrir en ambos modos: llena listas y, en Edición, carga el registro.
        /// Si falla, el diálogo se cierra.
        /// </summary>
        protected virtual Task CargarAsync() => Task.CompletedTask;

        /// <summary>Validación en pantalla. La base ya revisó obligatorios; marca más errores con MarcarError.</summary>
        protected virtual void Validar() { }

        /// <summary>Última pregunta antes de guardar (p. ej. confirmar un cambio de precio). false cancela sin error.</summary>
        protected virtual bool Confirmar() => true;

        /// <summary>Título de la ventana y del encabezado cuando no es "Nuevo/Editar entidad".</summary>
        protected string Titulo
        {
            get => Text;
            set { Text = value; lblTitulo.Text = value; }
        }

        /// <summary>Llama al repositorio y devuelve la llave guardada.</summary>
        protected virtual Task<int> GuardarAsync() => throw new NotImplementedException();

        /// <summary>Agrega una pestaña y devuelve el panel donde van sus controles. La barra solo se ve con 2 o más.</summary>
        protected Panel AgregarPestana(string titulo)
        {
            var panel = new Panel { Dock = DockStyle.Fill, Visible = pestanas.Count == 0 };
            var boton = new BotonPill { Text = titulo, Size = new Size(120, 36), Margin = new Padding(0, 0, 8, 0) };
            int indice = pestanas.Count;
            boton.Click += (_, _) => MostrarPestana(indice);
            pestanas.Add((boton, panel));
            contenido.Controls.Add(panel);
            barraPestanas.Controls.Add(boton);
            barraPestanas.Visible = pestanas.Count > 1;
            MostrarPestana(0);
            return panel;
        }

        protected void MostrarPestana(int indice)
        {
            for (int i = 0; i < pestanas.Count; i++)
            {
                pestanas[i].panel.Visible = i == indice;
                pestanas[i].boton.Variante = i == indice ? VarianteBoton.Lima : VarianteBoton.Blanco;
                pestanas[i].boton.AccessibleDescription = i == indice ? "Pestaña actual" : null;
            }
        }

        /// <summary>Rectángulo de la celda (columna, fila) de la rejilla de campos; para tablas de detalle u otros controles.</summary>
        protected Rectangle Celda(int columna, int fila, int columnas = 1, int filas = 1) => new Rectangle(
            Margen + columna * (AnchoColumna + SeparacionColumnas),
            16 + fila * AltoFilaCampo,
            AnchoColumna * columnas + SeparacionColumnas * (columnas - 1),
            filas * AltoFilaCampo - 24);

        /// <summary>
        /// Etiqueta + CampoTexto + mensaje de error en la celda (columna, fila) de una rejilla de 2 columnas.
        /// columnas = 2 ocupa todo el ancho.
        /// </summary>
        protected CampoTexto AgregarCampo(Panel destino, string etiqueta, int columna, int fila,
                                          bool obligatorio = false, int maximo = 0, int columnas = 1)
        {
            CampoTexto? campo = null;
            campo = Colocar(new CampoTexto(), destino, etiqueta, columna, fila, columnas,
                            obligatorio ? () => campo!.Text.Trim().Length == 0 : (Func<bool>?)null);
            if (maximo > 0) campo.CajaTexto.MaxLength = maximo;
            campo.TextChanged += (_, _) => QuitarError(campo);
            return campo;
        }

        /// <summary>Lista desplegable para una llave foránea (regla 7). Se llena con CampoLista.Cargar en CargarAsync.</summary>
        protected CampoLista AgregarLista(Panel destino, string etiqueta, int columna, int fila,
                                          bool obligatorio = false, int columnas = 1)
        {
            CampoLista? campo = null;
            campo = Colocar(new CampoLista(), destino, etiqueta, columna, fila, columnas,
                            obligatorio ? () => campo!.Valor == null : (Func<bool>?)null);
            campo.Lista.SelectedIndexChanged += (_, _) => QuitarError(campo);
            return campo;
        }

        /// <summary>Cantidad o importe con NumericUpDown (regla 8).</summary>
        protected CampoNumero AgregarNumero(Panel destino, string etiqueta, int columna, int fila,
                                            int decimales, decimal minimo, decimal maximo, int columnas = 1)
        {
            var campo = Colocar(new CampoNumero(), destino, etiqueta, columna, fila, columnas, null);
            campo.Numero.DecimalPlaces = decimales;
            campo.Numero.Minimum = minimo;
            campo.Numero.Maximum = maximo;
            campo.Numero.ValueChanged += (_, _) => QuitarError(campo);
            return campo;
        }

        /// <summary>Fecha (o fecha y hora) con DateTimePicker (regla 8).</summary>
        protected CampoFecha AgregarFecha(Panel destino, string etiqueta, int columna, int fila, bool conHora = false, int columnas = 1)
        {
            var campo = Colocar(new CampoFecha { ConHora = conHora }, destino, etiqueta, columna, fila, columnas, null);
            campo.Selector.ValueChanged += (_, _) => QuitarError(campo);
            return campo;
        }

        private T Colocar<T>(T campo, Panel destino, string etiqueta, int columna, int fila, int columnas, Func<bool>? vacio)
            where T : CampoMarco
        {
            var celda = Celda(columna, fila, columnas);
            bool obligatorio = vacio != null;
            var lbl = new Label { Text = obligatorio ? etiqueta + " *" : etiqueta, AutoSize = true, ForeColor = Tema.Gris, Location = new Point(celda.X - 2, celda.Y) };
            var error = new Label { AutoSize = true, ForeColor = Tema.Error, Font = Tema.Pequeno, Location = new Point(celda.X - 2, celda.Y + 68) };
            campo.Location = new Point(celda.X, celda.Y + 22);
            campo.Size = new Size(celda.Width, 44);
            campo.AccessibleName = etiqueta;
            campo.Editor.AccessibleName = etiqueta;

            destino.Controls.AddRange(new Control[] { lbl, campo, error });
            errores[campo] = error;
            if (obligatorio) obligatorios.Add((campo, vacio!));
            return campo;
        }

        /// <summary>
        /// Registra un campo que no creó AgregarCampo/Lista/Numero (p. ej. dentro de un EditorDetalle)
        /// para que MarcarError funcione con él y bloquee el guardado.
        /// </summary>
        protected void RegistrarCampo(CampoMarco campo, Label error) => errores[campo] = error;

        protected void MarcarError(CampoMarco campo, string mensaje)
        {
            campo.Invalido = true;
            errores[campo].Text = mensaje;
        }

        private void QuitarError(CampoMarco campo)
        {
            campo.Invalido = false;
            errores[campo].Text = "";
        }

        /// <summary>Solo consulta: oculta Guardar, "Cancelar" pasa a "Cerrar" y los campos no se editan.</summary>
        protected void SoloLectura()
        {
            BtnGuardar.Visible = false;
            BtnCancelar.Text = "Cerrar";
            AcceptButton = null;
            foreach (var c in errores.Keys) c.Enabled = false;
        }

        /// <summary>Alto de la ventana para el número de filas de campos de la pestaña más alta.</summary>
        protected void Dimensionar(int filasCampos, int altoExtra = 0)
        {
            int ancho = Margen * 2 + AnchoColumna * 2 + SeparacionColumnas;
            int alto = AltoEncabezado + (pestanas.Count > 1 ? AltoPestanas : 0) + 16 + filasCampos * AltoFilaCampo + altoExtra + AltoPie;
            ClientSize = new Size(ancho, alto);
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;

            BtnGuardar.Enabled = false;
            try
            {
                await CargarAsync();
                BtnGuardar.Enabled = true;
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                DialogResult = DialogResult.Cancel;
            }
        }

        private async void BtnGuardar_Click(object sender, EventArgs e)
        {
            if (!BtnGuardar.Enabled) return;

            foreach (var c in errores.Keys) QuitarError(c);
            foreach (var (campo, vacio) in obligatorios.Where(o => o.vacio()))
                MarcarError(campo, campo is CampoLista ? "Elige una opción." : "Este campo es obligatorio.");
            Validar();

            var primero = errores.Keys.FirstOrDefault(c => c.Invalido);
            if (primero != null)
            {
                int pestana = pestanas.FindIndex(p => p.panel.Contains(primero));
                if (pestana >= 0) MostrarPestana(pestana);
                primero.Editor.Focus();
                return;
            }

            if (!Confirmar()) return;

            BtnGuardar.Enabled = BtnCancelar.Enabled = false;
            string texto = BtnGuardar.Text;
            BtnGuardar.Text = "Guardando…";
            try
            {
                IdGuardado = await GuardarAsync();
                DialogResult = DialogResult.OK;
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            finally
            {
                BtnGuardar.Text = texto;
                BtnGuardar.Enabled = BtnCancelar.Enabled = true;
            }
        }

        private void ConstruirVentana()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = false;
            ShowIcon = false;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            AutoScaleMode = AutoScaleMode.Dpi;
            VentanaOscura.Aplicar(this);

            lblTitulo.Text = Text;
            lblTitulo.Font = Tema.Encabezado;
            lblTitulo.AutoSize = true;
            lblTitulo.Location = new Point(Margen - 2, 20);
            var encabezado = new Panel { Dock = DockStyle.Top, Height = AltoEncabezado };
            encabezado.Controls.Add(lblTitulo);

            barraPestanas.Dock = DockStyle.Top;
            barraPestanas.Height = AltoPestanas;
            barraPestanas.Padding = new Padding(Margen, 4, Margen, 0);
            barraPestanas.Visible = false;

            contenido.Dock = DockStyle.Fill;

            BtnGuardar.Text = "Guardar";
            BtnGuardar.Size = new Size(140, 44);
            BtnGuardar.Click += BtnGuardar_Click;
            BtnCancelar.Text = "Cancelar";
            BtnCancelar.Variante = VarianteBoton.Blanco;
            BtnCancelar.Size = new Size(120, 44);
            BtnCancelar.DialogResult = DialogResult.Cancel;
            var pie = new FlowLayoutPanel
            {
                Dock = DockStyle.Bottom,
                Height = AltoPie,
                FlowDirection = FlowDirection.RightToLeft,
                Padding = new Padding(Margen, 16, Margen - 8, 16),
            };
            BtnGuardar.Margin = BtnCancelar.Margin = new Padding(8, 0, 0, 0);
            pie.Controls.Add(BtnGuardar);
            pie.Controls.Add(BtnCancelar);

            AcceptButton = BtnGuardar;
            CancelButton = BtnCancelar;

            Controls.Add(contenido);
            Controls.Add(barraPestanas);
            Controls.Add(encabezado);
            Controls.Add(pie);
        }
    }
}
