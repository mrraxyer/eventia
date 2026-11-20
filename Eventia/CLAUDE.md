# Eventia — contexto del proyecto

Aplicación de escritorio para un negocio que renta mobiliario, equipo audiovisual y servicios para fiestas y eventos. Es el proyecto final de Taller de Bases de Datos: la calificación depende de que la lógica viva en SQL Server y de que la app la consuma correctamente.

## Stack obligatorio

- C# con .NET Framework 4.7.2, Windows Forms y Visual Studio.
- SQL Server con `Microsoft.Data.SqlClient`. Sin ORM, sin Dapper y sin Entity Framework.
- Scripts SQL en `02_SQL/`, en la raíz de la solución (junto a `Eventia.slnx`, un nivel arriba de este archivo). Se ejecutan en orden de `01` a `12` (ver *Orden de los scripts*). `01_CrearBase.sql` crea la base y `02_CrearTablas.sql` crea las tablas y los datos base (estados, configuración, roles). Léelos antes de escribir cualquier consulta; los nombres de tablas y columnas deben coincidir exactamente.

## Reglas que no se rompen

1. Toda consulta usa `SqlCommand` con parámetros (`Parameters.Add` con tipo explícito). Nunca concatenar texto del usuario en SQL.
2. `SqlConnection`, `SqlCommand` y `SqlDataReader` siempre dentro de `using`.
3. Ningún SQL dentro de eventos `Click`. Los formularios llaman a repositorios (`Data/`) o servicios (`Services/`).
4. La cadena de conexión vive en un solo lugar (`appsettings.json`) y se lee en `Data/Db.cs`.
5. Los procesos que modifican varias tablas (reservar, liquidar, entregar, recolectar, cancelar, comprar, ajustar precio) se hacen con un procedimiento almacenado que tiene su propia transacción (`BEGIN TRY / BEGIN TRAN / COMMIT / ROLLBACK / THROW`). La app no abre transacciones propias para esto.
6. Los errores de SQL Server lanzados con `THROW 50001–50999` se muestran al usuario con su mensaje; los demás se muestran como error genérico y su detalle se registra en `%LOCALAPPDATA%\Eventia\errores.log` (`ErrorSql`).
7. Nadie escribe IDs a mano: las llaves foráneas se eligen con `ComboBox` (`DisplayMember` / `ValueMember`).
8. Fechas con `DateTimePicker`, cantidades con `NumericUpDown`.
9. Operaciones críticas (cancelar, dar de baja, autorizar) piden confirmación con `MessageBox`.
10. Los botones que ejecutan procesos se desactivan mientras corren (`async/await`) para evitar doble ejecución.
11. Después de guardar, la tabla de la pantalla se recarga.
12. Bajas lógicas (`activo = 0`); no se borran registros históricos.
13. Textos de la interfaz en español de México, tono claro y directo.

## Estructura

```
Eventia/
├── Forms/      FrmLogin, FrmPrincipal y diálogos de edición (Frm<Entidad>Editar)
├── Modulos/    UserControls de cada sección (Uc<Seccion>)
├── Controls/   Controles visuales propios
├── Models/     Clases de entidad (una por tabla que use la app)
├── Data/       Db.cs y repositorios (<Entidad>Repositorio)
├── Services/   Procesos que llaman SP transaccionales
└── Utils/      Tema, EstiloGrid, Sesion, Validaciones, VentanaOscura
```

## Diseño visual

Replica las capturas de la raíz de la solución: `login.jpeg` (inicio de sesión) y `dash.jpeg` (pantalla de inicio). Todo color y fuente sale de `Utils/Tema.cs`:

| Token | Valor | Uso |
|---|---|---|
| Lima | `#BEFF50` | Botón activo del menú, panel de bienvenida, chip Confirmada, mitad izquierda del login |
| Tinta | `#14140F` | Texto, menú lateral, botón principal |
| Pergamino | `#F5F5EB` | Fondo del contenido y del login |
| Blanco | `#FFFFFF` | Tarjetas y campos |
| Gris | `#6E6E64` | Texto secundario |
| Borde | `#D2D2C8` | Bordes y divisores |
| Carbón | `#30302A` | Bloques oscuros |
| Error | `#C8372D` | Borde y mensaje de campos inválidos |

- Fuente: Inter (respaldo Segoe UI), pesos 400 y 500. Títulos grandes con 500.
- Radios: 28 px tarjetas, 14 px campos, píldora (alto/2) en botones y chips.
- Sin sombras. Las capas se separan por color.
- Barra de título oscura con `DwmSetWindowAttribute` (DWMWA_USE_IMMERSIVE_DARK_MODE = 20, DWMWA_CAPTION_COLOR = 35).
- Los íconos del menú son imágenes PNG monocromas de 20 px en `Resources/` (estilo Lucide).

