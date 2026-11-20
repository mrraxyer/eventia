using System;
using System.Data;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Forms;
using Eventia.Utils;

namespace Eventia.Modulos
{
    /// <summary>Sección Seguridad (solo Administrador): Usuarios y Auditoría.</summary>
    public class UcSeguridad : UcPestanas
    {
        public UcSeguridad() : base("Seguridad")
        {
            AgregarPestana("Usuarios", () => new UcUsuarios());
            AgregarPestana("Auditoría", () => new UcAuditoria());
        }
    }

    /// <summary>Usuarios con el patrón de catálogo, más "Restablecer contraseña".</summary>
    public class UcUsuarios : UcCatalogo
    {
        public UcUsuarios() : base("", "al usuario")
        {
            AgregarBoton("Restablecer contraseña", fila =>
            {
                using (var frm = new FrmRestablecerContrasena((int)fila["id_usuario"], (string)fila["nombre_usuario"]))
                    frm.ShowDialog(FindForm());
                return Task.CompletedTask;
            }, ancho: 210);
        }

        protected override string ColumnaId => "id_usuario";
        protected override string ColumnaNombre => "nombre_usuario";
        protected override Task<DataTable> ListarAsync(string filtro, bool soloActivos) => UsuarioRepositorio.ListarAsync(filtro, soloActivos);
        protected override FrmEditarBase CrearEditor(int? id) => new FrmUsuarioEditar(id);
        protected override Task CambiarActivoAsync(int id, bool activo) => UsuarioRepositorio.CambiarActivoAsync(id, activo);

        protected override void ConfigurarColumnas()
        {
            Grid.Columns["nombre_usuario"].HeaderText = "Usuario";
            Grid.Columns["empleado"].HeaderText = "Empleado";
            Grid.Columns["empleado"].FillWeight = 150;
            Grid.Columns["roles"].HeaderText = "Roles";
            Grid.Columns["roles"].FillWeight = 150;
            Grid.Columns["ultimo_acceso"].HeaderText = "Último acceso";
            Grid.Columns["ultimo_acceso"].DefaultCellStyle.Format = "dd/MM/yyyy HH:mm";
        }
    }

    /// <summary>Auditoría: solo consulta, sin botones de edición.</summary>
    public class UcAuditoria : UserControl
    {
        private readonly CampoLista lstTabla = new CampoLista { Size = new Size(180, 44) };
        private readonly CampoLista lstOperacion = new CampoLista { Size = new Size(200, 44) };
        private readonly CampoLista lstUsuario = new CampoLista { Size = new Size(180, 44) };
        private readonly DateTimePicker dtpDesde = new DateTimePicker();
        private readonly DateTimePicker dtpHasta = new DateTimePicker();
        private readonly DataGridView grid = new DataGridView();
        private readonly Label lblResumen = new Label { AutoSize = true, ForeColor = Tema.Gris, Dock = DockStyle.Bottom, Padding = new Padding(0, 10, 0, 0) };
        private bool listo;
        private int version;

        public UcAuditoria()
        {
            BackColor = Tema.Pergamino;
            Font = Tema.Texto;

            var filtros = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = true, Padding = new Padding(0, 4, 0, 8) };
            foreach (var (lista, nombre) in new[] { (lstTabla, "Tabla"), (lstOperacion, "Operación"), (lstUsuario, "Usuario") })
            {
                lista.AccessibleName = lista.Lista.AccessibleName = nombre;
                lista.Margin = new Padding(0, 0, 12, 8);
                filtros.Controls.Add(lista);
                lista.Lista.SelectedIndexChanged += async (_, _) => { if (listo) await RecargarAsync(); };
            }
            foreach (var (dtp, etiqueta) in new[] { (dtpDesde, "Del"), (dtpHasta, "al") })
            {
                dtp.Format = DateTimePickerFormat.Custom;
                dtp.CustomFormat = "dd/MM/yyyy";
                dtp.ShowCheckBox = true;
                dtp.Checked = false;
                dtp.Width = 140;
                dtp.Margin = new Padding(0, 10, 12, 0);
                dtp.AccessibleName = etiqueta == "Del" ? "Desde" : "Hasta";
                dtp.ValueChanged += async (_, _) => { if (listo) await RecargarAsync(); };
                filtros.Controls.Add(new Label { Text = etiqueta, AutoSize = true, Margin = new Padding(0, 14, 6, 0) });
                filtros.Controls.Add(dtp);
            }

