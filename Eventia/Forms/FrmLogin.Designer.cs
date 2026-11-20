namespace Eventia.Forms
{
    partial class FrmLogin
    {
        private System.ComponentModel.IContainer components = null;

        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null)) components.Dispose();
            base.Dispose(disposing);
        }

        #region Código generado por el Diseñador de Windows Forms

        // Colores, fuentes e imágenes se asignan en AplicarTema() (FrmLogin.cs) para que salgan de Tema.
        private void InitializeComponent()
        {
            this.panelIzquierdo = new System.Windows.Forms.Panel();
            this.picIlustracion = new System.Windows.Forms.PictureBox();
            this.lblDescripcion = new System.Windows.Forms.Label();
            this.lblLema = new System.Windows.Forms.Label();
            this.panelLogo = new Eventia.Controls.PanelRedondeado();
            this.picLogo = new System.Windows.Forms.PictureBox();
            this.lblMarca = new System.Windows.Forms.Label();
            this.lblTitulo = new System.Windows.Forms.Label();
            this.lblInstruccion = new System.Windows.Forms.Label();
            this.lblUsuario = new System.Windows.Forms.Label();
            this.txtUsuario = new Eventia.Controls.CampoTexto();
            this.lblContrasena = new System.Windows.Forms.Label();
            this.txtContrasena = new Eventia.Controls.CampoTexto();
            this.btnEntrar = new Eventia.Controls.BotonPill();
            this.lblPie = new System.Windows.Forms.Label();
            this.panelIzquierdo.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picIlustracion)).BeginInit();
            this.panelLogo.SuspendLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picLogo)).BeginInit();
            this.SuspendLayout();
            //
            // panelIzquierdo
            //
            this.panelIzquierdo.Controls.Add(this.picIlustracion);
            this.panelIzquierdo.Controls.Add(this.lblDescripcion);
            this.panelIzquierdo.Controls.Add(this.lblLema);
            this.panelIzquierdo.Location = new System.Drawing.Point(0, 0);
            this.panelIzquierdo.Name = "panelIzquierdo";
            this.panelIzquierdo.Size = new System.Drawing.Size(450, 497);
            this.panelIzquierdo.TabIndex = 0;
            //
            // picIlustracion
            //
            this.picIlustracion.Location = new System.Drawing.Point(24, 196);
            this.picIlustracion.Name = "picIlustracion";
            this.picIlustracion.Size = new System.Drawing.Size(404, 301);
            this.picIlustracion.SizeMode = System.Windows.Forms.PictureBoxSizeMode.Zoom;
            this.picIlustracion.TabStop = false;
            this.picIlustracion.AccessibleName = "Ilustración de una fiesta";
            //
            // lblDescripcion
            //
            this.lblDescripcion.AutoSize = true;
            this.lblDescripcion.Location = new System.Drawing.Point(24, 106);
            this.lblDescripcion.Name = "lblDescripcion";
            this.lblDescripcion.Text = "Mobiliario, audiovisual y servicios\r\npara tus fiestas.";
            //
            // lblLema
            //
            this.lblLema.AutoSize = true;
            this.lblLema.Location = new System.Drawing.Point(20, 28);
            this.lblLema.Name = "lblLema";
            this.lblLema.Text = "Cada evento\r\nempieza aquí";
            //
            // panelLogo
            //
            this.panelLogo.Controls.Add(this.picLogo);
            this.panelLogo.Location = new System.Drawing.Point(495, 46);
            this.panelLogo.Name = "panelLogo";
            this.panelLogo.Radio = 14;
            this.panelLogo.Size = new System.Drawing.Size(52, 52);
            this.panelLogo.TabIndex = 1;
            //
            // picLogo
            //
            this.picLogo.Location = new System.Drawing.Point(12, 12);
            this.picLogo.Name = "picLogo";
            this.picLogo.Size = new System.Drawing.Size(28, 28);
            this.picLogo.SizeMode = System.Windows.Forms.PictureBoxSizeMode.Zoom;
            this.picLogo.TabStop = false;
            //
            // lblMarca
            //
            this.lblMarca.AutoSize = true;
            this.lblMarca.Location = new System.Drawing.Point(554, 51);
            this.lblMarca.Name = "lblMarca";
            this.lblMarca.Text = "Eventia";
            //
            // lblTitulo
            //
            this.lblTitulo.AutoSize = true;
            this.lblTitulo.Location = new System.Drawing.Point(492, 116);
            this.lblTitulo.Name = "lblTitulo";
            this.lblTitulo.Text = "Iniciar sesión";
            //
            // lblInstruccion
            //
            this.lblInstruccion.AutoSize = true;
            this.lblInstruccion.Location = new System.Drawing.Point(493, 146);
            this.lblInstruccion.Name = "lblInstruccion";
            this.lblInstruccion.Text = "Ingresa con tu usuario del sistema.";
            //
            // lblUsuario
            //
            this.lblUsuario.AutoSize = true;
            this.lblUsuario.Location = new System.Drawing.Point(493, 185);
            this.lblUsuario.Name = "lblUsuario";
            this.lblUsuario.Text = "Usuario";
            //
            // txtUsuario
            //
            this.txtUsuario.AccessibleName = "Usuario";
            this.txtUsuario.Location = new System.Drawing.Point(495, 208);
            this.txtUsuario.Name = "txtUsuario";
            this.txtUsuario.Placeholder = "vendedor1";
            this.txtUsuario.Size = new System.Drawing.Size(343, 50);
            this.txtUsuario.TabIndex = 2;
            //
            // lblContrasena
            //
            this.lblContrasena.AutoSize = true;
            this.lblContrasena.Location = new System.Drawing.Point(493, 276);
            this.lblContrasena.Name = "lblContrasena";
            this.lblContrasena.Text = "Contraseña";
            //
            // txtContrasena
            //
            this.txtContrasena.AccessibleName = "Contraseña";
            this.txtContrasena.EsContrasena = true;
            this.txtContrasena.Location = new System.Drawing.Point(495, 299);
            this.txtContrasena.Name = "txtContrasena";
            this.txtContrasena.Placeholder = "••••••••";
            this.txtContrasena.Size = new System.Drawing.Size(343, 50);
            this.txtContrasena.TabIndex = 3;
            //
            // btnEntrar
            //
            this.btnEntrar.Location = new System.Drawing.Point(495, 372);
            this.btnEntrar.Name = "btnEntrar";
            this.btnEntrar.Size = new System.Drawing.Size(343, 48);
            this.btnEntrar.TabIndex = 4;
            this.btnEntrar.Text = "Entrar";
            this.btnEntrar.Click += new System.EventHandler(this.btnEntrar_Click);
            //
            // lblPie
            //
            this.lblPie.Location = new System.Drawing.Point(495, 434);
            this.lblPie.Name = "lblPie";
            this.lblPie.Size = new System.Drawing.Size(343, 26);
            this.lblPie.Text = "Proyecto final · Taller de bases de datos";
            this.lblPie.TextAlign = System.Drawing.ContentAlignment.MiddleCenter;
            //
            // FrmLogin
            //
            this.AcceptButton = this.btnEntrar;
            this.AutoScaleDimensions = new System.Drawing.SizeF(96F, 96F);
            this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Dpi;
            this.ClientSize = new System.Drawing.Size(880, 497);
            this.Controls.Add(this.lblPie);
            this.Controls.Add(this.btnEntrar);
            this.Controls.Add(this.txtContrasena);
            this.Controls.Add(this.lblContrasena);
            this.Controls.Add(this.txtUsuario);
            this.Controls.Add(this.lblUsuario);
            this.Controls.Add(this.lblInstruccion);
            this.Controls.Add(this.lblTitulo);
            this.Controls.Add(this.lblMarca);
            this.Controls.Add(this.panelLogo);
            this.Controls.Add(this.panelIzquierdo);
            this.FormBorderStyle = System.Windows.Forms.FormBorderStyle.FixedSingle;
            this.MaximizeBox = false;
            this.MinimizeBox = false;
            this.Name = "FrmLogin";
            this.ShowIcon = false;
            this.StartPosition = System.Windows.Forms.FormStartPosition.CenterScreen;
            this.Text = "Eventia · Iniciar sesión";
            this.panelIzquierdo.ResumeLayout(false);
            this.panelIzquierdo.PerformLayout();
            ((System.ComponentModel.ISupportInitialize)(this.picIlustracion)).EndInit();
            this.panelLogo.ResumeLayout(false);
            ((System.ComponentModel.ISupportInitialize)(this.picLogo)).EndInit();
            this.ResumeLayout(false);
            this.PerformLayout();
        }

        #endregion

        private System.Windows.Forms.Panel panelIzquierdo;
        private System.Windows.Forms.PictureBox picIlustracion;
        private System.Windows.Forms.Label lblDescripcion;
        private System.Windows.Forms.Label lblLema;
        private Eventia.Controls.PanelRedondeado panelLogo;
        private System.Windows.Forms.PictureBox picLogo;
        private System.Windows.Forms.Label lblMarca;
        private System.Windows.Forms.Label lblTitulo;
        private System.Windows.Forms.Label lblInstruccion;
        private System.Windows.Forms.Label lblUsuario;
        private Eventia.Controls.CampoTexto txtUsuario;
        private System.Windows.Forms.Label lblContrasena;
        private Eventia.Controls.CampoTexto txtContrasena;
        private Eventia.Controls.BotonPill btnEntrar;
        private System.Windows.Forms.Label lblPie;
    }
}
