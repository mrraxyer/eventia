using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Eventia.Utils
{
    /// <summary>Barra de título oscura (Windows 10 20H1+; el color de barra solo en Windows 11).</summary>
    public static class VentanaOscura
    {
        private const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
        private const int DWMWA_CAPTION_COLOR = 35;

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        public static void Aplicar(Form form)
        {
            // El handle puede recrearse (p. ej. al cambiar ShowInTaskbar), así que se aplica en cada creación.
            form.HandleCreated += (_, _) => AplicarAHandle(form.Handle);
            if (form.IsHandleCreated) AplicarAHandle(form.Handle);
        }

        private static void AplicarAHandle(IntPtr hwnd)
        {
            int oscuro = 1;
            int color = ColorTranslator.ToWin32(Tema.Tinta); // COLORREF 0x00BBGGRR
            // Los HRESULT se ignoran a propósito: en versiones viejas de Windows la barra queda con el estilo normal.
            DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, ref oscuro, sizeof(int));
            DwmSetWindowAttribute(hwnd, DWMWA_CAPTION_COLOR, ref color, sizeof(int));
        }
    }
}
