using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;
using Eventia.Utils;

namespace Eventia.Controls
{
    /// <summary>
    /// Captura de renglones (contenido de un paquete, detalle de compra, artículos/paquetes/servicios de una
    /// reservación): lista + cantidad (+ precio si es editable), botón Agregar, tabla y botón Quitar.
    /// Lineas: id_articulo (llave del renglón, sea artículo, paquete o servicio), articulo (texto), cantidad,
    /// precio, importe (calculado) y disponibles (si el catálogo lo trae; un renglón que pide más se pinta en rojo).
    /// </summary>
    public class EditorDetalle : Panel
    {
        private const int AltoEntrada = 44, AnchoCantidad = 110, AnchoPrecio = 140, AnchoBoton = 110, Separacion = 10;

        private readonly bool precioEditable;
        private readonly string encabezadoItem, encabezadoPrecio;
        private readonly Label lblArticulo = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private readonly Label lblCantidad = new Label { Text = "Cantidad", AutoSize = true, ForeColor = Tema.Gris };
        private readonly Label lblPrecio = new Label { AutoSize = true, ForeColor = Tema.Gris };
        private readonly BotonPill btnAgregar = new BotonPill { Text = "Agregar", Variante = VarianteBoton.Lima };
        private readonly BotonPill btnQuitar = new BotonPill { Text = "Quitar", Variante = VarianteBoton.Blanco };
        private readonly DataGridView grid = new DataGridView();
        private readonly PanelRedondeado tarjeta = new PanelRedondeado { Radio = 18, Padding = new Padding(10, 4, 10, 10) };
        private DataTable? catalogo;
        private string columnaId = "id_articulo", columnaPrecio = "", columnaDisponibles = "";

        public EditorDetalle() : this("Precio", false) { }

        /// <param name="encabezadoItem">"Artículo", "Paquete", "Servicio": etiqueta de la lista y de la columna.</param>
        /// <param name="decimalesCantidad">0 = piezas enteras; 2 = horas o personas (servicios).</param>
        public EditorDetalle(string encabezadoPrecio, bool precioEditable, string encabezadoItem = "Artículo", int decimalesCantidad = 0)
        {
            this.precioEditable = precioEditable;
            this.encabezadoItem = encabezadoItem;
            this.encabezadoPrecio = encabezadoPrecio;
            lblArticulo.Text = encabezadoItem;
            lblPrecio.Text = encabezadoPrecio + " ($)";

            Lineas.Columns.Add("id_articulo", typeof(int));
            Lineas.Columns.Add("articulo", typeof(string));
            Lineas.Columns.Add("cantidad", decimalesCantidad > 0 ? typeof(decimal) : typeof(int));
            Lineas.Columns.Add("precio", typeof(decimal));
            Lineas.Columns.Add("importe", typeof(decimal), "cantidad * precio");
            Lineas.Columns.Add("disponibles", typeof(int));
            Lineas.PrimaryKey = new[] { Lineas.Columns["id_articulo"] };

            Cantidad.Numero.DecimalPlaces = decimalesCantidad;
            Cantidad.Numero.Minimum = decimalesCantidad > 0 ? 0.5m : 1;
            Cantidad.Numero.Increment = 1;
            Cantidad.Numero.Maximum = 100000;
            Cantidad.Valor = 1;
            Precio.Numero.DecimalPlaces = 2;
            Precio.Numero.Maximum = 999999;
            Articulo.AccessibleName = Articulo.Lista.AccessibleName = encabezadoItem;
            Cantidad.Numero.AccessibleName = "Cantidad";
            Precio.Numero.AccessibleName = encabezadoPrecio;
            Precio.Visible = lblPrecio.Visible = precioEditable;
            ErrorArticulo.ForeColor = Tema.Error;
            ErrorArticulo.Font = Tema.Pequeno;
            ErrorArticulo.AutoSize = true;

            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.MultiSelect = false;
            grid.DefaultCellStyle.Padding = grid.ColumnHeadersDefaultCellStyle.Padding = new Padding(6, 0, 6, 0);
            grid.DataSource = Lineas;
            grid.DataBindingComplete += (_, _) => ConfigurarColumnas();
            grid.CellFormatting += (_, e) =>
            {
                if (e.RowIndex >= 0 && grid.Rows[e.RowIndex].DataBoundItem is DataRowView f && Excede(f.Row))
                {
                    e.CellStyle.ForeColor = e.CellStyle.SelectionForeColor = Tema.Error;
                    e.CellStyle.Font = Tema.TextoMedio;
                }
            };
            tarjeta.Controls.Add(grid);

            Articulo.Lista.SelectedIndexChanged += (_, _) => SugerirPrecio();
            btnAgregar.Click += (_, _) => Agregar();
            btnQuitar.Click += (_, _) => Quitar();
            grid.KeyDown += (_, e) => { if (e.KeyCode == Keys.Delete) Quitar(); };
            Lineas.RowChanged += (_, _) => Cambio?.Invoke(this, EventArgs.Empty);
            Lineas.RowDeleted += (_, _) => Cambio?.Invoke(this, EventArgs.Empty);

            Controls.AddRange(new Control[] { lblArticulo, lblCantidad, lblPrecio, Articulo, Cantidad, Precio, btnAgregar, ErrorArticulo, tarjeta, btnQuitar });
        }

