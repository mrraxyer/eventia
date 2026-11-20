using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Pantalla de lista que repiten todos los catálogos y maestros (CLAUDE.md › Patrón de catálogos):
    /// título, buscador con retraso, "Mostrar inactivos", tabla y botones Nuevo / Editar / Desactivar-Activar.
    /// La subclase solo dice de dónde salen los datos, qué editor abre y cómo se ven las columnas.
    /// </summary>
    public abstract class UcCatalogo : UserControl
    {
        private const int RetrasoBusquedaMs = 350;

        private readonly Label lblTitulo = new Label();
        private readonly CampoTexto txtBuscar = new CampoTexto();
        private readonly CheckBox chkInactivos = new CheckBox();
        private readonly BotonPill btnNuevo = new BotonPill();
        private readonly BotonPill btnEditar = new BotonPill();
        private readonly BotonPill btnActivo = new BotonPill();
        private readonly Timer temporizador = new Timer { Interval = RetrasoBusquedaMs };
        protected readonly DataGridView Grid = new DataGridView();
        private readonly TableLayoutPanel encabezado = new TableLayoutPanel();
        private readonly FlowLayoutPanel filtros = new FlowLayoutPanel();
        private readonly List<BotonPill> botonesExtra = new List<BotonPill>();
        private bool soloLectura;

        private int version; // descarta resultados de búsquedas viejas que lleguen tarde
        private bool ocupado;

        protected UcCatalogo(string titulo, string entidad)
        {
            Entidad = entidad;
            ConstruirPantalla(titulo);

            temporizador.Tick += async (_, _) => { temporizador.Stop(); await RecargarAsync(); };
            txtBuscar.TextChanged += (_, _) => { temporizador.Stop(); temporizador.Start(); };
            chkInactivos.CheckedChanged += async (_, _) => await RecargarAsync();
            // CurrentRow se asigna después de enlazar los datos; SelectionChanged llega antes y no basta.
            EstiloGrid.AlCambiarFila(Grid, ActualizarBotones);
            Grid.CellDoubleClick += async (_, e) => { if (e.RowIndex >= 0 && !soloLectura) await EditarAsync(); };
            Grid.KeyDown += async (_, e) =>
            {
                if (e.KeyCode != Keys.Enter || soloLectura) return;
                e.Handled = true;
                await EditarAsync();
            };
            Grid.CellFormatting += (_, e) =>
            {
                if (e.RowIndex >= 0 && Grid.Rows[e.RowIndex].DataBoundItem is DataRowView f && !(bool)f["activo"])
                    e.CellStyle.ForeColor = Tema.Gris; // inactivos atenuados
                if (e.RowIndex >= 0 && Grid.Rows[e.RowIndex].DataBoundItem is DataRowView fila)
                    FormatearCelda(fila, e);
            };
            btnNuevo.Click += async (_, _) => await AbrirEditorAsync(null);
            btnEditar.Click += async (_, _) => await EditarAsync();
            btnActivo.Click += async (_, _) => await CambiarActivoAsync();
        }

        /// <summary>Objeto de la frase de confirmación, con artículo: "al cliente", "el artículo".</summary>
        protected string Entidad { get; }

        /// <summary>Columna con la llave primaria; se oculta en la tabla.</summary>
        protected abstract string ColumnaId { get; }

        /// <summary>Columna con el nombre que se muestra al confirmar una baja.</summary>
        protected abstract string ColumnaNombre { get; }

        protected abstract Task<DataTable> ListarAsync(string filtro, bool soloActivos);

        /// <summary>Diálogo de edición; id null = alta.</summary>
        protected abstract FrmEditarBase CrearEditor(int? id);

        protected abstract Task CambiarActivoAsync(int id, bool activo);

        /// <summary>Encabezados, formatos y anchos. Las columnas id y activo ya vienen ocultas.</summary>
        protected virtual void ConfigurarColumnas() { }

        /// <summary>Resaltar celdas según los datos de la fila (p. ej. poca disponibilidad).</summary>
        protected virtual void FormatearCelda(DataRowView fila, DataGridViewCellFormattingEventArgs e) { }

        /// <summary>Solo consulta (p. ej. Ventas en Inventario): oculta Nuevo, Editar, Desactivar y los botones extra.</summary>
        public bool SoloLectura
        {
            get => soloLectura;
            set
            {
                soloLectura = value;
                foreach (var b in new[] { btnNuevo, btnEditar, btnActivo }.Concat(botonesExtra)) b.Visible = !value;
                encabezado.Visible = !value || lblTitulo.Visible; // sin título ni botones, la fila sobra
            }
        }

        /// <summary>Control extra en la barra de filtros, a la derecha de "Mostrar inactivos" (baja de línea si no cabe).</summary>
        protected void AgregarFiltro(Control control)
        {
            control.Margin = new Padding(0, 6, 16, 6);
            filtros.Controls.Add(control);
        }

        /// <summary>
        /// Botón extra en el encabezado que actúa sobre la fila elegida. Corre con los botones bloqueados,
        /// muestra errores de SQL y recarga al terminar.
        /// </summary>
        protected BotonPill AgregarBoton(string texto, Func<DataRowView, Task> accion, int ancho = 150)
        {
            var boton = new BotonPill { Text = texto, Variante = VarianteBoton.Blanco, Size = new Size(ancho, 40), Margin = new Padding(8, 0, 0, 0) };
            boton.Click += async (_, _) =>
            {
                if (!(FilaActual is DataRowView f) || ocupado) return;
                Ocupado(true);
                try
                {
                    await accion(f);
                    await RecargarAsync();
                }
                catch (Exception ex)
                {
                    Avisar(ErrorSql.Mensaje(ex));
                }
                finally
                {
                    if (!IsDisposed) Ocupado(false);
                }
            };
            encabezado.ColumnCount++;
            encabezado.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            encabezado.Controls.Add(boton, encabezado.ColumnCount - 1, 0);
            botonesExtra.Add(boton);
            boton.Visible = !soloLectura;
            return boton;
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            await RecargarAsync();
            txtBuscar.CajaTexto.Focus();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) temporizador.Dispose();
            base.Dispose(disposing);
        }

        protected DataRowView? FilaActual => Grid.CurrentRow?.DataBoundItem as DataRowView;

        /// <summary>Vuelve a consultar conservando la fila seleccionada (o seleccionando idSeleccionar).</summary>
        protected async Task RecargarAsync(int? idSeleccionar = null)
        {
            int miVersion = ++version;
            idSeleccionar ??= FilaActual?[ColumnaId] as int?;
            DataTable datos;
            try
            {
                datos = await ListarAsync(txtBuscar.Text.Trim(), !chkInactivos.Checked);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && miVersion == version) Avisar(ErrorSql.Mensaje(ex));
                return;
            }
            if (IsDisposed || miVersion != version) return;

            bool primeraVez = Grid.DataSource == null;
            Grid.DataSource = datos;
            if (primeraVez)
            {
                Grid.Columns[ColumnaId].Visible = false;
                Grid.Columns["activo"].Visible = false;
                ConfigurarColumnas();
            }
            Seleccionar(idSeleccionar);
            ActualizarBotones();
        }

        private void Seleccionar(int? id)
        {
            // Sin esto CurrentCell queda null al primer enlace y los botones de fila salen desactivados.
            if (Grid.CurrentCell == null && Grid.Rows.Count > 0) Grid.CurrentCell = Grid.Rows[0].Cells[ColumnaNombre];
            if (id == null) return;
            foreach (DataGridViewRow fila in Grid.Rows)
            {
                if (fila.DataBoundItem is DataRowView f && (int)f[ColumnaId] == id)
                {
                    Grid.CurrentCell = fila.Cells[ColumnaNombre];
                    return;
                }
            }
        }

        private async Task EditarAsync()
        {
            if (FilaActual is DataRowView f && !ocupado) await AbrirEditorAsync((int)f[ColumnaId]);
        }

        private async Task AbrirEditorAsync(int? id)
        {
            using (var editor = CrearEditor(id))
            {
                if (editor.ShowDialog(FindForm()) != DialogResult.OK) return;
                await RecargarAsync(editor.IdGuardado); // regla 11: recargar después de guardar
            }
        }

        private async Task CambiarActivoAsync()
        {
            if (!(FilaActual is DataRowView f) || ocupado) return;
            int id = (int)f[ColumnaId];
            bool activar = !(bool)f["activo"];
            string nombre = f[ColumnaNombre].ToString();

            if (!activar && MessageBox.Show(FindForm(),
                    $"¿Desactivar {Entidad} \"{nombre}\"?\nYa no aparecerá en las listas, pero su historial se conserva.",
                    "Confirmar baja", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
                return;

            Ocupado(true);
            try
            {
                await CambiarActivoAsync(id, activar);
                await RecargarAsync(id);
            }
            catch (Exception ex)
            {
                Avisar(ErrorSql.Mensaje(ex));
            }
            finally
            {
                if (!IsDisposed) Ocupado(false);
            }
        }

        private void Ocupado(bool valor)
        {
            ocupado = valor;
            btnNuevo.Enabled = !valor;
            ActualizarBotones();
        }

        private void ActualizarBotones()
        {
            var f = FilaActual;
            btnEditar.Enabled = btnActivo.Enabled = f != null && !ocupado;
            foreach (var b in botonesExtra) b.Enabled = f != null && !ocupado;
            btnActivo.Text = f != null && !(bool)f["activo"] ? "Activar" : "Desactivar";
        }

        protected void Avisar(string mensaje) =>
            MessageBox.Show(FindForm(), mensaje, lblTitulo.Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);

        private void ConstruirPantalla(string titulo)
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;
            Padding = new Padding(20);

            // Encabezado: título a la izquierda, botones a la derecha.
            lblTitulo.Text = titulo;
            lblTitulo.Visible = titulo.Length > 0; // dentro de pestañas el título lo pone el contenedor
            lblTitulo.Font = Tema.Encabezado;
            lblTitulo.AutoSize = true;
            lblTitulo.Anchor = AnchorStyles.Left;
            btnNuevo.Text = "Nuevo";
            btnEditar.Text = "Editar";
            btnEditar.Variante = btnActivo.Variante = VarianteBoton.Blanco;
            btnActivo.Text = "Desactivar";
            foreach (var b in new[] { btnNuevo, btnEditar, btnActivo })
            {
                b.Size = new Size(124, 40);
                b.Margin = new Padding(8, 0, 0, 0);
            }
            encabezado.Dock = DockStyle.Top;
            encabezado.Height = 56;
            encabezado.ColumnCount = 4;
            encabezado.RowCount = 1;
            encabezado.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            for (int i = 0; i < 3; i++) encabezado.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            encabezado.Controls.Add(lblTitulo, 0, 0);
            encabezado.Controls.Add(btnNuevo, 1, 0);
            encabezado.Controls.Add(btnEditar, 2, 0);
            encabezado.Controls.Add(btnActivo, 3, 0);

            // Filtros.
            txtBuscar.Placeholder = "Buscar…";
            txtBuscar.Icono = Recursos.Imagen("buscar.png");
            txtBuscar.AccessibleName = "Buscar";
            txtBuscar.Size = new Size(320, 44);
            txtBuscar.Margin = new Padding(0, 0, 16, 8);
            chkInactivos.Text = "Mostrar inactivos";
            chkInactivos.AutoSize = true;
            chkInactivos.Margin = new Padding(0, 12, 16, 8);
            filtros.Dock = DockStyle.Top;
            filtros.AutoSize = true;
            filtros.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            filtros.WrapContents = true;
            filtros.Padding = new Padding(0, 4, 0, 8);
            filtros.Controls.Add(txtBuscar);
            filtros.Controls.Add(chkInactivos);

            // Tabla dentro de una tarjeta blanca.
            EstiloGrid.Aplicar(Grid);
            Grid.Dock = DockStyle.Fill;
            Grid.ReadOnly = true;
            Grid.AllowUserToAddRows = false;
            Grid.AllowUserToDeleteRows = false;
            Grid.MultiSelect = false;
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(Grid);

            Controls.Add(tarjeta);
            Controls.Add(filtros);
            Controls.Add(encabezado);
        }
    }
}
