EVENTIA — Renta de mobiliario, audiovisual y servicios para fiestas
Proyecto final de Taller de Bases de Datos
====================================================================

REQUISITOS
----------
- Windows 10 u 11.
- Visual Studio 2022 con la carga de trabajo "Desarrollo de escritorio de .NET"
  y el paquete de destino de .NET Framework 4.7.2.
- SQL Server 2017 o posterior (Express sirve) y SQL Server Management Studio (SSMS).
  La instancia debe aceptar autenticación de SQL Server (ver paso 2).


1. INSTALAR LA FUENTE INTER
---------------------------
La interfaz usa Inter. Si no está instalada, la app usa Segoe UI (se ve
bien, pero no igual a las capturas login.jpeg y dash.jpeg).

  1. Descarga Inter desde https://rsms.me/inter/ (botón "Download")
     o desde https://fonts.google.com/specimen/Inter.
  2. Descomprime el .zip.
  3. Entra a la carpeta de fuentes estáticas (static o "Inter Desktop")
     y selecciona Inter-Regular.ttf e Inter-Medium.ttf.
  4. Clic derecho > "Instalar para todos los usuarios".
  5. Cierra y vuelve a abrir Eventia (la fuente se lee al iniciar).


2. PREPARAR SQL SERVER
----------------------
La app entra con un login de SQL Server por perfil, así que la instancia
debe tener activada la autenticación mixta:

  1. En SSMS: clic derecho sobre el servidor > Propiedades > Seguridad.
  2. Elige "Modo de autenticación de SQL Server y de Windows".
  3. Reinicia el servicio de SQL Server (clic derecho sobre el servidor
     > Reiniciar, o desde "Servicios" de Windows).

Para ejecutar los scripts necesitas un usuario con permiso para crear
bases y logins (sysadmin; tu usuario de Windows suele serlo en una
instalación local).


3. EJECUTAR LOS SCRIPTS (carpeta 02_SQL, en orden 01 → 16)
---------------------------------------------------------
ATENCIÓN: 01_CrearBase.sql BORRA la base Eventia si ya existe y la crea
de nuevo vacía.

  01_CrearBase.sql             Crea la base Eventia
  02_CrearTablas.sql           Tablas, restricciones y datos base
  03_Tipos.sql                 Tipos tabla (detalles que se envían a los SP)
  04_Vistas.sql                Vistas
  05_Funciones.sql             Funciones
  06_SP_Maestros.sql           SP: sesión, clientes, catálogos, inventario, compras
  07_SP_Reservaciones.sql      SP: reservaciones, pagos, entregas, recolección, cancelación
  08_SP_ReportesSeguridad.sql  SP: reportes, usuarios y auditoría
  09_Triggers.sql              Triggers de auditoría e historial de estados
  10_Seguridad.sql             Logins, roles, GRANT/DENY/REVOKE y demostración
  11_DatosDemo.sql             Datos y usuarios de prueba
  12_Verificacion.sql          Comprueba que todo quedó instalado
  13_Alter_Constraints.sql     8 ALTER TABLE que conservan los datos
  14_Consultas.sql             26 consultas de la Unidad 2 (solo lee)
  15_Pruebas.sql               25 casos de prueba; todos se deshacen
  16_DemoRollback.sql          Demostración: anticipo + subtotal en 0 → ROLLBACK

Opción A — SSMS: abre cada archivo en orden y presiona F5. 12_Verificacion.sql
debe imprimir "Verificación completa" y 15_Pruebas.sql "25 de 25".

Opción B — consola (cmd), desde la carpeta del proyecto:

  for %f in (02_SQL\*.sql) do sqlcmd -S localhost -E -C -b -f 65001 -i "%f"

  (Cambia "localhost" por tu instancia, por ejemplo localhost\SQLEXPRESS.
   -E usa tu usuario de Windows; -f 65001 lee los archivos como UTF-8.)

Los scripts 03 a 15 se pueden volver a ejecutar sin borrar nada, menos
13_Alter_Constraints.sql, que se ejecuta una sola vez.
11_DatosDemo.sql calcula las fechas de las reservaciones de ejemplo a
partir del día en que se ejecuta; vuelve a correr 01 a 15 para tener
datos "frescos".


