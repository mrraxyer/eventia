using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Text;
using System.Linq;

namespace Eventia.Utils
{
    /// <summary>Colores y fuentes de la tabla de diseño (CLAUDE.md). Ninguna pantalla define colores propios.</summary>
    public static class Tema
    {
        public static Color Lima { get; } = ColorTranslator.FromHtml("#BEFF50");
        public static Color Tinta { get; } = ColorTranslator.FromHtml("#14140F");
        public static Color Pergamino { get; } = ColorTranslator.FromHtml("#F5F5EB");
        public static Color Blanco { get; } = ColorTranslator.FromHtml("#FFFFFF");
        public static Color Gris { get; } = ColorTranslator.FromHtml("#6E6E64");
        public static Color Borde { get; } = ColorTranslator.FromHtml("#D2D2C8");
        public static Color Carbon { get; } = ColorTranslator.FromHtml("#30302A");
        public static Color Error { get; } = ColorTranslator.FromHtml("#C8372D");

        public const int RadioTarjeta = 28;
        public const int RadioCampo = 14;

        private static readonly HashSet<string> Instaladas =
            new InstalledFontCollection().Families.Select(f => f.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);

        // GDI+ no elige peso 500 por número: se usa la familia "Medium" si existe; Segoe UI no tiene 500, se usa Semibold.
        public static string FamiliaRegular { get; } = Instaladas.Contains("Inter") ? "Inter" : "Segoe UI";
        public static string FamiliaMedia { get; } =
            Instaladas.Contains("Inter Medium") ? "Inter Medium"
            : Instaladas.Contains("Inter") ? "Inter"
            : "Segoe UI Semibold";

        public static Font Texto { get; } = new(FamiliaRegular, 10f);
        public static Font TextoMedio { get; } = new(FamiliaMedia, 10f);
        public static Font Pequeno { get; } = new(FamiliaRegular, 8.5f);
        public static Font Subtitulo { get; } = new(FamiliaMedia, 14f);
        public static Font Encabezado { get; } = new(FamiliaMedia, 18f);
        public static Font Titulo { get; } = new(FamiliaMedia, 22f);
        public static Font Numero { get; } = new(FamiliaMedia, 28f);
    }
}
