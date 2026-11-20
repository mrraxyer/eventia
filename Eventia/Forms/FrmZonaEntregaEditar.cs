using System.Threading.Tasks;
using Eventia.Controls;
using Eventia.Data;
using Eventia.Models;

namespace Eventia.Forms
{
    /// <summary>Alta y edición de zonas de entrega.</summary>
    public class FrmZonaEntregaEditar : FrmEditarBase
    {
        private readonly CampoTexto txtNombre;
        private readonly CampoNumero numFlete;

        public FrmZonaEntregaEditar(int? id) : base("zona de entrega", id, femenino: true)
        {
            var datos = AgregarPestana("Datos");
            txtNombre = AgregarCampo(datos, "Nombre", 0, 0, obligatorio: true, maximo: 60);
            numFlete = AgregarNumero(datos, "Costo de flete ($)", 1, 0, decimales: 2, minimo: 0, maximo: 99999);
            Dimensionar(1);
        }

        protected override async Task CargarAsync()
        {
            if (Id == null) return;
            var z = await ZonaEntregaRepositorio.ObtenerPorIdAsync(Id.Value);
            txtNombre.Text = z.Nombre;
            numFlete.Valor = z.CostoFlete;
        }

        protected override Task<int> GuardarAsync() => ZonaEntregaRepositorio.GuardarAsync(new ZonaEntrega
        {
            IdZonaEntrega = Id ?? 0,
            Nombre = txtNombre.Text,
            CostoFlete = numFlete.Valor,
        });
    }
}
