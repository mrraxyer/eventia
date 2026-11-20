using System;
using System.Linq;
using System.Windows.Forms;
using Eventia.Controls;
using Eventia.Modulos;
using Eventia.Utils;

namespace Eventia.Forms
{
    /// <summary>Ventana principal (dash.jpeg): menú lateral según el perfil y panel donde Navegador carga cada sección.</summary>
    public partial class FrmPrincipal : Form
    {
        private const string Admin = "Administrador", Gerente = "Gerente", Ventas = "Ventas", Almacen = "Almacén";

        // Tabla de secciones de CLAUDE.md. "consulta" y "limitado" de Ventas se resuelven dentro de cada sección.
        private static readonly (string nombre, string icono, string[] roles)[] Secciones =
        {
            ("Inicio",        "inicio.png",        new[] { Ventas, Almacen, Gerente, Admin }),
            ("Reservaciones", "reservaciones.png", new[] { Ventas, Gerente, Admin }),
            ("Pagos",         "pagos.png",         new[] { Ventas, Gerente, Admin }),
            ("Entregas",      "entregas.png",      new[] { Ventas, Almacen, Gerente, Admin }),
            ("Inventario",    "inventario.png",    new[] { Ventas, Almacen, Gerente, Admin }),
            ("Clientes",      "clientes.png",      new[] { Ventas, Gerente, Admin }),
            ("Compras",       "compras.png",       new[] { Gerente, Admin }),
            ("Catálogos",     "catalogos.png",     new[] { Gerente, Admin }),
            ("Reportes",      "reportes.png",      new[] { Ventas, Gerente, Admin }),
            ("Seguridad",     "seguridad.png",     new[] { Admin }),
        };

        private readonly Navegador navegador;

        /// <summary>true si se cerró con "Cerrar sesión" (FrmLogin vuelve a mostrarse); false si se cerró la ventana.</summary>
        public bool CerroSesion { get; private set; }

        public FrmPrincipal()
        {
            InitializeComponent();
            AplicarTema();
            VentanaOscura.Aplicar(this);

            lblUsuario.Text = Sesion.NombreUsuario;
            lblPerfil.Text = "Perfil: " + Sesion.RolEfectivo;

            navegador = new Navegador(panelContenido);
            CrearMenu();
            navegador.Ir("Inicio");
        }

        private void CrearMenu()
        {
            foreach (var (nombre, icono, roles) in Secciones.Where(s => s.roles.Any(Sesion.TieneRol)))
            {
                var boton = new BotonMenu
                {
                    Text = nombre,
                    Icono = Recursos.Imagen(icono),
                    Size = new System.Drawing.Size(172, 40),
                    Margin = new Padding(0, 0, 0, 4),
                };
                flowSecciones.Controls.Add(boton);
                navegador.Registrar(nombre, boton, () => CrearSeccion(nombre));
            }
        }

        private Control CrearSeccion(string nombre) => nombre switch
        {
            "Inicio" => new UcInicio(navegador),
            "Reservaciones" => new UcReservaciones(),
            "Pagos" => new UcPagos(),
            "Entregas" => new UcEntregas(),
            "Clientes" => new UcClientes(),
            "Inventario" => new UcInventario(),
            "Compras" => new UcCompras(),
            "Catálogos" => new UcCatalogos(),
            "Reportes" => new UcReportes(),
            "Seguridad" => new UcSeguridad(),
            _ => new UcEnConstruccion(nombre),
        };

        private void AplicarTema()
        {
            BackColor = Tema.Pergamino;
            ForeColor = Tema.Tinta;
            Font = Tema.Texto;

            panelMenu.BackColor = Tema.Tinta;
            panelContenido.BackColor = Tema.Pergamino;
            panelLogo.ColorRelleno = Tema.Lima;
            picLogo.Image = Recursos.Imagen("logo.png");
            lblMarca.Font = Tema.Subtitulo;
            lblMarca.ForeColor = Tema.Blanco;
            lineaPie.BackColor = Tema.Carbon;
            lblUsuario.ForeColor = Tema.Blanco;
            lblPerfil.ForeColor = Tema.Gris;
            btnCerrarSesion.Icono = Recursos.Imagen("salir.png");
        }

        private void btnCerrarSesion_Click(object sender, EventArgs e)
        {
            CerroSesion = true;
            Close();
        }
    }
}
