using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;
using Eventia.Services;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>
    /// Nueva reservación. Izquierda: datos del evento. Derecha: pestañas Artículos, Paquetes y Servicios con su
    /// disponibilidad en el rango entrega–recolección. Abajo: resumen que se recalcula al editar.
    /// Guardar hace UNA llamada a usp_RegistrarReservacion con tres parámetros de tipo tabla; el SP vuelve a validar
    /// todo (disponibilidad, descuento, fechas) y es el que manda. Aquí solo se avisa antes.
    /// </summary>
    public class FrmReservacionEditar : FrmEditarBase
    {
        private const int AnchoDerecha = 560;

        private readonly CampoTexto txtBuscarCliente, txtDireccion;
        private readonly CampoLista lstCliente, lstTipo, lstZona;
        private readonly CampoFecha fEvento, fEntrega, fRecoleccion;
        private readonly CampoNumero numInvitados, numDescuento;
        private readonly EditorDetalle detArticulos = new EditorDetalle("Renta", false, "Artículo");
        private readonly EditorDetalle detPaquetes = new EditorDetalle("Precio", false, "Paquete");
        private readonly EditorDetalle detServicios = new EditorDetalle("Precio", false, "Servicio", decimalesCantidad: 2) { CompararDisponibles = false };
        private readonly List<(BotonPill boton, EditorDetalle editor)> pestanasDetalle = new List<(BotonPill, EditorDetalle)>();
        private readonly Label lblResumen = new Label { AutoSize = true, Font = Tema.TextoMedio };
        private readonly Label lblTotal = new Label { AutoSize = true, Font = Tema.Subtitulo };
        private readonly Label lblAviso = new Label { AutoSize = true, ForeColor = Tema.Error, Font = Tema.Pequeno };
        private readonly Timer tmrBuscar = new Timer { Interval = 300 };
        private readonly Timer tmrFechas = new Timer { Interval = 400 };
        private readonly Dictionary<int, DataTable> contenidoPaquetes = new Dictionary<int, DataTable>();

        private ConfiguracionReservacion config = new ConfiguracionReservacion();
        private DataTable? zonas;
        private int? idAutoriza;
        private DateTime eventoAnterior;
        private bool cargado;
        private int versionClientes, versionCatalogos;

        public FrmReservacionEditar() : base("reservación", null, femenino: true)
        {
            var datos = AgregarPestana("Datos");
            txtBuscarCliente = AgregarCampo(datos, "Buscar cliente", 0, 0, maximo: 100);
            lstCliente = AgregarLista(datos, "Cliente", 1, 0, obligatorio: true);
            lstTipo = AgregarLista(datos, "Tipo de evento", 0, 1, obligatorio: true);
            lstZona = AgregarLista(datos, "Zona de entrega", 1, 1, obligatorio: true);
            fEvento = AgregarFecha(datos, "Fecha del evento *", 0, 2);
            numInvitados = AgregarNumero(datos, "Invitados *", 1, 2, 0, 0, 5000);
            fEntrega = AgregarFecha(datos, "Entrega *", 0, 3, conHora: true);
            fRecoleccion = AgregarFecha(datos, "Recolección *", 1, 3, conHora: true);
            txtDireccion = AgregarCampo(datos, "Dirección del evento", 0, 4, obligatorio: true, maximo: 250);
            numDescuento = AgregarNumero(datos, "Descuento (%)", 1, 4, 2, 0, 30);
            txtBuscarCliente.Placeholder = "Nombre, teléfono o correo";
            txtBuscarCliente.Icono = Recursos.Imagen("buscar.png");

            // Derecha: pestañas de detalle a la altura de los datos del evento.
            int x = Celda(1, 0).Right + 32, y = Celda(0, 0).Y, alto = Celda(0, 4).Bottom - y;
            var barra = new FlowLayoutPanel { Location = new Point(x, y), Size = new Size(AnchoDerecha, 44) };
            datos.Controls.Add(barra);
            foreach (var (titulo, editor) in new[] { ("Artículos", detArticulos), ("Paquetes", detPaquetes), ("Servicios", detServicios) })
            {
                var boton = new BotonPill { Text = titulo, Size = new Size(120, 36), Margin = new Padding(0, 0, 8, 0) };
                int indice = pestanasDetalle.Count;
                boton.Click += (_, _) => MostrarDetalle(indice);
                barra.Controls.Add(boton);
                editor.Bounds = new Rectangle(x, y + 52, AnchoDerecha, alto - 52);
                datos.Controls.Add(editor);
                RegistrarCampo(editor.Articulo, editor.ErrorArticulo);
                editor.Cambio += (_, _) => Recalcular();
                pestanasDetalle.Add((boton, editor));
            }
            MostrarDetalle(0);

            // Abajo: resumen.
            var resumen = new PanelRedondeado { Radio = 18, Padding = new Padding(20, 10, 20, 10) };
            var celdaResumen = Celda(0, 5, columnas: 2);
            resumen.Bounds = new Rectangle(celdaResumen.X, celdaResumen.Y - 10, x + AnchoDerecha - celdaResumen.X, 76);
            lblResumen.Location = new Point(20, 12);
            lblTotal.Location = new Point(20, 38);
            lblAviso.MaximumSize = new Size(430, 0); // a la derecha del resumen, en dos líneas si hace falta
            lblAviso.Location = new Point(resumen.Width - 450, 14);
            resumen.Controls.AddRange(new Control[] { lblResumen, lblTotal, lblAviso });
            datos.Controls.Add(resumen);

            Dimensionar(6);
            ClientSize = new Size(x + AnchoDerecha + 24, ClientSize.Height - 16);

            // Fechas por omisión: evento en una semana, entrega ese día 9:00, recolección al día siguiente 12:00.
            var evento = DateTime.Today.AddDays(7);
            fEvento.Valor = eventoAnterior = evento;
            fEntrega.Valor = evento.AddHours(9);
            fRecoleccion.Valor = evento.AddDays(1).AddHours(12);
            numInvitados.Valor = 50;

            txtBuscarCliente.TextChanged += (_, _) => { tmrBuscar.Stop(); tmrBuscar.Start(); };
            tmrBuscar.Tick += async (_, _) => { tmrBuscar.Stop(); await BuscarClientesAsync(); };
            tmrFechas.Tick += async (_, _) => { tmrFechas.Stop(); await RecargarCatalogosAsync(); };
            fEvento.Selector.ValueChanged += (_, _) => MoverFechas();
            fEntrega.Selector.ValueChanged += (_, _) => FechasCambiaron();
            fRecoleccion.Selector.ValueChanged += (_, _) => FechasCambiaron();
            numDescuento.Numero.ValueChanged += (_, _) => Recalcular();
            lstZona.Lista.SelectedIndexChanged += (_, _) => Recalcular();
            detPaquetes.Cambio += async (_, _) => await ActualizarUsoDePaquetesAsync();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) { tmrBuscar.Dispose(); tmrFechas.Dispose(); }
            base.Dispose(disposing);
        }

        protected override async Task CargarAsync()
        {
            config = await ReservacionServicio.ConfiguracionAsync();
            lstTipo.Cargar(await CatalogoRepositorio.TiposEvento.ListarAsync(null, soloActivos: true), "nombre", "id_tipo_evento");
            zonas = await ZonaEntregaRepositorio.ListarAsync(null, soloActivos: true);
            zonas.Columns.Add("texto", typeof(string), "nombre + ' (flete $' + Convert(costo_flete, 'System.String') + ')'");
            lstZona.Cargar(zonas, "texto", "id_zona_entrega");
            await BuscarClientesAsync();
            await RecargarCatalogosAsync();
            cargado = true;
            Recalcular();
        }

        private void MostrarDetalle(int indice)
        {
            for (int i = 0; i < pestanasDetalle.Count; i++)
            {
                pestanasDetalle[i].editor.Visible = i == indice;
                pestanasDetalle[i].boton.Variante = i == indice ? VarianteBoton.Lima : VarianteBoton.Blanco;
                pestanasDetalle[i].boton.AccessibleDescription = i == indice ? "Pestaña actual" : null;
            }
        }

        private async Task BuscarClientesAsync()
        {
            int version = ++versionClientes;
            DataTable clientes;
            try
            {
                clientes = await ClienteRepositorio.ListarAsync(txtBuscarCliente.Text.Trim(), soloActivos: true);
            }
            catch (Exception ex)
            {
                if (cargado) MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                else throw;
                return;
            }
            if (IsDisposed || version != versionClientes) return;
            clientes.Columns.Add("texto", typeof(string), "cliente + '  ·  ' + telefono");
            var elegido = lstCliente.Valor;
            lstCliente.Cargar(clientes, "texto", "id_cliente");
            lstCliente.Valor = elegido;
            if (lstCliente.Valor == null && clientes.Rows.Count == 1) lstCliente.Valor = clientes.Rows[0]["id_cliente"];
        }

        // Al mover la fecha del evento, entrega y recolección se mueven lo mismo (conservan su hora).
        private void MoverFechas()
        {
            var delta = fEvento.Valor.Date - eventoAnterior;
            eventoAnterior = fEvento.Valor.Date;
            if (delta == TimeSpan.Zero) return;
            fEntrega.Valor = fEntrega.Valor.Add(delta);
            fRecoleccion.Valor = fRecoleccion.Valor.Add(delta);
        }

        private void FechasCambiaron()
        {
            tmrFechas.Stop();
            tmrFechas.Start();
        }

        // Disponibilidad en el rango entrega–recolección (lo mismo que valida el SP).
        private async Task RecargarCatalogosAsync()
        {
            DateTime desde = fEntrega.Valor, hasta = fRecoleccion.Valor;
            if (hasta <= desde) return;
            int version = ++versionCatalogos;
            DataTable articulos, paquetes, servicios;
            try
            {
                articulos = await ArticuloRepositorio.ListarAsync(null, soloActivos: true, desde, hasta);
                paquetes = await ReservacionServicio.PaquetesAsync(desde, hasta);
                servicios = await ReservacionServicio.ServiciosAsync(desde, hasta);
            }
            catch (Exception ex)
            {
                if (cargado) MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                else throw;
                return;
            }
            if (IsDisposed || version != versionCatalogos) return;

            articulos.Columns.Add("texto", typeof(string), "nombre + '  ·  ' + Convert(disponibles, 'System.String') + ' disp.'");
            paquetes.Columns.Add("texto", typeof(string), "paquete + '  ·  ' + IsNull(Convert(disponibles, 'System.String'), '0') + ' disp.'");
            servicios.Columns.Add("texto", typeof(string), "servicio + IIF(disponibles IS NULL, '', '  ·  ' + Convert(disponibles, 'System.String') + ' de personal libre')");
            detArticulos.CargarCatalogo(articulos, "texto", "precio_renta", "id_articulo", "disponibles");
            detPaquetes.CargarCatalogo(paquetes, "texto", "precio", "id_paquete", "disponibles");
            detServicios.CargarCatalogo(servicios, "texto", "precio", "id_servicio", "disponibles");
            Recalcular();
        }

        // Los artículos que vienen dentro de los paquetes elegidos también ocupan existencias.
        private async Task ActualizarUsoDePaquetesAsync()
        {
            var uso = new Dictionary<int, decimal>();
            try
            {
                foreach (DataRow linea in detPaquetes.Lineas.Rows)
                {
                    int idPaquete = (int)linea["id_articulo"];
                    if (!contenidoPaquetes.TryGetValue(idPaquete, out var contenido))
                        contenidoPaquetes[idPaquete] = contenido = await PaqueteRepositorio.ArticulosAsync(idPaquete);
                    foreach (DataRow pa in contenido.Rows)
                    {
                        int idArticulo = (int)pa["id_articulo"];
                        uso.TryGetValue(idArticulo, out var previo);
                        uso[idArticulo] = previo + (int)linea["cantidad"] * (int)pa["cantidad"];
                    }
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, ErrorSql.Mensaje(ex), Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            if (IsDisposed) return;
            detArticulos.UsoExterno = uso;
            detArticulos.Revisar();
            Recalcular();
        }

        private void Recalcular()
        {
            decimal subtotal = detArticulos.Total + detPaquetes.Total + detServicios.Total;
            decimal descuento = Math.Round(subtotal * numDescuento.Valor / 100, 2);
            decimal flete = 0;
            if (zonas != null && lstZona.Valor is int idZona)
                flete = zonas.Rows.Cast<DataRow>().Where(f => (int)f["id_zona_entrega"] == idZona).Select(f => (decimal)f["costo_flete"]).FirstOrDefault();
            decimal total = subtotal - descuento + flete;
            decimal deposito = Math.Round(subtotal * config.DepositoPct / 100, 2);
            decimal anticipo = Math.Round(total * config.AnticipoMinPct / 100, 2);

            lblResumen.Text = $"Subtotal {subtotal:C}   ·   Descuento −{descuento:C}   ·   Flete {flete:C}   ·   Depósito {deposito:C}";
            lblTotal.Text = $"Total {total:C}   ·   Anticipo mínimo {anticipo:C}";

            var avisos = new List<string>();
            if (detArticulos.HayExcedidos || detPaquetes.HayExcedidos)
                avisos.Add("Hay renglones en rojo: no alcanza la existencia en esas fechas.");
            if (numDescuento.Valor > config.LimiteSinAutorizacion)
                avisos.Add(EsGerente()
                    ? $"Descuento mayor a {config.LimiteSinAutorizacion:0.##} %: lo autorizas tú."
                    : $"Descuento mayor a {config.LimiteSinAutorizacion:0.##} %: al guardar se pedirá un gerente.");
            lblAviso.Text = string.Join("\n", avisos);
        }

        private static bool EsGerente() => Sesion.TieneRol("Gerente") || Sesion.TieneRol("Administrador");

        protected override void Validar()
        {
            DateTime hoy = DateTime.Today, evento = fEvento.Valor.Date, entrega = fEntrega.Valor, recoleccion = fRecoleccion.Valor;
            if (evento < hoy) MarcarError(fEvento, "No puede ser anterior a hoy.");
            else if ((evento - hoy).TotalDays > config.DiasMaxAnticipacion) MarcarError(fEvento, $"Hasta {config.DiasMaxAnticipacion} días de anticipación.");
            if (entrega.Date < hoy) MarcarError(fEntrega, "No puede ser en una fecha pasada.");
            else if (entrega.Date > evento) MarcarError(fEntrega, "Debe ser el día del evento o antes.");
            if (recoleccion <= entrega) MarcarError(fRecoleccion, "Debe ser después de la entrega.");
            else if (recoleccion.Date < evento) MarcarError(fRecoleccion, "Debe ser el día del evento o después.");
            if (numInvitados.Valor <= 0) MarcarError(numInvitados, "Escribe cuántos invitados habrá.");

            if (detArticulos.Lineas.Rows.Count + detPaquetes.Lineas.Rows.Count + detServicios.Lineas.Rows.Count == 0)
            {
                MostrarDetalle(0);
                MarcarError(detArticulos.Articulo, "Agrega al menos un artículo, paquete o servicio.");
            }
            foreach (var (i, editor) in new[] { (0, detArticulos), (1, detPaquetes) })
            {
                if (!editor.HayExcedidos) continue;
                MostrarDetalle(i);
                MarcarError(editor.Articulo, "Hay renglones en rojo: baja la cantidad o cambia las fechas.");
                break;
            }
        }

        // Descuento arriba del límite: un Gerente o Administrador lo autoriza (él mismo o con su usuario y contraseña).
        protected override bool Confirmar()
        {
            idAutoriza = null;
            if (numDescuento.Valor <= config.LimiteSinAutorizacion) return true;
            if (EsGerente())
            {
                idAutoriza = Sesion.IdUsuario;
                return true;
            }
            using (var frm = new FrmAutorizarDescuento(numDescuento.Valor, config.LimiteSinAutorizacion))
            {
                if (frm.ShowDialog(this) != DialogResult.OK) return false;
                idAutoriza = frm.IdGuardado;
                return true;
            }
        }

        protected override async Task<int> GuardarAsync()
        {
            var r = new NuevaReservacion
            {
                IdCliente = (int)lstCliente.Valor!,
                IdTipoEvento = (int)lstTipo.Valor!,
                IdZonaEntrega = (int)lstZona.Valor!,
                FechaEvento = fEvento.Valor.Date,
                FechaEntrega = fEntrega.Valor,
                FechaRecoleccion = fRecoleccion.Valor,
                DireccionEvento = txtDireccion.Text,
                NumInvitados = (int)numInvitados.Valor,
                DescuentoPct = numDescuento.Valor,
                IdUsuarioAutoriza = idAutoriza,
            };
            var (id, folio) = await ReservacionServicio.RegistrarAsync(r,
                detArticulos.ParaTipoTabla(conPrecio: false),
                detPaquetes.ParaTipoTabla(conPrecio: false),
                detServicios.ParaTipoTabla(conPrecio: false));
            MessageBox.Show(this, $"Reservación {folio} registrada como Pendiente.\nRegistra el anticipo para confirmarla y apartar el inventario.",
                "Reservación registrada", MessageBoxButtons.OK, MessageBoxIcon.Information);
            return id;
        }
    }
}