## Patrón de catálogos y maestros

Clientes es la referencia; todo catálogo o maestro nuevo (artículos, proveedores, empleados, tipos de evento…) repite estas piezas:

| Capa | Pieza | Qué hace |
|---|---|---|
| SQL (`06`–`08_SP_*.sql`) | `usp_<Entidad>Listar(@filtro, @solo_activos)` | Búsqueda sin acentos y con comodines escapados |
| | `usp_<Entidad>Obtener(@id)` | Un registro; `THROW` si no existe |
| | `usp_<Entidad>Guardar(@id = NULL, …)` | Alta si `@id` es NULL, edición si no. Valida y lanza `THROW 500xx`; devuelve el id |
| | `usp_<Entidad>CambiarActivo(@id, @activo)` | Baja lógica o reactivación |
| SQL (`10_Seguridad.sql`) | `GRANT EXECUTE` | A los perfiles que ven la sección |
| `Data/` | `<Entidad>Repositorio` | `ListarAsync`, `ObtenerPorIdAsync`, `GuardarAsync` (id 0 = alta), `CambiarActivoAsync` |
| `Models/` | `<Entidad>` | Una propiedad por columna |
| `Modulos/` | `Uc<Entidades> : UcCatalogo` | Solo define columna id y nombre, de dónde lista, qué editor abre y encabezados |
| `Forms/` | `Frm<Entidad>Editar : FrmEditarBase` | `AgregarPestana`, `AgregarCampo(…, obligatorio, maximo)`, `CargarAsync`, `Validar` (con `MarcarError`) y `GuardarAsync` |

- Cada entidad reserva un bloque de 10 números de error (`THROW`). El siguiente libre es 50240.

  | Bloque | Entidad | Bloque | Entidad |
  |---|---|---|---|
  | 50001–50002 | Inicio de sesión | 50070 | Puesto |
  | 50010 | Cliente | 50080 | Artículo |
  | 50020 | Categoría | 50090 | Paquete |
  | 50030 | Tipo de evento | 50100 | Proveedor |
  | 50040 | Zona de entrega | 50110 | Compra |
  | 50050 | Servicio | 50120 | Ajuste de precio |
  | 50060 | Método de pago | 50130–50149 | Reservación (50139: sin existencia) |
  | | | 50150 | Autorización de descuento |
  | | | 50160 | Pagos |
  | | | 50170 | Liquidar |
  | | | 50180 | Entregar |
  | | | 50190 | Recolectar |
  | | | 50200 | Cerrar |
  | | | 50210 | Cancelar |
  | | | 50220 | Usuarios |
  | | | 50230 | Reportes |
  | | | 50999 | Scripts (falta un objeto) |

- `UcCatalogo` ya resuelve el buscador con retraso, "Mostrar inactivos", doble clic o Enter para editar, la confirmación de baja, el bloqueo de botones mientras trabaja y la recarga que conserva la fila seleccionada. También ofrece:
  - `SoloLectura`: la "consulta" de la tabla de secciones.
  - `AgregarFiltro`: un control extra en la barra de filtros.
  - `AgregarBoton`: una acción sobre la fila elegida.
  - `FormatearCelda`: resaltar celdas según los datos de la fila.
  - Título vacío: cuando la lista va dentro de pestañas.
- `FrmEditarBase` ya resuelve el título según el modo, la marca de obligatorios, el borde rojo con mensaje bajo el campo y el botón "Guardando…". También ofrece:
  - Campos: `AgregarLista` (llave foránea, regla 7), `AgregarNumero` (regla 8) y `Celda` para colocar otros controles.
  - Validación y guardado: `RegistrarCampo` para validar controles propios y `Confirmar` para una pregunta antes de guardar (regla 9).
  - Modos: `SoloLectura` para consultar un registro y `Titulo` para un encabezado distinto de "Nuevo/Editar".
- Campos: `CampoTexto`, `CampoLista` y `CampoNumero` heredan de `CampoMarco` (marco, foco y `Invalido`). En `CampoLista.Cargar`, `opcionVacia` agrega una opción con valor NULL ("(Sin puesto)").
- Detalle de artículos (paquetes, compras y después reservaciones): `Controls/EditorDetalle` captura los renglones, y `ParaTipoTabla` los entrega listos para `Db.Tabla(…)`.
- Secciones con pestañas (Catálogos, Inventario, Compras): `UcPestanas`, que crea cada pestaña la primera vez que se abre.
- Catálogos de solo nombre (Categoría, Tipo de evento, Método de pago, Puesto): comparten `CatalogoRepositorio`, `UcCatalogoSimple` y `FrmCatalogoSimpleEditar`, pero cada uno conserva sus propios SP.
- Los procesos con estados en lugar de activo/inactivo (Compras; después Reservaciones) no usan `UcCatalogo`. Llevan su propia lista con la misma forma y su lógica va en `Services/`.
- La validación en pantalla es solo para avisar antes: la regla que vale es la del SP.
- En mensajes de `THROW`, `%` se escribe `%%`: si no, se interpreta como formato y el mensaje sale cortado o vacío. Lo mismo para nombres que se insertan en el mensaje (`REPLACE(nombre, '%', '%%')`).

