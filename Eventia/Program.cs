using System;
using System.Linq;
using System.Windows.Forms;

namespace Eventia
{
    internal static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            // Moneda ($), fechas (dd/MM/yyyy) y números como en México, sin depender de la configuración de Windows.
            var mx = new System.Globalization.CultureInfo("es-MX");
            System.Threading.Thread.CurrentThread.CurrentCulture = mx;
            System.Globalization.CultureInfo.DefaultThreadCurrentCulture = mx;

            // Regla 6 para lo que se escape de un try: mensaje genérico al usuario y detalle en errores.log (ErrorSql).
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            Application.ThreadException += (_, e) =>
                MessageBox.Show(Data.ErrorSql.Mensaje(e.Exception), "Eventia", MessageBoxButtons.OK, MessageBoxIcon.Error);

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
#if DEBUG
            if (args.Contains("galeria", StringComparer.OrdinalIgnoreCase))
            {
                Application.Run(new Forms.FrmGaleria());
                return;
            }
#endif
            Application.Run(new Forms.FrmLogin());
        }
    }
}
