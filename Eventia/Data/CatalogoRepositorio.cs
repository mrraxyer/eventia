using System;
using System.Data;
using System.Threading.Tasks;
using Eventia.Models;

namespace Eventia.Data
{
    /// <summary>
    /// Repositorio de los catálogos de solo nombre (Categoría, Tipo de evento, Método de pago, Puesto).
    /// Sus SP son idénticos salvo la tabla (usp_&lt;Tabla&gt;Listar/Obtener/Guardar/CambiarActivo), así que
    /// una instancia por tabla sustituye a cuatro repositorios iguales.
    /// </summary>
    public sealed class CatalogoRepositorio
    {
        public static readonly CatalogoRepositorio Categorias  = new CatalogoRepositorio("Categoria", "id_categoria");
        public static readonly CatalogoRepositorio TiposEvento = new CatalogoRepositorio("TipoEvento", "id_tipo_evento");
        public static readonly CatalogoRepositorio MetodosPago = new CatalogoRepositorio("MetodoPago", "id_metodo_pago");
        public static readonly CatalogoRepositorio Puestos     = new CatalogoRepositorio("Puesto", "id_puesto");

        private readonly string tabla;

        // Constructor privado: los nombres de SP salen solo de estas constantes, nunca de texto del usuario.
        private CatalogoRepositorio(string tabla, string columnaId)
        {
            this.tabla = tabla;
            ColumnaId = columnaId;
        }

        public string ColumnaId { get; }

        public Task<DataTable> ListarAsync(string? filtro, bool soloActivos) =>
            Db.ConsultarAsync($"dbo.usp_{tabla}Listar",
                Db.P("@filtro", SqlDbType.NVarChar, string.IsNullOrWhiteSpace(filtro) ? null : filtro, 100),
                Db.P("@solo_activos", SqlDbType.Bit, soloActivos));

        public async Task<CatalogoSimple> ObtenerPorIdAsync(int id)
        {
            var f = (await Db.ConsultarAsync($"dbo.usp_{tabla}Obtener", Db.P("@" + ColumnaId, SqlDbType.Int, id))).Rows[0];
            return new CatalogoSimple
            {
                Id = (int)f[ColumnaId],
                Nombre = (string)f["nombre"],
                Descripcion = f["descripcion"] as string,
                Activo = (bool)f["activo"],
            };
        }

        public async Task<int> GuardarAsync(CatalogoSimple c) => Convert.ToInt32(await Db.EscalarAsync($"dbo.usp_{tabla}Guardar",
            Db.P("@" + ColumnaId, SqlDbType.Int, c.Id == 0 ? (object?)null : c.Id),
            Db.P("@nombre", SqlDbType.NVarChar, c.Nombre, 100),
            Db.P("@descripcion", SqlDbType.NVarChar, c.Descripcion, 300)));

        public Task CambiarActivoAsync(int id, bool activo) =>
            Db.EjecutarAsync($"dbo.usp_{tabla}CambiarActivo",
                Db.P("@" + ColumnaId, SqlDbType.Int, id),
                Db.P("@activo", SqlDbType.Bit, activo));
    }
}