## Reservaciones

- **Registrar** (`usp_RegistrarReservacion`): se hace en UNA llamada, con el encabezado y los tipos tabla `tt_DetalleArticulo`, `tt_DetallePaquete` y `tt_DetalleServicio`. La reservación nace **Pendiente** y todavía no aparta inventario.
- **Confirmar** (`usp_ConfirmarReservacion`): cobra el anticipo, vuelve a validar la existencia y pasa a **Confirmada**; ahí sí aparta.
- **Candado de inventario:** los dos SP toman `sp_getapplock 'Eventia_Inventario'` dentro de su transacción, para que dos usuarios no vendan las mismas piezas.
- **Validación de existencia:** `usp_ValidarDisponibilidad` recibe las piezas necesarias, sueltas más las que vienen en paquetes, y lanza el error 50139 con el nombre del artículo que no alcanza.
- **Autorización de descuento:**
  - Un descuento mayor a `DESCUENTO_SIN_AUT_PCT` (nunca más del 10 % que fija `CK_Reservacion_descuento_autorizado`) necesita `id_usuario_autoriza`.
  - Si el usuario es Gerente o Administrador, se usa su propio id.
  - Si no, `FrmAutorizarDescuento` pide usuario y contraseña de un gerente y `usp_AutorizarDescuento` devuelve su id. Además, el SP de registro vuelve a comprobar el rol de ese id.
- **Historial de estados:** `trg_Reservacion_Historial` registra cada alta y cada cambio de estado. Trabaja con varias filas a la vez y toma el usuario de `SESSION_CONTEXT`.
- **Flujo de estados:** cada paso es un SP con su propia transacción y bloquea la fila de la reservación (`UPDLOCK`).

  | De | A | SP | Pantalla |
  |---|---|---|---|
  | Pendiente | Confirmada | `usp_ConfirmarReservacion` (o `usp_RegistrarPago` con Anticipo) | Pagos, Reservaciones |
  | Confirmada | Liquidada | `usp_LiquidarReservacion`: saldo 0 y depósito completo | Pagos |
  | Liquidada | Entregada | `usp_EntregarReservacion`: camioneta y personal (`tt_Personal`) sin traslapes | Entregas › Por entregar |
  | Entregada | Recolectada | `usp_RegistrarRecoleccion`: conteo (`tt_Conteo`) | Entregas › Por recolectar |
  | Recolectada | Cerrada | `usp_CerrarReservacion`: cargos − depósito | Pagos |
  | 1–3 | Cancelada | `usp_CancelarReservacion`: Gerente o Administrador | Pagos, Reservaciones |

- **Dinero:**
  - Saldo: `fn_SaldoReservacion` (total − anticipos − liquidaciones).
  - Depósito en poder de la empresa: `fn_DepositoPagado` (Deposito − DevolucionDeposito).
  - Cargos de recolección: (faltantes + dañadas) × `costo_reposicion`. Se guardan en `Recoleccion.total_cargos` y se cobran al cerrar.
  - Reembolso: `fn_ReembolsoCancelacion`. Devuelve el 100 % de lo pagado con `REEMBOLSO_TOTAL_DIAS` o más de anticipación, el 50 % con `REEMBOLSO_PARCIAL_DIAS` o más y nada con menos; el depósito se devuelve siempre.
- **Inventario al recolectar:** las faltantes bajan `existencia_total` y las dañadas suben `existencia_mantenimiento`.
- **Listas con información extra:** el texto de una `CampoLista` puede llevar datos después de `"  ·  "` (dos espacios, punto medio, dos espacios), por ejemplo "Silla  ·  15 disp.". `EditorDetalle` guarda en el renglón solo lo que va antes.

## Permisos en la base de datos

- Cada perfil tiene un rol de base de datos: `rol_admin`, `rol_gerente`, `rol_ventas` y `rol_almacen`. El usuario `eventia_*` de cada perfil es miembro de su rol.
- `10_Seguridad.sql` concede los permisos **al rol**, nunca al usuario, con una tabla (objeto, grupo) que sigue la matriz de secciones. Al correrlo:
  - retira con `REVOKE` cualquier permiso directo que tenga un usuario;
  - aplica los `DENY` de respaldo: precio de renta para Ventas y Almacén, auditoría inmutable, ningún DELETE (bajas lógicas) y el hash de las contraseñas oculto;
  - termina con una demostración `EXECUTE AS USER` / `REVERT`.
