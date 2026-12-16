---
name: mtto-capturas
description: Genera capturas de pantalla reales de pantallas "en funcionamiento" sin instalar ni configurar el sistema, para sistemas Delphi 7, C# (WinForms), Web (ASP.NET, Razor, HTML/JS) y Android (Jetpack Compose o layouts XML: POSAndroid/Fueling, TabletAndroid). En Delphi y C# compila un programa de demostración que carga el diseño real de la punta de la rama (DFM, o Designer.cs y .resx), lo llena con datos simulados verosímiles y captura la ventana viva (íconos, imágenes y barra de título reales); en Web arma una maqueta HTML con el marcado, CSS, JS e imágenes reales del sitio y la captura con Edge; en Android compila una DemoActivity que dibuja la pantalla real (Composable o layout XML) con datos simulados y la captura en un emulador del tamaño del equipo. Sirve para llenar los [CAPTURA: …] del informe de /mtto-docu, para manuales o para mostrar un cambio a soporte. Usar cuando digan "/mtto-capturas", "genera las capturas del TT", "saca la captura del formulario/de la página", "llena las capturas del informe" o pidan una imagen de cómo se ve una pantalla Delphi, C#, web o Android (Fueling, Tablet) con datos.
argument-hint: "<ruta del repo> [rama|commit] [formularios/páginas… | informe.json]"
---

# Capturas de pantallas Delphi, C#, Web y Android (/mtto-capturas)

**Versión: 2.3 (15/12/2026)** · Responsable: jefe del departamento de mantenimiento.

> Cambios de la 2.3: apps Android (Jetpack Compose y layouts XML) con `New-DemoAndroid.ps1` y `Capturar-Android.ps1`, en un emulador del tamaño del equipo.
>
> Cambios de la 2.2: formularios que el sistema muestra sin barra de título (`-SinBorde`), posiciones corregidas cuando el DFM se guardó con la forma desplazada, datasets con campos persistentes convertidos en `TClientDataSet` con sus formatos y revisión de que las rejillas muestren todos sus datos.
>
> Cambios de la 2.1: flechas rojas que señalan un botón u opción nueva o un dato que se quiere resaltar (`-Marcar` y `Marcar-Captura.ps1`).
>
> Cambios de la 2.0: soporte para formularios C# WinForms (`New-DemoWinForms.ps1` + MSBuild) y páginas web (maqueta HTML + `Capturar-Web.ps1` con Edge). `Capturar-Formulario.ps1` compila Delphi o C# según la demo y busca la ventana dentro del proceso de la demo.

Produce una captura PNG por pantalla (o por estado de una pantalla) que no se distingue de la del sistema real,
porque **es** el diseño real dibujado por su propio motor (VCL, WinForms, el navegador con el CSS del sitio o Android): solo cambian los datos, que son simulados.

**Carpeta de la skill** (`$CAP`): `$env:USERPROFILE\.gemini\config\skills\mtto-capturas`. Scripts en `$CAP\scripts`.

## Reglas

1. **Solo lectura sobre los repositorios**: los fuentes se leen de la punta con `git show`/`git archive` (los scripts lo hacen con `-Repo`/`-Tip`). Sin checkout ni ediciones; lo que se ajusta (quitar eventos, maqueta) se hace en la copia de la carpeta de trabajo.
2. **La demo no es un módulo del proyecto**: se compila en su carpeta de trabajo, nunca en las rutas del proyecto (`.dof`, `bin\Debug`), y **no se empaca en `.rar`**. Dilo en la entrega.
3. **Datos inventados pero verosímiles y coherentes** (importe = litros × precio, fechas recientes, folios consecutivos). Sin RFC, nombres de personas, correos ni teléfonos reales; usa nombres genéricos ("CLIENTE MOSTRADOR", "ESTACIÓN DEMO", usuario "ADMIN").
4. Se captura lo que entrega la rama: fuentes de la **punta de la rama** (`tip`), no de la copia de trabajo, salvo que pidan lo contrario.
5. No modifiques el diseño para que "se vea mejor": posiciones, tamaños, fuentes, colores, clases CSS y estilos quedan como en el original. Si un dato simulado no cabe, usa uno más corto; si el original también recorta el contenido, la captura lo muestra igual.
6. **La ventana se ve como en producción**, no como en el diseñador: con o sin barra de título, maximizada o incrustada, según la muestre el sistema (paso 1).