4. CONFIGURAR appsettings.json
------------------------------
Archivo: Eventia\appsettings.json (se copia junto al .exe al compilar).
Tiene una cadena de conexión por perfil; la app elige la del rol del
usuario que inicia sesión:

  "login"    eventia_login     solo puede validar usuario y contraseña
  "admin"    eventia_admin
  "gerente"  eventia_gerente
  "ventas"   eventia_ventas
  "almacen"  eventia_almacen

Ajusta en las cinco:
  - Server=   el nombre de tu instancia (localhost, localhost\SQLEXPRESS, .\SQLEXPRESS…).
  - Password= debe ser la misma que 10_Seguridad.sql le puso a cada login.

Contraseñas que trae 10_Seguridad.sql (cámbialas en el script y en
appsettings.json antes de entregar o instalar en otra máquina):

  eventia_login    Eventia.Login#2026
  eventia_admin    Eventia.Admin#2026
  eventia_gerente  Eventia.Gerente#2026
  eventia_ventas   Eventia.Ventas#2026
  eventia_almacen  Eventia.Almacen#2026


5. COMPILAR Y EJECUTAR
----------------------
  1. Abre Eventia.slnx en Visual Studio 2022.
  2. Compila (Ctrl+Mayús+B). Visual Studio descarga Microsoft.Data.SqlClient.
  3. Ejecuta con F5. En la lista de inicio, el perfil "Galería (Debug)"
     abre una ventana con todos los controles visuales para revisarlos.


6. USUARIOS DE PRUEBA (los crea 11_DatosDemo.sql)
-------------------------------------------------
Contraseña de todos: Eventia2026

  Usuario     Perfil          Qué puede hacer
  ---------   -------------   ----------------------------------------------
  admin1      Administrador   Todo, incluida Seguridad (usuarios y auditoría)
  gerente1    Gerente         Todo menos Seguridad; ajusta precios, cancela,
                              autoriza descuentos mayores al 10 %, compras
  vendedor1   Ventas          Clientes, reservaciones y pagos; consulta
                              Entregas e Inventario; reportes 2 y 5
  almacen1    Almacén         Entregas (camioneta, personal, recolección)
                              e Inventario
  inactivo1   Ventas          Usuario desactivado: debe rechazarse

Datos de ejemplo para recorrer el flujo completo:
  EV-DEMO-0004  Pendiente    → registrar anticipo (Pagos o Reservaciones)
  EV-DEMO-0001  Confirmada   → liquidar saldo y depósito, luego Liquidar
  EV-DEMO-0003  Liquidada    → Entregas › Por entregar
  EV-DEMO-0006  Entregada    → Entregas › Por recolectar, luego Cerrar en Pagos
  EV-DEMO-0005  Cancelada

El resto (EV-DEMO-0007 a 0040 y CO-DEMO-0001 a 0010) da volumen para
consultas y reportes, con eventos en varios meses. Incluye a propósito
clientes sin reservaciones, artículos sin rentar, registros inactivos y
valores límite. 12_Verificacion.sql muestra el conteo por tabla contra
el mínimo.


7. DOCUMENTACIÓN (carpeta Docs)
-------------------------------
  DocumentoTecnico.pdf    Diseño, reglas, objetos SQL, transacciones y arquitectura
  ManualUsuario.pdf       Uso de cada sección
  CasosPrueba.pdf         Resultados y evidencia de las pruebas
  DER.jpg, DiccionarioDatos.pdf, MatrizPermisos.pdf


8. SI ALGO FALLA
----------------
- "Login failed for user 'eventia_login'": falta la autenticación mixta
  (paso 2) o la contraseña de appsettings.json no coincide con la del script.
- "Cannot open database Eventia": no se ejecutó 01_CrearBase.sql o el
  nombre de la instancia en Server= es otro.
- La app muestra "No se pudo completar la operación": el detalle técnico
  se guarda en %LOCALAPPDATA%\Eventia\errores.log (pégalo en el
  Explorador de archivos) y en la ventana Salida de Visual Studio.
- Para revisar la instalación en cualquier momento, ejecuta
  12_Verificacion.sql.
