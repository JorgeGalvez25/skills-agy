<#
.SYNOPSIS
  Compila la demo que preparó New-DemoFormulario.ps1 (Delphi) o New-DemoWinForms.ps1 (C#), la
  ejecuta y guarda la captura de la ventana viva en PNG (incluye la barra de título de Windows y
  sus íconos reales).

.DESCRIPTION
  Compila en la misma carpeta de la demo DEMO.dpr con dcc32 o DEMO.csproj con MSBuild (no es un
  módulo del proyecto: no se compila en las rutas del proyecto ni se empaca). Ejecuta DEMO.exe,
  espera la ventana, la captura con PrintWindow recortada al marco visible (DWM) y cierra el programa.

.PARAMETER Carpeta
  Carpeta de la demo (DEMO.dpr o DEMO.csproj).
.PARAMETER Salida
  Ruta del .png.
.PARAMETER Clase
  Clase de la ventana a capturar. Por omisión, en Delphi la del formulario del DFM y en C# la
  ventana principal. P. ej. 'TMessageForm' para un MessageDlg de Delphi o '#32770' para un
  MessageBox de .NET que la demo abra al cargar.
.PARAMETER Rutas
  Delphi: carpetas de unidades de terceros (-U de dcc32) para las clases que se conservaron.
  Por omisión, la ruta de bibliotecas (Search Path) del IDE de Delphi 7 del equipo.
.PARAMETER Marcar
  Nombres de los controles que se señalan con una flecha roja (botón nuevo, dato que se quiere
  resaltar): el nombre del componente en el DFM o del control en el Designer.cs, con @lado opcional
  (derecha, izquierda, abajo, arriba) si la flecha debe llegar por ese lado. Solo controles de la
  forma de la demo, no de un diálogo abierto con -Clase.
.PARAMETER Espera
  Milisegundos que se espera tras aparecer la ventana, antes de capturar.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Carpeta,
  [Parameter(Mandatory)][string]$Salida,
  [string]$Clase,
  [string[]]$Rutas = @(),
  [string[]]$Marcar = @(),
  [int]$Espera = 1500,
  [string]$Delphi = "${env:ProgramFiles(x86)}\Borland\Delphi7"
)
$ErrorActionPreference = 'Stop'
$Carpeta = (Resolve-Path $Carpeta).Path
$Salida = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Salida)