            EstiloGrid.Aplicar(grid);
            grid.Dock = DockStyle.Fill;
            grid.ReadOnly = true;
            grid.AllowUserToAddRows = grid.AllowUserToDeleteRows = false;
            grid.DefaultCellStyle.Padding = grid.ColumnHeadersDefaultCellStyle.Padding = new Padding(6, 0, 6, 0);
            var tarjeta = new PanelRedondeado { Dock = DockStyle.Fill, Radio = 18, Padding = new Padding(16, 8, 16, 16) };
            tarjeta.Controls.Add(grid);

            Controls.Add(tarjeta);
            Controls.Add(lblResumen);
            Controls.Add(filtros);
        }

        protected override async void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (DesignMode) return;
            try
            {
                var tablas = await AuditoriaRepositorio.TablasAsync();
                lstTabla.Cargar(tablas, "tabla_afectada", "tabla_afectada", opcionVacia: "Todas las tablas");

                var operaciones = new DataTable();
                operaciones.Columns.Add("texto");
                operaciones.Columns.Add("valor");
                foreach (var op in new[] { "INSERT", "UPDATE", "DELETE" }) operaciones.Rows.Add(op, op);
                lstOperacion.Cargar(operaciones, "texto", "valor", opcionVacia: "Todas las operaciones");

                lstUsuario.Cargar(await UsuarioRepositorio.ListarAsync(null, soloActivos: false), "nombre_usuario", "id_usuario", opcionVacia: "Todos los usuarios");
            }
            catch (Exception ex)
            {
                MessageBox.Show(FindForm(), ErrorSql.Mensaje(ex), "Auditoría", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            listo = true;
            await RecargarAsync();
        }

        private async Task RecargarAsync()
        {
            int miVersion = ++version;
            DataTable datos;
            try
            {
                datos = await AuditoriaRepositorio.ListarAsync(lstTabla.Valor as string, lstOperacion.Valor as string, lstUsuario.Valor as int?,
                    dtpDesde.Checked ? dtpDesde.Value : (DateTime?)null, dtpHasta.Checked ? dtpHasta.Value : (DateTime?)null);
            }
            catch (Exception ex)
            {
                if (!IsDisposed && miVersion == version) MessageBox.Show(FindForm(), ErrorSql.Mensaje(ex), "Auditoría", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            if (IsDisposed || miVersion != version) return;

            bool primeraVez = grid.DataSource == null;
            grid.DataSource = datos;
            if (primeraVez)
            {
                grid.Columns["fecha"].HeaderText = "Fecha";
                grid.Columns["fecha"].DefaultCellStyle.Format = "dd/MM/yyyy HH:mm";
                grid.Columns["tabla_afectada"].HeaderText = "Tabla";
                grid.Columns["operacion"].HeaderText = "Operación";
                grid.Columns["id_registro"].HeaderText = "Registro";
                grid.Columns["campo"].HeaderText = "Campo";
                grid.Columns["valor_anterior"].HeaderText = "Antes";
                grid.Columns["valor_nuevo"].HeaderText = "Después";
                grid.Columns["usuario"].HeaderText = "Usuario";
                grid.Columns["usuario_bd"].HeaderText = "Login de SQL";
                foreach (DataGridViewColumn c in grid.Columns)
                    if (c.Name != "valor_anterior" && c.Name != "valor_nuevo") c.AutoSizeMode = DataGridViewAutoSizeColumnMode.AllCells;
            }
            lblResumen.Text = datos.Rows.Count >= 1000
                ? "Se muestran los 1,000 cambios más recientes; usa los filtros para acotar."
                : datos.Rows.Count == 1 ? "1 cambio." : $"{datos.Rows.Count} cambios.";
        }
    }
}
