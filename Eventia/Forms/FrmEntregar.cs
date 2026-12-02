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
    /// Entrega de una reservación Liquidada: camioneta y personal. La lista avisa quién está ocupado en esas fechas;
    /// usp_EntregarReservacion lo vuelve a validar dentro de su transacción.
    /// </summary>
    public class FrmEntregar : FrmEditarBase
    {
        private readonly int idReservacion;
        private readonly CampoLista lstVehiculo;
        private readonly CheckedListBox lstPersonal = new CheckedListBox { CheckOnClick = true, BorderStyle = BorderStyle.None, IntegralHeight = false };
        private readonly CampoMarco marco = new CampoMarco();
        private readonly Label lblErrorPersonal = new Label { AutoSize = true, ForeColor = Tema.Error, Font = Tema.Pequeno };
        private DataTable? empleados;

        public FrmEntregar(int idReservacion, string folio, string detalle) : base("entrega", null, femenino: true)
        {
            this.idReservacion = idReservacion;
            Titulo = $"Entregar {folio}";
            var datos = AgregarPestana("Entrega");
            datos.Controls.Add(new Label { Text = detalle, AutoSize = true, MaximumSize = new Size(Celda(0, 0, columnas: 2).Width, 0), ForeColor = Tema.Gris, Location = new Point(Celda(0, 0).X - 2, 8) });
            lstVehiculo = AgregarLista(datos, "Camioneta", 0, 1, obligatorio: true, columnas: 2);

            var celda = Celda(0, 2, columnas: 2, filas: 3);
            datos.Controls.Add(new Label { Text = "Personal (marca a quienes van) *", AutoSize = true, ForeColor = Tema.Gris, Location = new Point(celda.X - 2, celda.Y) });
            marco.Padding = new Padding(14, 10, 14, 10);
            marco.Bounds = new Rectangle(celda.X, celda.Y + 22, celda.Width, celda.Height - 30);
            lstPersonal.Dock = DockStyle.Fill;
            lstPersonal.Font = Tema.Texto;
            lstPersonal.AccessibleName = "Personal";
            marco.Controls.Add(lstPersonal);
            lblErrorPersonal.Location = new Point(celda.X - 2, celda.Bottom - 4);
            datos.Controls.AddRange(new Control[] { marco, lblErrorPersonal });
            RegistrarCampo(marco, lblErrorPersonal);
            lstPersonal.ItemCheck += (_, _) => { marco.Invalido = false; lblErrorPersonal.Text = ""; };
            BtnGuardar.Text = "Entregar";
            Dimensionar(5);
        }

        protected override async Task CargarAsync()
        {
            var vehiculos = await ReservacionServicio.VehiculosParaEntregaAsync(idReservacion);
            vehiculos.Columns.Add("texto", typeof(string), "vehiculo + IIF(ocupado_en IS NULL, '', '  ·  ocupada en ' + ocupado_en)");
            lstVehiculo.Cargar(vehiculos, "texto", "id_vehiculo");
            var libre = vehiculos.Rows.Cast<DataRow>().FirstOrDefault(f => f["ocupado_en"] is System.DBNull);
            if (libre != null) lstVehiculo.Valor = libre["id_vehiculo"];

            empleados = await ReservacionServicio.EmpleadosParaEntregaAsync(idReservacion);
            foreach (DataRow f in empleados.Rows)
                lstPersonal.Items.Add($"{f["empleado"]}  ·  {f["puesto"]}" + (f["ocupado_en"] is System.DBNull ? "" : $"  ·  ocupado en {f["ocupado_en"]}"));
        }

        protected override void Validar()
        {
            if (lstPersonal.CheckedIndices.Count == 0) MarcarError(marco, "Marca al menos a una persona (quien maneja).");
        }

        protected override async Task<int> GuardarAsync()
        {
            var personal = new DataTable();
            personal.Columns.Add("id_empleado", typeof(int));
            personal.Columns.Add("tarea", typeof(string));
            foreach (int i in lstPersonal.CheckedIndices)
                personal.Rows.Add(empleados!.Rows[i]["id_empleado"], empleados.Rows[i]["puesto"]); // la tarea es su puesto
            await ReservacionServicio.EntregarAsync(idReservacion, (int)lstVehiculo.Valor!, personal);
            return idReservacion;
        }
    }
}