- Los `DENY` sobre tablas no afectan a los SP: dentro de ellos rige el encadenamiento de propiedad (todo es de `dbo`).
- Un objeto nuevo se agrega a la tabla de `07` con su grupo. Ventas ve solo los reportes 2 (`vw_MasRentados`) y 5 (`usp_ReporteClientes`); Seguridad es solo para Administrador.

## Orden de los scripts

En `02_SQL/`, de `01` a `12`; el número ya respeta las dependencias:

| # | Script | Contenido |
|---|---|---|
| 01 | `01_CrearBase.sql` | Borra y crea la base `Eventia` |
| 02 | `02_CrearTablas.sql` | Tablas y datos base |
| 03 | `03_Tipos.sql` | Tipos tabla |
| 04 | `04_Vistas.sql` | Vistas |
| 05 | `05_Funciones.sql` | Funciones (las vistas van antes porque `fn_SaldoReservacion` lee `vw_SaldoReservacion`) |
| 06 | `06_SP_Maestros.sql` | Login, clientes, catálogos, inventario y compras |
| 07 | `07_SP_Reservaciones.sql` | Reservaciones y su flujo |
| 08 | `08_SP_ReportesSeguridad.sql` | Reportes, usuarios y auditoría |
| 09 | `09_Triggers.sql` | Triggers de auditoría e historial |
| 10 | `10_Seguridad.sql` | Logins, roles, GRANT/DENY/REVOKE y demostración |
| 11 | `11_DatosDemo.sql` | Datos y usuarios de prueba |
| 12 | `12_Verificacion.sql` | Comprueba la instalación |

- `07` va casi al final porque sus `GRANT` necesitan que los objetos ya existan; si falta alguno, se detiene y dice cuál.
- `09` va antes que `08` porque los SP usan las funciones.
- Cada script empieza con `SET QUOTED_IDENTIFIER ON`: SQL Server guarda esa opción en cada SP, y uno creado con ella apagada falla al escribir en `Cliente` (tiene un índice filtrado).

## Base de datos (resumen)

- Estados de reservación con ID fijo: 1 Pendiente, 2 Confirmada, 3 Liquidada, 4 Entregada, 5 Recolectada, 6 Cerrada, 7 Cancelada. `aparta_inventario` y `es_final` indican su comportamiento.
- `Configuracion` guarda parámetros: `ANTICIPO_MIN_PCT`, `DESCUENTO_SIN_AUT_PCT`, `DEPOSITO_PCT`, `REEMBOLSO_TOTAL_DIAS`, `REEMBOLSO_PARCIAL_DIAS`.
- Totales e importes son columnas calculadas: nunca se envían desde la app.
- Una reservación ocupa inventario de `fecha_entrega` a `fecha_recoleccion`.

## Seguridad

- Roles de la app: Administrador, Gerente, Ventas, Almacén (tabla `Rol`, relación `UsuarioRol`).
- Un login de SQL Server por perfil: `eventia_admin`, `eventia_gerente`, `eventia_ventas`, `eventia_almacen`, más `eventia_login`, que solo puede ejecutar `usp_IniciarSesion`.
- Tras iniciar sesión, `Db` usa la cadena del perfil y ejecuta `sp_set_session_context 'id_usuario'` en cada conexión para que los triggers de auditoría sepan quién hizo el cambio.
- El menú muestra solo las secciones del perfil:

| Sección | Ventas | Almacén | Gerente | Administrador |
|---|:-:|:-:|:-:|:-:|
| Inicio | ✓ | ✓ | ✓ | ✓ |
| Reservaciones, Clientes | ✓ | | ✓ | ✓ |
| Pagos | ✓ | | ✓ | ✓ |
| Entregas, Inventario | consulta | ✓ | ✓ | ✓ |
| Compras, Catálogos | | | ✓ | ✓ |
| Reportes | limitado | | ✓ | ✓ |
| Seguridad y auditoría | | | | ✓ |

## Forma de trabajar

- Antes de escribir código, lee los archivos relacionados y los scripts SQL.
- Cuando necesites un objeto de base de datos que no existe (vista, función, SP, tipo tabla), créalo en el script que corresponde de `02_SQL/` (`04_Vistas.sql`, `05_Funciones.sql`, `06`–`08` según el área, etc.) y dale permiso en `10_Seguridad.sql`, con su comentario de para qué sirve.
- Al terminar cada tarea: compila, explica qué cambiaste y qué falta probar en SQL Server.