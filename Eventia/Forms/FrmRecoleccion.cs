using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Conteo al recolectar: por artículo, buenas y dañadas con NumericUpDown; faltantes y cargo se calculan en vivo
    /// con la misma regla que usp_RegistrarRecoleccion: cargo = (faltantes + dañadas) × costo de reposición.
    /// </summary>
    public class FrmRecoleccion : FrmEditarBase
    {
        private readonly int idReservacion;
        // Alto automático dentro de un marco con scroll: con Dock = Fill la tabla repartía el sobrante entre filas.
        private readonly TableLayoutPanel tabla = new TableLayoutPanel { ColumnCount = 6, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, BackColor = Tema.Blanco };
        private readonly Label lblTotal = new Label { AutoSize = true, Font = Tema.Encabezado };
        private readonly CampoTexto txtObservaciones;
        private readonly List<(int id, int entregada, decimal costo, NumericUpDown buenas, NumericUpDown danadas, Label faltan, Label cargo)> filas =
            new List<(int, int, decimal, NumericUpDown, NumericUpDown, Label, Label)>();

        public FrmRecoleccion(int idReservacion, string folio, string detalle) : base("recolección", null, femenino: true)
        {
            this.idReservacion = idReservacion;
            Titulo = $"Recolectar {folio}";
            var datos = AgregarPestana("Conteo");
            datos.Controls.Add(new Label { Text = detalle, AutoSize = true, MaximumSize = new Size(Celda(0, 0, columnas: 2).Width, 0), ForeColor = Tema.Gris, Location = new Point(Celda(0, 0).X - 2, 8) });

            var celda = Celda(0, 0, columnas: 2, filas: 4);
            var marco = new PanelRedondeado { Radio = 18, Padding = new Padding(12), AutoScroll = true, Bounds = new Rectangle(celda.X, celda.Y + 36, celda.Width, celda.Height - 36) };
            tabla.Dock = DockStyle.Top;
            tabla.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            for (int i = 0; i < 5; i++) tabla.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, i < 3 ? 86 : 100));
            marco.Controls.Add(tabla);
            datos.Controls.Add(marco);

            txtObservaciones = AgregarCampo(datos, "Observaciones", 0, 4, maximo: 500);
            var pie = Celda(1, 4);
            lblTotal.Location = new Point(pie.X, pie.Y + 28);
            datos.Controls.Add(lblTotal);
            BtnGuardar.Text = "Registrar";
            Dimensionar(5);
        }

        protected override async Task CargarAsync()
        {
            var articulos = await ReservacionServicio.ArticulosEntregadosAsync(idReservacion);
            tabla.SuspendLayout();
            AgregarFila(Encabezado("Artículo", false), Encabezado("Entregadas"), Encabezado("Buenas"), Encabezado("Dañadas"), Encabezado("Faltan"), Encabezado("Cargo"));
            foreach (DataRow f in articulos.Rows)
            {
                int entregada = (int)f["entregada"];
                var buenas = Numero(entregada, entregada, (string)f["articulo"] + ": buenas");
                var danadas = Numero(entregada, 0, (string)f["articulo"] + ": dañadas");
                var faltan = Celda("0");
                var cargo = Celda(0m.ToString("C"));
                var fila = ((int)f["id_articulo"], entregada, (decimal)f["costo_reposicion"], buenas, danadas, faltan, cargo);
                filas.Add(fila);
                buenas.ValueChanged += (_, _) => Recalcular();
                danadas.ValueChanged += (_, _) => Recalcular();
                AgregarFila(new Label { Text = (string)f["articulo"], AutoEllipsis = true, Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft, Margin = new Padding(0) },
                            Celda(entregada.ToString()), buenas, danadas, faltan, cargo);
            }
            tabla.ResumeLayout();
            Recalcular();
        }

        // Buenas + dañadas nunca pasan de lo entregado: cada control limita al otro.
        private void Recalcular()
        {
            decimal total = 0;
            foreach (var f in filas)
            {
                f.buenas.Maximum = f.entregada - f.danadas.Value;
                f.danadas.Maximum = f.entregada - f.buenas.Value;
                int faltan = f.entregada - (int)f.buenas.Value - (int)f.danadas.Value;
                decimal cargo = (faltan + f.danadas.Value) * f.costo;
                total += cargo;
                f.faltan.Text = faltan.ToString();
                f.faltan.ForeColor = faltan > 0 ? Tema.Error : Tema.Tinta;
                f.cargo.Text = cargo.ToString("C");
                f.cargo.ForeColor = cargo > 0 ? Tema.Error : Tema.Tinta;
            }
            lblTotal.Text = "Cargos: " + total.ToString("C");
            lblTotal.ForeColor = total > 0 ? Tema.Error : Tema.Tinta;
        }

        private void AgregarFila(params Control[] celdas)
        {
            int fila = tabla.RowCount++;
            tabla.RowStyles.Add(new RowStyle(SizeType.Absolute, 40));
            for (int c = 0; c < celdas.Length; c++) tabla.Controls.Add(celdas[c], c, fila);
        }

        private static Label Encabezado(string texto, bool derecha = true) => new Label
        {
            Text = texto, AutoSize = true, ForeColor = Tema.Gris, Font = Tema.TextoMedio,
            Anchor = derecha ? AnchorStyles.Right : AnchorStyles.Left, Margin = new Padding(0, 10, 4, 0),
        };

        private static Label Celda(string texto) => new Label { Text = texto, AutoSize = true, Anchor = AnchorStyles.Right, Margin = new Padding(0, 10, 4, 0) };

        private static NumericUpDown Numero(int maximo, int valor, string nombre) => new NumericUpDown
        {
            Maximum = maximo, Value = valor, Width = 72, TextAlign = HorizontalAlignment.Right,
            Anchor = AnchorStyles.Right, Margin = new Padding(0, 6, 4, 0), AccessibleName = nombre,
        };

        protected override bool Confirmar()
        {
            decimal total = filas.Sum(f => (f.entregada - f.buenas.Value) * f.costo);
            return MessageBox.Show(this,
                $"¿Registrar la recolección con {total:C} de cargos?\nLas faltantes salen del inventario y las dañadas pasan a mantenimiento.",
                "Registrar recolección", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes;
        }

        protected override async Task<int> GuardarAsync()
        {
            var conteo = new DataTable();
            conteo.Columns.Add("id_articulo", typeof(int));
            conteo.Columns.Add("cantidad_buena", typeof(int));
            conteo.Columns.Add("cantidad_danada", typeof(int));
            foreach (var f in filas) conteo.Rows.Add(f.id, (int)f.buenas.Value, (int)f.danadas.Value);
            await ReservacionServicio.RegistrarRecoleccionAsync(idReservacion, conteo, txtObservaciones.Text);
            return idReservacion;
        }
    }
}
