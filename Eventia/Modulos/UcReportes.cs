using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>
    /// Sección Reportes: una pestaña por reporte con filtros, tabla y exportar a CSV.
    /// Ventas solo ve "Más rentados" y "Clientes" (CLAUDE.md › tabla de secciones: Reportes "limitado").
    /// </summary>
    public class UcReportes : UcPestanas
    {
        public UcReportes() : base("Reportes")
        {
            bool completo = Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador");
            var hoy = DateTime.Today;

            if (completo)
                AgregarPestana("Ingresos", () =>
                {
                    var r = new UcReporte("Ingresos por mes y método de pago. Los depósitos van aparte porque se devuelven.", "ingresos");
                    var desde = r.AgregarFecha("Del", new DateTime(hoy.Year, 1, 1));
                    var hasta = r.AgregarFecha("al", hoy);
                    r.Consulta = () => ReporteRepositorio.IngresosAsync(Valor(desde), Valor(hasta));
                    return r;
                });

            AgregarPestana("Más rentados", () =>
            {
                var r = new UcReporte("Los 10 artículos o paquetes que más se rentan (reservaciones no canceladas).", "mas_rentados");
                var tipo = r.AgregarOpciones("Mostrar", ("Artículos y paquetes", null), ("Solo artículos", "Artículo"), ("Solo paquetes", "Paquete"));
                r.Consulta = () => ReporteRepositorio.MasRentadosAsync(tipo.Valor as string);
                return r;
            });

            if (completo)
                AgregarPestana("Demanda", () =>
                {
                    var r = new UcReporte("Fechas con más reservaciones y artículos que se quedan sin existencias (hasta 92 días).", "demanda");
                    var vista = r.AgregarOpciones("Ver", ("Fechas con más demanda", "fechas"), ("Artículos que se agotan", "agotados"));
                    var desde = r.AgregarFecha("Del", hoy);
                    var hasta = r.AgregarFecha("al", hoy.AddDays(60));
                    r.Consulta = () => (vista.Valor as string) == "agotados"
                        ? ReporteRepositorio.ArticulosAgotadosAsync(Valor(desde), Valor(hasta))
                        : ReporteRepositorio.FechasDemandaAsync(Valor(desde), Valor(hasta));
                    return r;
                });

            if (completo)
                AgregarPestana("Pérdidas", () =>
                {
                    var r = new UcReporte("Piezas dañadas y faltantes por categoría, a costo de reposición, contra lo cobrado.", "perdidas");
                    var desde = r.AgregarFecha("Recolectadas del", new DateTime(hoy.Year, 1, 1));
                    var hasta = r.AgregarFecha("al", hoy);
                    r.Consulta = () => ReporteRepositorio.PerdidasAsync(Valor(desde), Valor(hasta));
                    return r;
                });

            AgregarPestana("Clientes", () =>
            {
                var r = new UcReporte("Clientes por lo que han gastado. VIP: $50,000 o 5 reservaciones; Frecuente: 2 o más.", "clientes");
                var clase = r.AgregarOpciones("Clasificación", ("Todas", null), ("VIP", "VIP"), ("Frecuente", "Frecuente"), ("Nuevo", "Nuevo"));
                r.Consulta = () => ReporteRepositorio.ClientesAsync(clase.Valor as string);
                r.ColumnaChip = "clasificacion"; // VIP en lima
                return r;
            });

            if (completo)
                AgregarPestana("Empleados", () =>
                {
                    var r = new UcReporte("Reservaciones que registró cada empleado, eventos en los que trabajó y pagos que cobró.", "actividad_empleados");
                    var desde = r.AgregarFecha("Del", new DateTime(hoy.Year, hoy.Month, 1));
                    var hasta = r.AgregarFecha("al", hoy);
                    r.Consulta = () => ReporteRepositorio.ActividadEmpleadosAsync(Valor(desde), Valor(hasta));
                    return r;
                });
        }

        // Sin palomita = sin límite.
        private static DateTime? Valor(DateTimePicker dtp) => dtp.Checked ? dtp.Value.Date : (DateTime?)null;
    }

    /// <summary>
    /// Un reporte: descripción, filtros (se agregan desde afuera), Generar, tabla y Exportar CSV.
    /// El formato de columnas es automático: dinero, cantidades, fechas y encabezados en español.
    /// </summary>
    public class UcReporte : UserControl
    {
        // Encabezados con acentos para las columnas que devuelven los SP de reportes.
        private static readonly Dictionary<string, string> Encabezados = new Dictionary<string, string>
        {
            ["mes"] = "Mes", ["metodo"] = "Método", ["pagos"] = "Pagos", ["ingresos"] = "Ingresos", ["reembolsos"] = "Reembolsos",
            ["neto"] = "Neto", ["depositos_recibidos"] = "Depósitos recibidos", ["depositos_devueltos"] = "Depósitos devueltos",
            ["tipo"] = "Tipo", ["nombre"] = "Nombre", ["reservaciones"] = "Reservaciones", ["piezas"] = "Piezas", ["ingreso"] = "Ingreso",
            ["fecha_evento"] = "Fecha", ["dia"] = "Día", ["invitados"] = "Invitados", ["importe"] = "Importe",
            ["sku"] = "SKU", ["articulo"] = "Artículo", ["categoria"] = "Categoría", ["operativas"] = "Operativas",
            ["dias_agotado"] = "Días agotado", ["primer_dia"] = "Primer día", ["menor_disponibilidad"] = "Menor disponibilidad",
            ["faltantes"] = "Faltantes", ["danadas"] = "Dañadas", ["valor_faltantes"] = "Valor faltantes", ["valor_danadas"] = "Valor dañadas",
            ["valor_total"] = "Pérdida total", ["cargos_cobrados"] = "Cobrado", ["cliente"] = "Cliente", ["telefono"] = "Teléfono",
            ["total_gastado"] = "Total gastado", ["ultimo_evento"] = "Último evento", ["clasificacion"] = "Clasificación",
            ["empleado"] = "Empleado", ["puesto"] = "Puesto", ["reservaciones_registradas"] = "Reservaciones registradas",
            ["importe_registrado"] = "Importe registrado", ["eventos_atendidos"] = "Eventos atendidos", ["pagos_cobrados"] = "Pagos cobrados",
        };

        private static readonly HashSet<string> ColumnasDinero = new HashSet<string>
        {
            "ingresos", "reembolsos", "neto", "depositos_recibidos", "depositos_devueltos", "ingreso", "importe",
            "valor_faltantes", "valor_danadas", "valor_total", "cargos_cobrados", "total_gastado", "importe_registrado",
        };

        private readonly string archivo;
        private readonly FlowLayoutPanel filtros = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = true, Padding = new Padding(0, 4, 0, 8) };
        private readonly BotonPill btnGenerar = new BotonPill { Text = "Generar", Size = new Size(120, 40) };
        private readonly BotonPill btnExportar = new BotonPill { Text = "Exportar CSV", Variante = VarianteBoton.Blanco, Size = new Size(140, 40) };
        private readonly DataGridView grid = new DataGridView();
        private readonly Label lblResumen = new Label { AutoSize = true, ForeColor = Tema.Gris, Margin = new Padding(12, 12, 0, 0) };

        public UcReporte() : this("Reporte", "reporte") { }

        /// <param name="archivo">Base del nombre sugerido al exportar (sin fecha ni extensión).</param>
        public UcReporte(string descripcion, string archivo)
        {
            this.archivo = archivo;
            BackColor = Tema.Pergamino;
            Font = Tema.Texto;

            var lblDescripcion = new Label { Text = descripcion, Dock = DockStyle.Top, AutoSize = true, ForeColor = Tema.Gris, Padding = new Padding(0, 0, 0, 8) };
            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.DefaultCellStyle.Padding = grid.ColumnHeadersDefaultCellStyle.Padding = new Padding(8, 0, 8, 0);
            grid.CellPainting += PintarChip;
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(grid);

            var acciones = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 56, Padding = new Padding(0, 12, 0, 0) };
            btnGenerar.Margin = Padding.Empty;
            btnExportar.Margin = new Padding(8, 0, 0, 0);
            acciones.Controls.AddRange(new Control[] { btnGenerar, btnExportar, lblResumen });

            Controls.Add(tarjeta);
            Controls.Add(acciones);
            Controls.Add(filtros);
            Controls.Add(lblDescripcion);

            btnGenerar.Click += async (_, _) => await GenerarAsync();
            btnExportar.Click += (_, _) => Exportar();
        }

        /// <summary>Consulta que devuelve la tabla del reporte con los filtros actuales.</summary>
        public Func<Task<DataTable>>? Consulta { get; set; }

        /// <summary>Columna que se dibuja como ChipEstado (lima si dice "VIP" o "Confirmada").</summary>
        public string? ColumnaChip { get; set; }

        /// <summary>Fecha con palomita: sin palomita el filtro no aplica.</summary>
        public DateTimePicker AgregarFecha(string etiqueta, DateTime valor)
        {
            var dtp = new DateTimePicker
            {
                Format = DateTimePickerFormat.Custom, CustomFormat = "dd/MM/yyyy", ShowCheckBox = true, Checked = true,
                Value = valor, Width = 140, Margin = new Padding(0, 10, 16, 0), AccessibleName = etiqueta,
            };
            filtros.Controls.Add(new Label { Text = etiqueta, AutoSize = true, Margin = new Padding(0, 14, 6, 0) });
            filtros.Controls.Add(dtp);
            return dtp;
        }

        /// <summary>Lista de opciones (texto, valor); valor null = sin filtro. La primera queda elegida.</summary>
        public CampoLista AgregarOpciones(string etiqueta, params (string texto, object? valor)[] opciones)
        {
            var lista = new CampoLista { Size = new Size(230, 44), Margin = new Padding(0, 0, 16, 0), AccessibleName = etiqueta };
            lista.Lista.AccessibleName = etiqueta;
            lista.Tag = opciones;
            filtros.Controls.Add(new Label { Text = etiqueta, AutoSize = true, Margin = new Padding(0, 14, 6, 0) });
            filtros.Controls.Add(lista);
            return lista;
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            // Las listas se llenan aquí: un ComboBox necesita estar en un formulario para tener elementos.
            foreach (Control c in filtros.Controls)
            {
                if (!(c is CampoLista lista) || !(lista.Tag is (string texto, object? valor)[] opciones)) continue;
                var tabla = new DataTable();
                tabla.Columns.Add("texto");
                tabla.Columns.Add("valor");
                foreach (var (texto, valor) in opciones) tabla.Rows.Add(texto, valor ?? DBNull.Value);
                lista.Cargar(tabla, "texto", "valor");
                lista.Lista.SelectedIndex = 0;
            }
            await GenerarAsync();
        }

        private async Task GenerarAsync()
        {
            if (Consulta == null) return;
            btnGenerar.Enabled = btnExportar.Enabled = false; // regla 10
            btnGenerar.Text = "Generando…";
            try
            {
                var datos = await Consulta();
                if (IsDisposed) return;
                grid.DataSource = null;
                grid.Columns.Clear();
                grid.DataSource = datos;
                Formatear();
                lblResumen.Text = datos.Rows.Count == 0 ? "Sin datos con esos filtros." : $"{datos.Rows.Count} filas · generado {DateTime.Now:dd/MM/yyyy HH:mm}";
            }
            catch (Exception ex)
            {
                if (!IsDisposed) MessageBox.Show(FindForm(), ErrorSql.Mensaje(ex), "Reportes", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            finally
            {
                if (!IsDisposed)
                {
                    btnGenerar.Text = "Generar";
                    btnGenerar.Enabled = true;
                    btnExportar.Enabled = grid.Rows.Count > 0;
                }
            }
        }

        private void Formatear()
        {
            foreach (DataGridViewColumn c in grid.Columns)
            {
                c.HeaderText = Encabezados.TryGetValue(c.Name, out var titulo) ? titulo : c.Name;
                if (ColumnasDinero.Contains(c.Name)) EstiloGrid.Dinero(c, c.HeaderText);
                else if (c.ValueType == typeof(int) || c.ValueType == typeof(long)) EstiloGrid.Cantidad(c, c.HeaderText);
                else if (c.ValueType == typeof(DateTime))
                {
                    c.DefaultCellStyle.Format = c.Name == "mes" ? "MMMM yyyy" : "dd/MM/yyyy";
                    c.AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
                }
            }
        }

        private void PintarChip(object sender, DataGridViewCellPaintingEventArgs e)
        {
            if (ColumnaChip == null || e.RowIndex < 0 || grid.Columns[e.ColumnIndex].Name != ColumnaChip || !(e.Value is string texto)) return;
            e.PaintBackground(e.CellBounds, true);
            var area = new Rectangle(e.CellBounds.X + 8, e.CellBounds.Y, e.CellBounds.Width - 12, e.CellBounds.Height);
            ChipEstado.Dibujar(e.Graphics, area, texto, texto == "VIP" ? EstiloChip.Lima : EstiloChip.Gris, Tema.Pequeno, ajustarAlTexto: true);
            e.Handled = true;
        }

        private void Exportar()
        {
            using (var dlg = new SaveFileDialog
            {
                Filter = "Archivo CSV (*.csv)|*.csv",
                FileName = $"{archivo}_{DateTime.Today:yyyy-MM-dd}.csv",
                Title = "Exportar reporte",
            })
            {
                if (dlg.ShowDialog(FindForm()) != DialogResult.OK) return;
                try
                {
                    Csv.Escribir(grid, dlg.FileName);
                    MessageBox.Show(FindForm(), "Reporte exportado.", "Reportes", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
                catch (Exception ex) when (ex is System.IO.IOException || ex is UnauthorizedAccessException)
                {
                    MessageBox.Show(FindForm(), "No se pudo guardar el archivo: " + ex.Message, "Reportes", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
            }
        }
    }
}
