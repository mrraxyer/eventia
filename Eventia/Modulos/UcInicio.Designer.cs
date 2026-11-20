namespace Eventia.Modulos
{
    partial class UcInicio
    {
        private System.ComponentModel.IContainer components = null;

        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null)) components.Dispose();
            base.Dispose(disposing);
        }

        #region Código generado por el Diseñador de componentes

        // Colores, fuentes e imágenes se asignan en AplicarTema() (UcInicio.cs). Las filas de eventos se crean al cargar datos.
        private void InitializeComponent()
        {
            this.panelBienvenida = new Eventia.Controls.PanelRedondeado();
            this.picIlustracion = new System.Windows.Forms.PictureBox();
            this.btnCalendario = new Eventia.Controls.BotonPill();
            this.btnNuevaReservacion = new Eventia.Controls.BotonPill();
            this.lblDescripcion = new System.Windows.Forms.Label();
            this.lblMarca = new System.Windows.Forms.Label();
            this.lblSaludo = new System.Windows.Forms.Label();
            this.tablaIndicadores = new System.Windows.Forms.TableLayoutPanel();
            this.tarjetaEventos = new Eventia.Controls.TarjetaIndicador();
            this.tarjetaEntregas = new Eventia.Controls.TarjetaIndicador();
            this.tarjetaSaldos = new Eventia.Controls.TarjetaIndicador();
            this.panelEventos = new Eventia.Controls.PanelRedondeado();
            this.tablaEventos = new System.Windows.Forms.TableLayoutPanel();
            this.lblProximos = new System.Windows.Forms.Label();
            this.panelBienvenida.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picIlustracion)).BeginInit();
            this.tablaIndicadores.SuspendLayout();
            this.panelEventos.SuspendLayout();
            this.SuspendLayout();
            //
            // panelBienvenida
            //
            this.panelBienvenida.Controls.Add(this.picIlustracion);
            this.panelBienvenida.Controls.Add(this.btnCalendario);
            this.panelBienvenida.Controls.Add(this.btnNuevaReservacion);
            this.panelBienvenida.Controls.Add(this.lblDescripcion);
            this.panelBienvenida.Controls.Add(this.lblMarca);
            this.panelBienvenida.Controls.Add(this.lblSaludo);
            this.panelBienvenida.Dock = System.Windows.Forms.DockStyle.Top;
            this.panelBienvenida.Name = "panelBienvenida";
            this.panelBienvenida.Size = new System.Drawing.Size(760, 285);
            this.panelBienvenida.TabIndex = 0;
            //
            // lblSaludo
            //
            this.lblSaludo.AutoSize = true;
            this.lblSaludo.Location = new System.Drawing.Point(22, 24);
            this.lblSaludo.Name = "lblSaludo";
            this.lblSaludo.Text = "Bienvenido";
            //
            // lblMarca
            //
            this.lblMarca.AutoSize = true;
            this.lblMarca.Location = new System.Drawing.Point(16, 46);
            this.lblMarca.Name = "lblMarca";
            this.lblMarca.Text = "Eventia";
            //
            // lblDescripcion
            //
            this.lblDescripcion.AutoSize = true;
            this.lblDescripcion.Location = new System.Drawing.Point(22, 106);
            this.lblDescripcion.Name = "lblDescripcion";
            this.lblDescripcion.Text = "Reservaciones de mobiliario, audiovisual\r\ny servicios para fiestas.";
            //
            // btnNuevaReservacion
            //
            this.btnNuevaReservacion.Location = new System.Drawing.Point(22, 172);
            this.btnNuevaReservacion.Name = "btnNuevaReservacion";
            this.btnNuevaReservacion.Size = new System.Drawing.Size(180, 40);
            this.btnNuevaReservacion.TabIndex = 0;
            this.btnNuevaReservacion.Text = "Nueva reservación";
            this.btnNuevaReservacion.Click += new System.EventHandler(this.btnNuevaReservacion_Click);
            //
            // btnCalendario
            //
            this.btnCalendario.Location = new System.Drawing.Point(22, 222);
            this.btnCalendario.Name = "btnCalendario";
            this.btnCalendario.Size = new System.Drawing.Size(148, 40);
            this.btnCalendario.TabIndex = 1;
            this.btnCalendario.Text = "Ver calendario";
            this.btnCalendario.Variante = Eventia.Controls.VarianteBoton.Blanco;
            this.btnCalendario.Click += new System.EventHandler(this.btnCalendario_Click);
            //
            // picIlustracion
            //
            this.picIlustracion.AccessibleName = "Ilustración de una fiesta";
            this.picIlustracion.Anchor = ((System.Windows.Forms.AnchorStyles)((System.Windows.Forms.AnchorStyles.Top | System.Windows.Forms.AnchorStyles.Right)));
            this.picIlustracion.Location = new System.Drawing.Point(470, 60);
            this.picIlustracion.Name = "picIlustracion";
            this.picIlustracion.Size = new System.Drawing.Size(260, 210);
            this.picIlustracion.SizeMode = System.Windows.Forms.PictureBoxSizeMode.Zoom;
            this.picIlustracion.TabStop = false;
            //
            // tablaIndicadores
            //
            this.tablaIndicadores.ColumnCount = 3;
            this.tablaIndicadores.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.Percent, 33.33F));
            this.tablaIndicadores.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.Percent, 33.33F));
            this.tablaIndicadores.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.Percent, 33.34F));
            this.tablaIndicadores.Controls.Add(this.tarjetaEventos, 0, 0);
            this.tablaIndicadores.Controls.Add(this.tarjetaEntregas, 1, 0);
            this.tablaIndicadores.Controls.Add(this.tarjetaSaldos, 2, 0);
            this.tablaIndicadores.Dock = System.Windows.Forms.DockStyle.Top;
            this.tablaIndicadores.Name = "tablaIndicadores";
            this.tablaIndicadores.Padding = new System.Windows.Forms.Padding(0, 18, 0, 18);
            this.tablaIndicadores.RowCount = 1;
            this.tablaIndicadores.RowStyles.Add(new System.Windows.Forms.RowStyle(System.Windows.Forms.SizeType.Percent, 100F));
            this.tablaIndicadores.Size = new System.Drawing.Size(760, 124);
            this.tablaIndicadores.TabIndex = 1;
            //
            // tarjetaEventos
            //
            this.tarjetaEventos.Dock = System.Windows.Forms.DockStyle.Fill;
            this.tarjetaEventos.Etiqueta = "Eventos del mes";
            this.tarjetaEventos.Margin = new System.Windows.Forms.Padding(0, 0, 9, 0);
            this.tarjetaEventos.Name = "tarjetaEventos";
            this.tarjetaEventos.Padding = new System.Windows.Forms.Padding(17, 14, 17, 12);
            this.tarjetaEventos.Radio = 18;
            this.tarjetaEventos.Valor = "—";
            //
            // tarjetaEntregas
            //
            this.tarjetaEntregas.Dock = System.Windows.Forms.DockStyle.Fill;
            this.tarjetaEntregas.Etiqueta = "Entregas esta semana";
            this.tarjetaEntregas.Margin = new System.Windows.Forms.Padding(4, 0, 5, 0);
            this.tarjetaEntregas.Name = "tarjetaEntregas";
            this.tarjetaEntregas.Padding = new System.Windows.Forms.Padding(17, 14, 17, 12);
            this.tarjetaEntregas.Radio = 18;
            this.tarjetaEntregas.Valor = "—";
            //
            // tarjetaSaldos
            //
            this.tarjetaSaldos.Dock = System.Windows.Forms.DockStyle.Fill;
            this.tarjetaSaldos.Etiqueta = "Saldos pendientes";
            this.tarjetaSaldos.Margin = new System.Windows.Forms.Padding(9, 0, 0, 0);
            this.tarjetaSaldos.Name = "tarjetaSaldos";
            this.tarjetaSaldos.Padding = new System.Windows.Forms.Padding(17, 14, 17, 12);
            this.tarjetaSaldos.Radio = 18;
            this.tarjetaSaldos.Valor = "—";
            //
            // panelEventos
            //
            this.panelEventos.Controls.Add(this.tablaEventos);
            this.panelEventos.Controls.Add(this.lblProximos);
            this.panelEventos.Dock = System.Windows.Forms.DockStyle.Top;
            this.panelEventos.Name = "panelEventos";
            this.panelEventos.Padding = new System.Windows.Forms.Padding(17, 14, 17, 8);
            this.panelEventos.Radio = 18;
            this.panelEventos.TabIndex = 2;
            //
            // lblProximos
            //
            this.lblProximos.AutoSize = true;
            this.lblProximos.Dock = System.Windows.Forms.DockStyle.Top;
            this.lblProximos.Name = "lblProximos";
            this.lblProximos.Padding = new System.Windows.Forms.Padding(0, 0, 0, 8);
            this.lblProximos.Text = "Próximos eventos";
            //
            // tablaEventos
            //
            this.tablaEventos.ColumnCount = 3;
            this.tablaEventos.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.Percent, 100F));
            this.tablaEventos.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.AutoSize));
            this.tablaEventos.ColumnStyles.Add(new System.Windows.Forms.ColumnStyle(System.Windows.Forms.SizeType.AutoSize));
            this.tablaEventos.Dock = System.Windows.Forms.DockStyle.Fill;
            this.tablaEventos.Name = "tablaEventos";
            this.tablaEventos.RowCount = 0;
            this.tablaEventos.CellPaint += new System.Windows.Forms.TableLayoutCellPaintEventHandler(this.tablaEventos_CellPaint);
            //
            // UcInicio
            //
            this.AutoScaleDimensions = new System.Drawing.SizeF(96F, 96F);
            this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Dpi;
            this.AutoScroll = true;
            this.Controls.Add(this.panelEventos);
            this.Controls.Add(this.tablaIndicadores);
            this.Controls.Add(this.panelBienvenida);
            this.Name = "UcInicio";
            this.Padding = new System.Windows.Forms.Padding(20);
            this.Size = new System.Drawing.Size(800, 640);
            this.panelBienvenida.ResumeLayout(false);
            this.panelBienvenida.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picIlustracion)).EndInit();
            this.tablaIndicadores.ResumeLayout(false);
            this.panelEventos.ResumeLayout(false);
            this.panelEventos.PerformLayout();
            this.ResumeLayout(false);
        }

        #endregion

        private Eventia.Controls.PanelRedondeado panelBienvenida;
        private System.Windows.Forms.Label lblSaludo;
        private System.Windows.Forms.Label lblMarca;
        private System.Windows.Forms.Label lblDescripcion;
        private Eventia.Controls.BotonPill btnNuevaReservacion;
        private Eventia.Controls.BotonPill btnCalendario;
        private System.Windows.Forms.PictureBox picIlustracion;
        private System.Windows.Forms.TableLayoutPanel tablaIndicadores;
        private Eventia.Controls.TarjetaIndicador tarjetaEventos;
        private Eventia.Controls.TarjetaIndicador tarjetaEntregas;
        private Eventia.Controls.TarjetaIndicador tarjetaSaldos;
        private Eventia.Controls.PanelRedondeado panelEventos;
        private System.Windows.Forms.Label lblProximos;
        private System.Windows.Forms.TableLayoutPanel tablaEventos;
    }
}