$exe = Join-Path $Carpeta 'DEMO.exe'
Remove-Item $exe -ErrorAction SilentlyContinue
if (Test-Path (Join-Path $Carpeta 'DEMO.csproj')) {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $msbuild = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
  if (-not $msbuild) { throw 'No se encontró MSBuild (Visual Studio o Build Tools).' }
  $compila = & $msbuild (Join-Path $Carpeta 'DEMO.csproj') -nologo -v:m -p:Configuration=Debug 2>&1
} else {
  if (-not $Clase) {
    $primera = [IO.File]::ReadLines((Join-Path $Carpeta 'UDEMO.dfm')) | Select-Object -First 1
    if ($primera -notmatch '^object \w+: (\w+)') { throw 'No se pudo leer la clase del formulario de UDEMO.dfm.' }
    $Clase = $Matches[1]
  }
  $dcc = Join-Path $Delphi 'bin\dcc32.exe'
  if (-not (Test-Path $dcc)) { throw "No se encontró dcc32: $dcc" }
  $opc = @('-Q', '-B', '-N.', '-E.')
  if (-not $Rutas) {
    # Por omisión, la ruta de bibliotecas del IDE (Tools > Environment Options > Library).
    $sp = (Get-ItemProperty 'HKCU:\Software\Borland\Delphi\7.0\Library' -ErrorAction SilentlyContinue).'Search Path'
    $Rutas = @("$sp" -split ';' | ForEach-Object { $_ -replace '\$\(Delphi\)', $Delphi -replace '\$\(ProgramFiles\)', ${env:ProgramFiles(x86)} } |
      Where-Object { $_ -and $_ -notmatch '\$\(' -and (Test-Path -LiteralPath $_) })
  }
  if ($Rutas) { $opc += "-U$($Rutas -join ';')" }
  Push-Location $Carpeta
  try { $compila = & $dcc @opc 'DEMO.dpr' 2>&1 } finally { Pop-Location }
}
if (-not (Test-Path $exe)) { $compila | Write-Host; throw 'La demo no compiló (errores arriba).' }

Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Runtime.InteropServices; using System.Drawing;
public class CapturaVentana {
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
  delegate bool EnumProc(IntPtr h, IntPtr p);
  // Primera ventana visible del proceso (orden Z) con la clase indicada, o cualquiera si clase es null.
  public static IntPtr Buscar(int proceso, string clase) {
    IntPtr r = IntPtr.Zero;
    EnumWindows((h, p) => {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid != proceso || !IsWindowVisible(h)) return true;
      var sb = new System.Text.StringBuilder(256); GetClassName(h, sb, 256);
      if (clase != null && sb.ToString() != clase) return true;
      r = h; return false;
    }, IntPtr.Zero);
    return r;
  }
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int s);
  [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint t, out IntPtr r);
  struct RECT { public int L, T, R, B; }
  // Pide a la demo que escriba marcas.txt y devuelve ancho de la ventana y desplazamiento del marco visible.
  public static int[] PedirMarcas(IntPtr h) {
    IntPtr x; SendMessageTimeout(h, 0x0400 + 77, IntPtr.Zero, IntPtr.Zero, 2, 5000, out x);
    RECT w, d; GetWindowRect(h, out w);
    if (DwmGetWindowAttribute(h, 9, out d, 16) != 0) d = w;
    return new int[] { w.R - w.L, d.L - w.L, d.T - w.T };
  }
  public static void Guardar(IntPtr h, string archivo) {
    RECT w, d; GetWindowRect(h, out w);
    if (DwmGetWindowAttribute(h, 9, out d, 16) != 0) d = w;   // 9 = DWMWA_EXTENDED_FRAME_BOUNDS
    using (var b = new Bitmap(w.R - w.L, w.B - w.T)) {
      using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); }   // 2 = PW_RENDERFULLCONTENT
      using (var c = b.Clone(new Rectangle(d.L - w.L, d.T - w.T, d.R - d.L, d.B - d.T), b.PixelFormat)) c.Save(archivo, System.Drawing.Imaging.ImageFormat.Png);
    }
  }
}
'@
[void][CapturaVentana]::SetProcessDPIAware()
$p = Start-Process $exe -WorkingDirectory $Carpeta -PassThru
try {
  $h = [IntPtr]::Zero
  for ($i = 0; $i -lt 60 -and $h -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 250
    if ($p.HasExited) { throw "La demo se cerró sola (código $($p.ExitCode)); revise FormShow o CargarDatos." }
    if ($Clase) { $h = [CapturaVentana]::Buscar($p.Id, $Clase) }
    else { $p.Refresh(); $h = $p.MainWindowHandle }
  }
  if ($h -eq [IntPtr]::Zero) { throw "No apareció la ventana$(if ($Clase) { " de clase $Clase" })." }
  Start-Sleep -Milliseconds $Espera
  [void][CapturaVentana]::SetForegroundWindow($h)
  Start-Sleep -Milliseconds 500
  New-Item -ItemType Directory -Force -Path (Split-Path $Salida -Parent) | Out-Null
  $arch = Join-Path $Carpeta 'marcas.txt'
  Remove-Item $arch -ErrorAction SilentlyContinue
  $v = [CapturaVentana]::PedirMarcas($h)
  [CapturaVentana]::Guardar($h, $Salida)
  Write-Host "Captura guardada: $($Salida)"
  $pos = @{}
  if (Test-Path $arch) {
    # La demo da coordenadas lógicas respecto de la ventana; se pasan a píxeles de la captura (escala y marco visible).
    $lineas = @(Get-Content $arch)
    $f = $v[0] / [double]($lineas[0] -split ';')[1]
    $lineas = foreach ($l in $lineas | Select-Object -Skip 1) {
      $c = $l -split ';'
      $pos[$c[0]] = '{0},{1},{2},{3}' -f [int]([int]$c[1] * $f - $v[1]), [int]([int]$c[2] * $f - $v[2]), [int]([int]$c[3] * $f), [int]([int]$c[4] * $f)
      "$($c[0]);$($pos[$c[0]] -replace ',', ';')"
    }
    Set-Content $arch $lineas
  }
  if ($Marcar) {
    if (-not $pos.Count) { throw 'La ventana no escribió marcas.txt: -Marcar solo aplica a la forma de una demo generada con la versión 2.1 o posterior de la skill.' }
    $rects = foreach ($m in $Marcar -split ',') {   # Desde powershell -File la lista llega como un solo texto.
      $n, $lado = $m -split '@'
      if (-not $pos[$n]) { Write-Warning "No se encontró el control visible '$n'; no se marca."; continue }
      $pos[$n] + $(if ($lado) { ",$lado" })
    }
    if ($rects) { & (Join-Path $PSScriptRoot 'Marcar-Captura.ps1') -Imagen $Salida -Rect $rects }
  }
} finally {
  if (-not $p.HasExited) { Stop-Process $p -Force }
}