## Requisitos

- **Delphi 7**: `C:\Program Files (x86)\Borland\Delphi7` (o `-Delphi <ruta>`). Si el módulo es de otra versión de Delphi (`.dproj`, propiedades `Explicit*` en el DFM), no aplica: deja el marcador para pegar a mano.
- **C# WinForms**: Visual Studio o Build Tools con MSBuild (se localiza con `vswhere`) y el paquete de destino de .NET Framework 4.8. La demo se compila para 4.8 aunque el proyecto sea 3.5/4.x: WinForms dibuja igual.
- **Web**: Microsoft Edge (`msedge.exe`) y Python (para servir la maqueta por HTTP local con `-Raiz`).
- **Android**: SDK en `%LOCALAPPDATA%\Android\Sdk` con el emulador y una imagen de sistema x86_64 (`system-images\…`), y un JDK 17 o 21 (`JAVA_HOME` o descomprimido en `~\.jdks`). El JDK de Android Studio puede ser más nuevo de lo que acepta Gradle 8; el script lo descarta solo. La primera compilación descarga Gradle y las dependencias (varios minutos).
- Sesión de escritorio abierta (Delphi y C#: la ventana debe mostrarse) y `powershell.exe` 5.1 (el `Add-Type` con `System.Drawing` falla en PowerShell 7).
- Ejecutar scripts desde `run_command`: `& "<script>" <parámetros>` (o `powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<script>" <parámetros>`).

## Entrada

- `<ruta del repo>` y la rama o commit (`tip`). Si viene de `/mtto-docu`, usa el `tip` de `%TEMP%\InformesTT\TT#####\resumen.json`.
- Qué capturar: una lista de pantallas (Delphi: unidad o clase, p. ej. `UDISGATEWAY` / `TFDISGATEWAY`; C#: el `.cs` o la clase del formulario; Web: la página `.aspx`/`.cshtml`/`.html` o su ruta en el sitio) o el `informe.json` de `/mtto-docu`; en ese caso, un paso del `detalle` = una captura (el campo `captura` dice qué debe verse).
- Carpeta de trabajo: `%TEMP%\InformesTT\TT#####\capturas\` si hay TT; si no, el scratchpad de la sesión.

## Paso 1. Identificar la tecnología y ubicar cada pantalla

| Tecnología | Se reconoce por | Se ubica |
|---|---|---|
| Delphi 7 | `.dpr`, `.dof`, `.dfm` | `.dfm` y `.pas` del formulario y el `.res` del proyecto principal que lo usa (el `.dpr` que lista la unidad, p. ej. `PDISMENU.res`) para el ícono real. Si viene de una opción de menú, busca el caption en `U???MENU.dfm` y sigue al `Create`/`ShowModal` en el `.pas`. |
| C# WinForms | `.csproj` con `<OutputType>WinExe`, `<Forma>.Designer.cs` | `.cs` del formulario (con su `.Designer.cs` y `.resx`). Desde un menú, sigue el `ToolStripMenuItem` o botón del formulario principal a su `new FrmX()`/`ShowDialog`. |
| Web | `.aspx`/`.Master`/`.ascx`, `.cshtml`/`_Layout`, `.html` + JS, `Web.config`, `package.json` | La página, su página maestra o layout, los controles de usuario que incluye y la carpeta raíz del sitio (la del `Web.config`/`.csproj` web o la que sirve los estáticos). |
| Android Compose | `build.gradle(.kts)` con `compose = true`, funciones `@Composable` | La función de la pantalla (p. ej. `HomeScreen`), su ruta en el `NavHost` (`navigation\…`) y el `ViewModel` que le da los datos. |
| Android XML | `res\layout\*.xml`, `Activity`/`Fragment` con `setContentView`/`inflate` | El layout, los que incluye (`<include>`, `inflate` de celdas de rejilla o lista) y el código que lo llena (`Fragment`, `Adapter`). |

Por cada captura define **el estado que debe mostrarse**: qué pestaña, qué registro, qué campo nuevo lleno, qué mensaje.
Define también si lleva **flecha roja** (ver "Flechas") y a qué control.
Varias capturas de la misma pantalla con distinto estado comparten fuentes: genera una carpeta (o una maqueta) por estado (`FDISGATEWAY_1`, `FDISGATEWAY_2`).

**Cómo la muestra el sistema.** Sigue el código que la abre (el `Create`/`ShowModal` del menú o de la forma que la llama, y su `FormCreate`/`FormShow`) y anota lo que cambia en tiempo de ejecución:

- **Incrustada en otra forma** (`f.Parent := …`, `BorderStyle := bsNone`, `Align := alClient`; p. ej. el Kiosko con `inserta_forma2`) o `BorderStyle := bsNone` por código: no lleva barra de título. Delphi: `-SinBorde` en `New-DemoFormulario.ps1`. C#: con `TopLevel = false` o `FormBorderStyle = None` por código, pon `FormBorderStyle = FormBorderStyle.None` en `CargarDatos`. Si el DFM o el `Designer.cs` ya lo traen, no hace falta nada.
- `WindowState := wsMaximized`, posiciones o tamaños que el código cambia, controles que oculta o muestra: se reproducen en la demo (Delphi: `FormShow`; C#: `CargarDatos`).

Lee el código original (Delphi: `.pas`; C#: el `.cs` y los métodos que llenan la forma; Web: el code-behind `.aspx.cs`, el controlador o el JS que llena la página) para ver **cómo llena la pantalla el sistema** en ese estado: formatos, textos, colores, íconos, controles visibles u ocultos. Los datos simulados reproducen exactamente eso.

## Paso 2A. Delphi 7

**Preparar la demo**

```powershell
& "$CAP\scripts\New-DemoFormulario.ps1" -Repo "<repo>" -Tip <tip> -Dfm <ruta\UNIDAD.dfm> -Res <ruta\PROYECTO.res> -Carpeta "<trabajo>\<Forma>" [-SinBorde]
```

Genera `UDEMO.dfm` (DFM limpio), `UDEMO.pas` (misma clase y campos, con `FormShow` vacío), `DEMO.dpr` y `DEMO.res`.
El script quita los componentes que no son VCL estándar (consultas, tablas, bases de datos, sockets, componentes de terceros), los eventos `On*` y las referencias a otros módulos (`DataSource = DMCONS.DSQ…`), y lista lo que quitó, con `(VISUAL)` en los que se dibujan en la forma. Si el DFM se guardó con la forma desplazada (`VertScrollBar.Position`), regresa los controles a su posición real; si no, la parte superior saldría recortada. También lista las unidades no estándar del `uses` del formulario original. Revisa esa lista:

- **No visual** (TQuery, TTable, TIBDatabase, sockets, tray icon…): se ignora; sus datos se simulan en `FormShow`.
- **Visual**: conserva todos los que se vean en la captura (teclados, rejillas, etiquetas, botones de terceros: p. ej. `TKeyboard`, `TwwDBGrid`, `TRxLabel`). Vuelve a ejecutar con `-Conservar TClase -Usos Unidad`; la unidad suele estar en la lista del `uses` original. Solo se omiten los que no se ven, como las zonas de clic transparentes (`TAMHotSpot`). Si no compila porque falta la biblioteca, avisa que ese control no aparecerá.

Imágenes: el script lee la clase gráfica de cada `Picture.Data`. Las PNG de DevExpress (`TdxPNGImage`) y de `pngimage` agregan su unidad al `uses` por sí solas; si avisa de una clase desconocida, pásale su unidad con `-Usos`. Sin la unidad, Delphi descarta la imagen sin error.

**Datos simulados**: reprodúcelos en `TForma.FormShow` de `UDEMO.pas` con datos fijos: mismos formatos (`FormatFloat`), `ImageIndex`, colores, captions y textos que asigna el código según cada estado. Puedes agregar campos o métodos auxiliares en la sección `private`. Deja el foco y la pestaña como los deja el sistema (`ActivePage`, `SetFocus`).

Rejillas y controles DB: los datasets del DFM con **campos persistentes** (`TQuery`, `TRxMemoryData`, `TIBQuery`…) quedan como `TClientDataSet` con los mismos campos, `DisplayFormat`, `Alignment` y `Size` (el script los lista). Llénalos con `CreateDataSet` y `AppendRecord`, sin cambiar sus propiedades. Un `TStringField` sin `Size` es de 20 caracteres, igual que en el sistema: usa textos que quepan. Los campos de búsqueda (`fkLookup`) quedan como campos de datos.

Si el dataset no tiene campos persistentes, crea un `TClientDataSet` en memoria con los nombres de campo del DFM (`FieldName` de las columnas o `DataField`):

```pascal
CDS := TClientDataSet.Create(Self);
CDS.FieldDefs.Add('NOMBRE', ftString, 20);
CDS.FieldDefs.Add('PRECIOFISICO', ftFloat);
CDS.CreateDataSet;
CDS.AppendRecord(['MAGNA', 23.49]);
CDS.AppendRecord(['PREMIUM', 25.89]);
CDS.First;
DS := TDataSource.Create(Self);
DS.DataSet := CDS;
DBGrid1.DataSource := DS;
TFloatField(CDS.FieldByName('PRECIOFISICO')).DisplayFormat := '#,0.00';
```

Un diálogo (`MessageDlg`, otra forma modal): ábrelo desde un `TTimer` creado en `FormShow` (intervalo ~300 ms, se desactiva al disparar) y captura con `-Clase TMessageForm` o la clase de esa forma.

Sigue en el paso 3.

## Paso 2B. C# WinForms

**Preparar la demo**

```powershell
& "$CAP\scripts\New-DemoWinForms.ps1" -Repo "<repo>" -Tip <tip> -Forma <ruta\FrmX.cs> -Carpeta "<trabajo>\<Forma>" [-Incluir <ruta\Control.cs>,…] [-Referencias <dll>,…]
```

Extrae la carpeta del proyecto a `<trabajo>\<Forma>\src` y genera `DEMO.csproj`. En la copia:

- quita del `Designer.cs` las suscripciones a eventos (`+=`) y los `DataSource = typeof(…)` (tipos de otros proyectos);
- sustituye `FrmX.cs` por uno de demostración: misma clase y base, constructor con `InitializeComponent`, método **`CargarDatos`** (se llama en `OnLoad`) y `Main`. El original queda como `FrmX.original.cs` para consultarlo;
- el `DEMO.csproj` incluye el `.resx` del formulario, `Properties\Resources` del proyecto (imágenes de botones y menús), el ícono de la aplicación y las referencias del `.csproj` original (las de `HintPath` se resuelven contra la copia de trabajo del repo).

El script lista los tipos del `Designer.cs` que no son del framework. Si no compilan:

- **Control de usuario o formulario base del mismo repo**: vuelve a ejecutar con `-Incluir <ruta del .cs>` (se agregan su `.Designer.cs` y `.resx`). Si a su vez depende de lógica del sistema, sustituye en su copia (`src\…`) solo esa lógica, nunca el diseño.
- **Componente de terceros** (DevExpress, Telerik, etc.): pasa su `.dll` con `-Referencias`. Si no está en el equipo, avisa que ese control no aparecerá y quita su creación del `Designer.cs` copiado.

**Datos simulados**: escríbelos en `CargarDatos` del `FrmX.cs` de `src`, reproduciendo lo que hace el original: textos, `ImageIndex`, colores, `Visible`/`Enabled`, pestaña activa (`tabControl.SelectedTab`) y foco (`ActiveControl`). Para `DataGridView` enlazado usa un `DataTable` con los nombres de columna del diseñador (`DataPropertyName`); para no enlazado, `Rows.Add(...)`. Respeta los formatos (`DefaultCellStyle.Format`, `ToString("N2")`, `"dd/MM/yyyy"`). Puedes agregar campos o métodos auxiliares a la clase.

Un diálogo (`MessageBox`, otro formulario modal): ábrelo con un `Timer` de ~300 ms creado en `CargarDatos` (se detiene al disparar) y captura con `-Clase '#32770'` para `MessageBox` o la clase de ventana que corresponda.

Sigue en el paso 3.

## Paso 2C. Web

**Extraer el sitio** de la punta (solo lectura) a la carpeta de trabajo:

```powershell
git -C "<repo>" archive -o "<trabajo>\sitio.tar" <tip> -- <carpeta del sitio>
New-Item -ItemType Directory -Force "<trabajo>\sitio" | Out-Null
& "$env:SystemRoot\System32\tar.exe" -xf "<trabajo>\sitio.tar" -C "<trabajo>\sitio"; Remove-Item "<trabajo>\sitio.tar"
```

**Armar la maqueta** `demo_<Pagina>[_<estado>].html` **en la misma carpeta que la página original** dentro de `<trabajo>\sitio\…`, para que sus rutas relativas a CSS, JS e imágenes funcionen sin cambios. Es el HTML que el servidor entregaría en ese estado:

- **Página maestra o layout**: copia su `<head>` (todos los `<link>` y `<script>`, en el mismo orden) y su estructura (menú, encabezado, pie), con el contenido de la página en el `ContentPlaceHolder`/`@RenderBody()`. Incluye también los scripts que el sitio ejecuta al cargar (p. ej. `Adicional.OnLoad(...)`): hay sitios que ocultan el `body` por CSS y lo muestran desde JS.
- **Controles de servidor** como los genera ASP.NET, conservando `id` (con el prefijo `ctl00_<placeholder>_` si el sitio lo usa en su CSS o JS), `CssClass` → `class` y estilos en línea: `asp:Label` → `<span>`, `asp:TextBox` → `<input>`/`<textarea>`, `asp:DropDownList` → `<select>`, `asp:Button` → `<input type="submit">`, `asp:CheckBox` → `<input type="checkbox">` + `<label>`, `asp:Panel` → `<div>`, `asp:HyperLink` → `<a>`, `asp:Image` → `<img>`, `asp:GridView` → `<table>` con `HeaderStyle`/`RowStyle`/`AlternatingRowStyle` y el paginador; controles de usuario `.ascx`, con su propio marcado. Razor (`@Html.*`, tag helpers): el HTML que generan. Los `runat="server"` y `<%…%>` no van en la maqueta.
- **Datos que el sistema obtiene del servidor** (code-behind, AJAX, API): escríbelos directamente en el HTML, o en un `<script>` al final que llame a las mismas funciones del sitio que pintan la página (p. ej. el `success` de un `$.ajax`) con datos fijos. Ninguna llamada al servidor debe quedar viva.
- Rutas `~/` → relativas a la raíz del sitio. Con `-Raiz` las rutas absolutas (`/css/...`) y las que empiezan con `//` (fuentes, CDN) funcionan tal cual.
- Si la página es de una SPA que requiere compilación (Angular, React) y la rama no trae lo compilado, esta skill no aplica: deja el marcador.

**Capturar**:

```powershell
& "$CAP\scripts\Capturar-Web.ps1" -Pagina "<trabajo>\sitio\…\demo_<Pagina>.html" -Raiz "<trabajo>\sitio\<carpeta del sitio>" -Salida "<trabajo>\<nombre>.png" [-Ancho 1366] [-Alto 768] [-Espera 2000] [-Marcar '#selector[@lado]',…]
```

Sirve la raíz por HTTP local, abre la maqueta en Edge sin ventana y guarda la captura del área de la página (sin la barra del navegador). Ajusta `-Ancho`/`-Alto` a lo que deba verse: una página larga necesita más alto; un diseño responsivo cambia con el ancho (usa el de un equipo de escritorio salvo que el paso sea para móvil). Sigue en el paso 4.

## Paso 2D. Android (Compose o XML)

**Tamaño del equipo.** La captura se toma en un emulador con la resolución y densidad del equipo real, en su orientación (`android:screenOrientation` del manifiesto). Valores de referencia: Fueling (POSAndroid, terminal de mano vertical) `-Ancho 720 -Alto 1280 -Dpi 320` (360 × 640 dp); Tablet (horizontal) `-Ancho 1280 -Alto 800 -Dpi 160` (1280 × 800 dp). Si conoces el modelo, usa su resolución.

**Preparar la demo**

```powershell
& "$CAP\scripts\New-DemoAndroid.ps1" -Repo "<repo>" -Tip <tip> -Carpeta "<trabajo>\<Demo>" [-Modulo app] [-Tipo Compose|Xml]
```

- **Compose**: extrae el proyecto completo de la punta y agrega en `app\src\debug` una `DemoActivity` (con `@AndroidEntryPoint` si el proyecto usa Hilt). En su función `Pantalla(pantalla)` llama a las mismas funciones `@Composable` del sistema dentro del tema de la app. Si la pantalla recibe un `ViewModel`, pídelo con `hiltViewModel()` y llena su estado con los métodos públicos que usa la app (p. ej. `updateList`, `setSelectedPosition`) o, si no hay, llama a la función hija que recibe los datos (la tarjeta, la lista). Para la navegación, `rememberNavController()`. Ninguna llamada de red debe completarse: si el `init` de un `ViewModel` consulta el servidor, la falla debe quedar oculta o mostrar lo mismo que en operación; si muestra un diálogo de error, dibuja la pantalla sin ese `ViewModel`.
- **XML**: arma un proyecto independiente con la carpeta `res` del módulo y las bibliotecas de vistas del `build.gradle` original (no compila el código del sistema: sirve para proyectos con Gradle antiguo). En `DemoActivity.onCreate` infla el layout (`setContentView(R.layout.…)`), infla las celdas de rejillas y listas con su layout de celda (`item_…`) y llena cada vista como lo hacen el `Fragment` o el `Adapter` del original: textos, formatos (`String.format`), colores por estado, visibilidad. Un `Fragment` que se carga en un contenedor se infla dentro de ese contenedor (`layoutInflater.inflate(R.layout.x, contenedor, true)`).

Cada estado o pantalla es un valor del extra `pantalla` (`"home"`, `"contado"`, `"home_despachando"`). Las barras del sistema van ocultas: la captura es el área de la app.

**Compilar y capturar**

```powershell
& "$CAP\scripts\Capturar-Android.ps1" -Carpeta "<trabajo>\<Demo>" -Pantalla <valor> -Salida "<trabajo>\<nombre>.png" -Ancho 720 -Alto 1280 -Dpi 320 [-Espera 2500] [-SinCompilar] [-Marcar "x,y,ancho,alto[,lado]"] [-Apagar]
```

Compila (`assembleDebug`), crea si falta un AVD `mtto_<ancho>x<alto>_<dpi>`, lo arranca sin ventana (la primera vez tarda 1–3 minutos), instala, abre la pantalla y la captura. El emulador queda encendido para las siguientes capturas; con varias pantallas de la misma demo, compila solo la primera vez y usa `-SinCompilar` en las demás. Si la demo truena, el script muestra la excepción del `logcat`. Apágalo al terminar (`-Apagar` en la última o `adb emu kill`).

Flechas: en píxeles de la captura con `-Marcar` (Compose: 1 dp = `Dpi/160` px).

Sigue en el paso 4.

## Paso 3. Compilar y capturar (Delphi y C#)

```powershell
& "$CAP\scripts\Capturar-Formulario.ps1" -Carpeta "<trabajo>\<Forma>" -Salida "<trabajo>\<nombre>.png" [-Clase TClase|'#32770'] [-Rutas <bibliotecas Delphi>] [-Marcar Control[@lado],…]
```

Compila `DEMO.dpr` con dcc32 o `DEMO.csproj` con MSBuild en la carpeta de la demo, la ejecuta, espera la ventana del proceso (Delphi: la clase del formulario; C#: la ventana principal; con `-Clase`, la de esa clase), la captura con `PrintWindow` recortada al marco visible y cierra el programa. En Delphi, si no se pasa `-Rutas`, compila con la ruta de bibliotecas del IDE del equipo (*Search Path*), donde ya están los componentes de terceros del proyecto. Si no compila, muestra los errores: corrige la demo (Delphi: `UDEMO.pas`, no el DFM; C#: `CargarDatos`, `-Incluir`/`-Referencias` o la copia de un control que depende de lógica del sistema) y repite.

## Flechas

Una flecha roja señala lo que el lector debe ver en la captura. Úsala solo cuando aporte:

- **Botón, opción, campo o columna nueva** que el cambio agrega a la pantalla.
- **Énfasis**: el dato o control del que habla el paso no salta a la vista (un valor dentro de una rejilla llena, una casilla pequeña, el mensaje que antes no aparecía).

No la pongas en todas las capturas ni en lo que ya es evidente (la única pantalla abierta, un diálogo de un solo mensaje). Máximo dos por captura.

- **Delphi y C#**: `-Marcar` con el nombre del control (componente del DFM o control del `Designer.cs`, también un `ToolStripItem`). La demo escribe la posición real de sus controles en `marcas.txt` y la flecha se dibuja ahí, también con escalado de pantalla. Solo controles visibles de la forma de la demo, no de un diálogo abierto con `-Clase`. Las demos generadas antes de la versión 2.1 no escriben `marcas.txt`: vuelve a generarlas.
- **Web**: `-Marcar` con el selector CSS, sin comas (`'#btnTimbrar'`, `'#ctl00_Contenido_gvVentas tr:nth-child(3)'`).
- **Lado**: la flecha llega por la derecha y, si no hay espacio, por la izquierda, abajo o arriba. Si tapa otro control o un dato importante, fíjalo con `@lado` (`btnNuevo@abajo`; lados: `derecha`, `izquierda`, `abajo`, `arriba`). Si no hay espacio, se acorta.
- **Otra área** (una celda de una rejilla, parte de una imagen): después de capturar, `& "$CAP\scripts\Marcar-Captura.ps1" -Imagen "<png>" -Rect "x,y,ancho,alto[,lado]"` en píxeles de la imagen. En Delphi y C#, la carpeta de la demo queda con `marcas.txt`: `Nombre;x;y;ancho;alto` de cada control visible, en píxeles de la última captura.

## Paso 4. Revisar

**Revisa cada PNG** (ábrelo con `read_file`) antes de darlo por bueno: como la muestra el sistema (con o sin barra de título, sin la parte superior recortada), sin controles vacíos que en operación tendrían datos, sin diálogos de excepción, sin página en blanco ni estilos sin cargar, con los datos coherentes y mostrando lo que pide el paso. Si lleva flecha, que señale el control correcto y no tape lo que el paso describe. Hasta 2 correcciones por captura; si sigue mal, repórtalo.

**Rejillas**: cada columna y su valor se deben ver completos. La demo de Delphi ya angosta la columna más ancha de cada `TDBGrid` cuando la suma de las columnas pasa del área visible (bordes y barra vertical), para que la última columna no quede debajo de la barra. Si aun así algún valor queda cortado, revisa que la demo reproduzca el original (campos persistentes, `Size`, formatos) y usa datos más cortos.

## Paso 5. Entrega

- Ruta completa de cada PNG y de la carpeta de cada demo o maqueta.
- Controles o componentes que no se pudieron mostrar, si los hubo, y las fuentes del diseño que no están instaladas en el equipo (Windows las sustituye; p. ej. `Swis721 BT`).
- Recordatorio de que los datos son simulados y que la demo no se empaca (no es un módulo del proyecto).
- **Si viene de `/mtto-docu`**: agrega a cada paso del `informe.json` el campo `"imagen": "<ruta del PNG>"` (deja `captura` como está). `New-InformeDistribuidor.ps1` inserta las imágenes y deja como marcador solo los pasos sin imagen.

## Límites

- **Delphi 7**: cualquier formulario o diálogo con `.dfm`, pestañas de `TPageControl`, menús principales visibles y mensajes con `-Clase`. No cubre formularios con herencia visual (`inherited`) ni vistas previas de QuickReport/FastReport.
- **C# WinForms**: formularios hechos con el diseñador (`Designer.cs`). Con herencia de un formulario base, solo si se incluye el base con `-Incluir`. No cubre WPF, vistas previas de Crystal Reports/ReportViewer ni controles que solo se crean por código en tiempo de ejecución (esos se simulan en `CargarDatos` copiando el código del original).
- **Web**: páginas cuyo HTML final se puede reconstruir del marcado (WebForms, Razor, HTML/JS). No cubre SPA sin compilar, diálogos nativos del navegador (`alert`) ni la barra del navegador.
- **Android**: pantallas Compose cuyo estado se puede llenar sin servidor y layouts XML (también celdas de rejillas y listas, y `Fragment` inflados en su contenedor). No cubre la cámara, el escáner, la impresora ni diálogos del sistema.
- Ninguno cubre menús desplegados ni pantallas de otros sistemas: esos pasos quedan como marcador para pegar a mano.

## Solución de problemas

- **Delphi, "Property X does not exist" al abrir la demo**: el DFM se guardó con otra versión de Delphi o la propiedad es de un componente de terceros; si es de un componente conservado, falta su biblioteca.
- **Delphi, "Class TXxx not found"**: un componente sin nombre en el DFM no genera campo; agrega `RegisterClass(TXxx)` en la sección `initialization` de `UDEMO.pas`.
- **C#, CS0246 "no se encontró el tipo"**: es un control o tipo de otro archivo o ensamblado: `-Incluir` o `-Referencias` (ver paso 2B).
- **C#, `MissingManifestResourceException`**: el `.resx` del formulario o `Properties\Resources.resx` no quedó en el proyecto, o su espacio de nombres difiere del `RootNamespace`; revisa los `EmbeddedResource` de `DEMO.csproj`.
- **La ventana sale en blanco** (Delphi/C#): aumenta `-Espera` (milisegundos antes de capturar).
- **No aparece la ventana**: en Delphi la clase es la del formulario (`TFDISGATEWAY`), no el nombre del componente; para diálogos usa `-Clase`.
- **Web, página en blanco**: el CSS del sitio oculta el `body` (`display:none`) hasta que corre su JS de inicio; falta un `<script>` o la llamada de arranque de la página maestra. Si es carga lenta, aumenta `-Espera`.
- **Web, sin estilos o sin imágenes**: la maqueta no está en la carpeta de la página original o falta `-Raiz`; con rutas `/…` la raíz debe ser la del sitio.