        public CampoLista Articulo { get; } = new CampoLista();
        public CampoNumero Cantidad { get; } = new CampoNumero();
        public CampoNumero Precio { get; } = new CampoNumero();

        /// <summary>Mensaje de error bajo la lista (lo usa FrmEditarBase.RegistrarCampo).</summary>
        public Label ErrorArticulo { get; } = new Label();

        public DataTable Lineas { get; } = new DataTable();

        public decimal Total => Lineas.Rows.Cast<DataRow>().Sum(f => (decimal)f["importe"]);

        /// <summary>
        /// Piezas de cada id que ya ocupan otros renglones fuera de este editor (p. ej. artículos dentro de los
        /// paquetes elegidos). Se suman a la cantidad al comparar contra disponibles.
        /// </summary>
        public IDictionary<int, decimal> UsoExterno { get; set; } = new Dictionary<int, decimal>();

        /// <summary>
        /// false: la columna Disponibles solo informa (p. ej. personal libre para un servicio que se cobra por hora)
        /// y no se compara contra la cantidad.
        /// </summary>
        public bool CompararDisponibles { get; set; } = true;

        /// <summary>true si algún renglón pide más de lo disponible (se pinta en rojo).</summary>
        public bool HayExcedidos => Lineas.Rows.Cast<DataRow>().Any(Excede);

        /// <summary>Se dispara al agregar, quitar o cambiar renglones.</summary>
        public event EventHandler? Cambio;

        /// <summary>
        /// Elegibles: columnaId, columnaTexto, columnaPrecio (precio sugerido o fijo) y, si se da, columnaDisponibles.
        /// Si ya hay renglones, actualiza su disponibilidad (p. ej. al cambiar las fechas).
        /// </summary>
        public void CargarCatalogo(DataTable datos, string columnaTexto, string columnaPrecio,
                                   string columnaId = "id_articulo", string? columnaDisponibles = null)
        {
            catalogo = datos;
            this.columnaId = columnaId;
            this.columnaPrecio = columnaPrecio;
            this.columnaDisponibles = columnaDisponibles ?? "";
            object? elegido = Articulo.Valor;
            Articulo.Cargar(datos, columnaTexto, columnaId);
            Articulo.Valor = elegido; // conserva la selección si sigue en la lista

            foreach (DataRow linea in Lineas.Rows)
                linea["disponibles"] = DisponiblesDe((int)linea["id_articulo"]) ?? (object)DBNull.Value;
            Lineas.AcceptChanges();
            if (grid.Columns.Contains("disponibles")) grid.Columns["disponibles"].Visible = this.columnaDisponibles.Length > 0;
            Revisar();
        }

        /// <summary>Renglones guardados: id_articulo, articulo, cantidad y una columna de precio.</summary>
        public void CargarLineas(DataTable filas, string columnaPrecio)
        {
            Lineas.Clear();
            foreach (DataRow f in filas.Rows)
                Lineas.Rows.Add(f["id_articulo"], f["articulo"], f["cantidad"], f[columnaPrecio]);
        }

        /// <summary>Tabla lista para un tipo tabla: (id, cantidad) o (id, cantidad, costo_unitario).</summary>
        public DataTable ParaTipoTabla(bool conPrecio)
        {
            var t = new DataTable();
            t.Columns.Add("id", typeof(int));
            t.Columns.Add("cantidad", Lineas.Columns["cantidad"].DataType);
            if (conPrecio) t.Columns.Add("costo_unitario", typeof(decimal));
            foreach (DataRow f in Lineas.Rows)
                t.Rows.Add(conPrecio ? new[] { f["id_articulo"], f["cantidad"], f["precio"] } : new[] { f["id_articulo"], f["cantidad"] });
            return t;
        }

        /// <summary>Vuelve a pintar los renglones (tras cambiar UsoExterno).</summary>
        public void Revisar() => grid.Invalidate();

        /// <summary>Solo consulta: oculta la captura y el botón Quitar.</summary>
        public void SoloLectura()
        {
            foreach (var c in new Control[] { lblArticulo, lblCantidad, lblPrecio, Articulo, Cantidad, Precio, btnAgregar, ErrorArticulo, btnQuitar })
                c.Visible = false;
            tarjeta.Bounds = ClientRectangle;
            tarjeta.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
        }

        private bool Excede(DataRow f)
        {
            if (!CompararDisponibles || f.RowState == DataRowState.Deleted || f["disponibles"] is DBNull) return false;
            UsoExterno.TryGetValue((int)f["id_articulo"], out decimal externo);
            return Convert.ToDecimal(f["cantidad"]) + externo > (int)f["disponibles"];
        }

        private DataRow? FilaCatalogo(int id) =>
            catalogo?.Rows.Cast<DataRow>().FirstOrDefault(f => (int)f[columnaId] == id);

        private int? DisponiblesDe(int id) =>
            columnaDisponibles.Length > 0 && FilaCatalogo(id) is DataRow f && !(f[columnaDisponibles] is DBNull)
                ? (int?)Convert.ToInt32(f[columnaDisponibles]) : null;

