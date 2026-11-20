namespace Eventia.Forms
{
    partial class FrmPrincipal
    {
        private System.ComponentModel.IContainer components = null;

        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null)) components.Dispose();
            base.Dispose(disposing);
        }

        #region Código generado por el Diseñador de Windows Forms

        // Colores, fuentes, íconos y botones de sección se asignan en FrmPrincipal.cs (dependen de Tema y del perfil).
        private void InitializeComponent()
        {
            this.panelMenu = new System.Windows.Forms.Panel();
            this.flowSecciones = new System.Windows.Forms.FlowLayoutPanel();
            this.panelPie = new System.Windows.Forms.Panel();
            this.lblPerfil = new System.Windows.Forms.Label();
            this.lblUsuario = new System.Windows.Forms.Label();
            this.lineaPie = new System.Windows.Forms.Panel();
            this.btnCerrarSesion = new Eventia.Controls.BotonMenu();
            this.panelMarca = new System.Windows.Forms.Panel();
            this.lblMarca = new System.Windows.Forms.Label();
            this.panelLogo = new Eventia.Controls.PanelRedondeado();
            this.picLogo = new System.Windows.Forms.PictureBox();
            this.panelContenido = new System.Windows.Forms.Panel();
            this.panelMenu.SuspendLayout();
            this.panelPie.SuspendLayout();
            this.panelMarca.SuspendLayout();
            this.panelLogo.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picLogo)).BeginInit();
            this.SuspendLayout();
            //
            // panelMenu
            //
            this.panelMenu.Controls.Add(this.flowSecciones);
            this.panelMenu.Controls.Add(this.panelPie);
            this.panelMenu.Controls.Add(this.panelMarca);
            this.panelMenu.Dock = System.Windows.Forms.DockStyle.Left;
            this.panelMenu.Name = "panelMenu";
            this.panelMenu.Size = new System.Drawing.Size(200, 640);
            this.panelMenu.TabIndex = 0;
            //
            // panelMarca
            //
            this.panelMarca.Controls.Add(this.lblMarca);
            this.panelMarca.Controls.Add(this.panelLogo);
            this.panelMarca.Dock = System.Windows.Forms.DockStyle.Top;
            this.panelMarca.Name = "panelMarca";
            this.panelMarca.Size = new System.Drawing.Size(200, 78);
            //
            // panelLogo
            //
            this.panelLogo.Controls.Add(this.picLogo);
            this.panelLogo.Location = new System.Drawing.Point(20, 20);
            this.panelLogo.Name = "panelLogo";
            this.panelLogo.Radio = 10;
            this.panelLogo.Size = new System.Drawing.Size(38, 38);
            //
            // picLogo
            //
            this.picLogo.Location = new System.Drawing.Point(8, 8);
            this.picLogo.Name = "picLogo";
            this.picLogo.Size = new System.Drawing.Size(22, 22);
            this.picLogo.SizeMode = System.Windows.Forms.PictureBoxSizeMode.Zoom;
            this.picLogo.TabStop = false;
            //
            // lblMarca
            //
            this.lblMarca.AutoSize = true;
            this.lblMarca.Location = new System.Drawing.Point(66, 25);
            this.lblMarca.Name = "lblMarca";
            this.lblMarca.Text = "Eventia";
            //
            // flowSecciones
            //
            this.flowSecciones.AutoScroll = true;
            this.flowSecciones.Dock = System.Windows.Forms.DockStyle.Fill;
            this.flowSecciones.FlowDirection = System.Windows.Forms.FlowDirection.TopDown;
            this.flowSecciones.Name = "flowSecciones";
            this.flowSecciones.Padding = new System.Windows.Forms.Padding(13, 0, 0, 0);
            this.flowSecciones.TabIndex = 1;
            this.flowSecciones.WrapContents = false;
            //
            // panelPie
            //
            this.panelPie.Controls.Add(this.lblPerfil);
            this.panelPie.Controls.Add(this.lblUsuario);
            this.panelPie.Controls.Add(this.lineaPie);
            this.panelPie.Controls.Add(this.btnCerrarSesion);
            this.panelPie.Dock = System.Windows.Forms.DockStyle.Bottom;
            this.panelPie.Name = "panelPie";
            this.panelPie.Size = new System.Drawing.Size(200, 118);
            this.panelPie.TabIndex = 2;
            //
            // btnCerrarSesion
            //
            this.btnCerrarSesion.Location = new System.Drawing.Point(13, 4);
            this.btnCerrarSesion.Name = "btnCerrarSesion";
            this.btnCerrarSesion.Size = new System.Drawing.Size(172, 40);
            this.btnCerrarSesion.TabIndex = 0;
            this.btnCerrarSesion.Text = "Cerrar sesión";
            this.btnCerrarSesion.Click += new System.EventHandler(this.btnCerrarSesion_Click);
            //
            // lineaPie
            //
            this.lineaPie.Location = new System.Drawing.Point(20, 56);
            this.lineaPie.Name = "lineaPie";
            this.lineaPie.Size = new System.Drawing.Size(160, 1);
            //
            // lblUsuario
            //
            this.lblUsuario.AutoEllipsis = true;
            this.lblUsuario.Location = new System.Drawing.Point(20, 68);
            this.lblUsuario.Name = "lblUsuario";
            this.lblUsuario.Size = new System.Drawing.Size(165, 20);
            this.lblUsuario.Text = "usuario";
            //
            // lblPerfil
            //
            this.lblPerfil.AutoEllipsis = true;
            this.lblPerfil.Location = new System.Drawing.Point(20, 88);
            this.lblPerfil.Name = "lblPerfil";
            this.lblPerfil.Size = new System.Drawing.Size(165, 20);
            this.lblPerfil.Text = "Perfil:";
            //
            // panelContenido
            //
            this.panelContenido.Dock = System.Windows.Forms.DockStyle.Fill;
            this.panelContenido.Name = "panelContenido";
            this.panelContenido.TabIndex = 3;
            //
            // FrmPrincipal
            //
            this.AutoScaleDimensions = new System.Drawing.SizeF(96F, 96F);
            this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Dpi;
            this.ClientSize = new System.Drawing.Size(1000, 640);
            this.Controls.Add(this.panelContenido);
            this.Controls.Add(this.panelMenu);
            this.MinimumSize = new System.Drawing.Size(900, 600);
            this.Name = "FrmPrincipal";
            this.ShowIcon = false;
            this.StartPosition = System.Windows.Forms.FormStartPosition.CenterScreen;
            this.Text = "Eventia";
            this.panelMenu.ResumeLayout(false);
            this.panelPie.ResumeLayout(false);
            this.panelMarca.ResumeLayout(false);
            this.panelMarca.PerformLayout();
            this.panelLogo.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)(this.picLogo)).EndInit();
            this.ResumeLayout(false);
        }

        #endregion

        private System.Windows.Forms.Panel panelMenu;
        private System.Windows.Forms.Panel panelMarca;
        private Eventia.Controls.PanelRedondeado panelLogo;
        private System.Windows.Forms.PictureBox picLogo;
        private System.Windows.Forms.Label lblMarca;
        private System.Windows.Forms.FlowLayoutPanel flowSecciones;
        private System.Windows.Forms.Panel panelPie;
        private Eventia.Controls.BotonMenu btnCerrarSesion;
        private System.Windows.Forms.Panel lineaPie;
        private System.Windows.Forms.Label lblUsuario;
        private System.Windows.Forms.Label lblPerfil;
        private System.Windows.Forms.Panel panelContenido;
    }
}
