using System;
using System.Drawing;
using System.IO;

namespace Eventia.Utils
{
    /// <summary>Imágenes de la carpeta Resources/ (se copia junto al .exe).</summary>
    public static class Recursos
    {
        /// <summary>Devuelve null si el archivo no existe, para que la pantalla deje el espacio vacío.</summary>
        public static Image? Imagen(string archivo)
        {
            var ruta = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Resources", archivo);
            // Desde memoria para no dejar el archivo bloqueado mientras corre la app.
            return File.Exists(ruta) ? Image.FromStream(new MemoryStream(File.ReadAllBytes(ruta))) : null;
        }
    }
}