        private void SugerirPrecio()
        {
            if (!precioEditable || catalogo == null) return;
            Precio.Valor = Articulo.Valor is int id && FilaCatalogo(id) is DataRow f ? (decimal)f[columnaPrecio] : 0;
        }

        private void Agregar()
        {
            if (!(Articulo.Valor is int id) || !(FilaCatalogo(id) is DataRow fila))
            {
                Articulo.Invalido = true;
                ErrorArticulo.Text = "Elige " + (encabezadoItem == "Artículo" ? "un artículo." : "una opción.");
                Articulo.Editor.Focus();
                return;
            }
            decimal precio = precioEditable ? Precio.Valor : (decimal)fila[columnaPrecio];
            if (precio <= 0)
            {
                Precio.Invalido = true;
                ErrorArticulo.Text = encabezadoPrecio + ": debe ser mayor que cero.";
                Precio.Editor.Focus();
                return;
            }
            Articulo.Invalido = Precio.Invalido = false;
            ErrorArticulo.Text = "";

            var tipoCantidad = Lineas.Columns["cantidad"].DataType;
            var existente = Lineas.Rows.Find(id);
            if (existente != null)
            {
                // El mismo renglón dos veces se suma (la llave del tipo tabla no admite repetidos).
                existente["cantidad"] = Convert.ChangeType(Convert.ToDecimal(existente["cantidad"]) + Cantidad.Valor, tipoCantidad);
                existente["precio"] = precio;
            }
            else
            {
                // Por nombre: Rows.Add(...) asigna por posición y "importe" (calculada) va antes de "disponibles".
                var nueva = Lineas.NewRow();
                nueva["id_articulo"] = id;
                // Convención: el texto de la lista puede llevar datos extra después de "  ·  " (p. ej. "15 disp.");
                // el renglón guarda solo el nombre porque esos datos ya tienen su columna.
                nueva["articulo"] = Articulo.Lista.Text.Split(new[] { "  ·  " }, StringSplitOptions.None)[0];
                nueva["cantidad"] = Convert.ChangeType(Cantidad.Valor, tipoCantidad);
                nueva["precio"] = precio;
                nueva["disponibles"] = DisponiblesDe(id) ?? (object)DBNull.Value;
                Lineas.Rows.Add(nueva);
            }
            Lineas.AcceptChanges();
            Cantidad.Valor = 1;
            Articulo.Editor.Focus();
        }

        private void Quitar()
        {
            if (grid.CurrentRow?.DataBoundItem is DataRowView f) f.Row.Delete();
            Lineas.AcceptChanges();
        }

        private void ConfigurarColumnas()
        {
            if (grid.Columns.Count == 0 || !grid.Columns["id_articulo"].Visible) return;
            grid.Columns["id_articulo"].Visible = false;
            grid.Columns["articulo"].HeaderText = encabezadoItem;
            EstiloGrid.Cantidad(grid.Columns["cantidad"], "Cantidad");
            if (Lineas.Columns["cantidad"].DataType == typeof(decimal)) grid.Columns["cantidad"].DefaultCellStyle.Format = "0.##";
            EstiloGrid.Dinero(grid.Columns["precio"], encabezadoPrecio);
            EstiloGrid.Dinero(grid.Columns["importe"], "Importe");
            EstiloGrid.Cantidad(grid.Columns["disponibles"], "Disp.");
            grid.Columns["disponibles"].ToolTipText = "Disponibles en las fechas de entrega a recolección";
            grid.Columns["disponibles"].Visible = columnaDisponibles.Length > 0;
            foreach (DataGridViewColumn c in grid.Columns)
                c.AutoSizeMode = c.Name == "articulo" ? DataGridViewAutoSizeColumnMode.Fill : DataGridViewAutoSizeColumnMode.AllCells;
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            int ancho = ClientSize.Width;
            int derecha = ancho - AnchoBoton;
            btnAgregar.Bounds = new Rectangle(derecha, 22, AnchoBoton, AltoEntrada);
            if (precioEditable)
            {
                derecha -= Separacion + AnchoPrecio;
                Precio.Bounds = new Rectangle(derecha, 22, AnchoPrecio, AltoEntrada);
                lblPrecio.Location = new Point(derecha - 2, 0);
            }
            derecha -= Separacion + AnchoCantidad;
            Cantidad.Bounds = new Rectangle(derecha, 22, AnchoCantidad, AltoEntrada);
            lblCantidad.Location = new Point(derecha - 2, 0);
            Articulo.Bounds = new Rectangle(0, 22, Math.Max(0, derecha - Separacion), AltoEntrada);
            lblArticulo.Location = new Point(-2, 0);
            ErrorArticulo.Location = new Point(-2, 68);

            if (btnQuitar.Visible)
            {
                btnQuitar.Bounds = new Rectangle(0, ClientSize.Height - 40, 110, 40);
                tarjeta.Bounds = new Rectangle(0, 92, ancho, Math.Max(0, ClientSize.Height - 92 - 50));
            }
        }
    }
}
