<#
.SYNOPSIS
  Captura en PNG una página web (maqueta HTML con el marcado y los estilos reales del sitio, o una
  URL) con Microsoft Edge sin ventana.

.PARAMETER Pagina
  Archivo .html de la maqueta o URL (http/https).
.PARAMETER Raiz
  Carpeta raíz del sitio extraído. Con ella la maqueta se sirve por HTTP local (python -m http.server),
  para que funcionen las rutas absolutas (/css/...) y las que empiezan con // (fuentes, CDN),
  que en file:// no se resuelven.
.PARAMETER Salida
  Ruta del .png.
.PARAMETER Ancho
  Ancho de la ventana del navegador en píxeles.
.PARAMETER Alto
  Alto en píxeles. Lo que no quepa queda fuera de la captura: súbalo para páginas largas.
.PARAMETER Marcar
  Selectores CSS de los elementos que se señalan con una flecha roja (p. ej. '#btnNuevo'), con
  @lado opcional (derecha, izquierda, abajo, arriba) si la flecha debe llegar por ese lado.
  Solo con una maqueta local, no con una URL.
.PARAMETER Espera
  Milisegundos de ejecución de scripts antes de capturar (carga de estilos, fuentes y JS de la maqueta).
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Pagina,
  [Parameter(Mandatory)][string]$Salida,
  [string]$Raiz,
  [int]$Ancho = 1366,
  [int]$Alto = 768,
  [int]$Espera = 2000,
  [string[]]$Marcar = @(),
  [string]$Edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Edge)) { throw "No se encontró Microsoft Edge: $Edge" }
$servidor = $null
if ($Pagina -match '^https?://') { $url = $Pagina }
elseif ($Raiz) {
  $Raiz = (Resolve-Path $Raiz).Path
  $rel = (Resolve-Path $Pagina).Path.Substring($Raiz.Length).TrimStart('\') -replace '\\', '/'
  $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $l.Start(); $puerto = $l.LocalEndpoint.Port; $l.Stop()
  $servidor = Start-Process python -ArgumentList '-m', 'http.server', $puerto, '--bind', '127.0.0.1', '--directory', "`"$Raiz`"" -PassThru -WindowStyle Hidden
  Start-Sleep -Milliseconds 800
  $url = "http://127.0.0.1:$puerto/$([Uri]::EscapeUriString($rel))"
} else { $url = ([Uri](Resolve-Path $Pagina).Path).AbsoluteUri }
$Salida = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Salida)
New-Item -ItemType Directory -Force -Path (Split-Path $Salida -Parent) | Out-Null
Remove-Item $Salida -ErrorAction SilentlyContinue

# Perfil aparte para no chocar con el Edge abierto del usuario.
$perfil = Join-Path $env:TEMP 'mtto-capturas-edge'
$arg = @('--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-first-run', '--force-device-scale-factor=1',
  "--user-data-dir=`"$perfil`"", "--window-size=$Ancho,$Alto", "--virtual-time-budget=$Espera")
$rects = @()
try {
  if ($Marcar) {
    $Marcar = $Marcar -split ','   # Desde powershell -File la lista llega como un solo texto.
    # Copia de la maqueta en su misma carpeta que escribe en el DOM la posición de cada selector; se lee con --dump-dom.
    if ($Pagina -match '^https?://') { throw '-Marcar requiere una maqueta local, no una URL.' }
    $lat = [Text.Encoding]::GetEncoding(28591)   # Conserva los bytes de la maqueta sin importar su codificación.
    $orig = (Resolve-Path $Pagina).Path
    $nombre = '__marcas_' + (Split-Path $orig -Leaf)
    $copia = Join-Path (Split-Path $orig -Parent) $nombre
    $sel = ($Marcar | ForEach-Object { "'" + (($_ -split '@')[0] -replace "'", "\'") + "'" }) -join ','
    $js = "<script>addEventListener('load',function(){setTimeout(function(){var o=[$sel].map(function(q){var e=document.querySelector(q);" +
      "if(!e)return'';var r=e.getBoundingClientRect();return[r.left,r.top,r.width,r.height].map(Math.round).join(',')});" +
      "var p=document.createElement('pre');p.id='__marcas';p.textContent=o.join('|');document.body.appendChild(p)},$([Math]::Max(0, $Espera - 300)))});</script>"
    $html = $lat.GetString([IO.File]::ReadAllBytes($orig))
    $i = $html.ToLower().LastIndexOf('</body>')
    $html = if ($i -ge 0) { $html.Insert($i, $js) } else { $html + $js }
    [IO.File]::WriteAllBytes($copia, $lat.GetBytes($html))
    $urlCopia = $url.Substring(0, $url.LastIndexOf('/') + 1) + [Uri]::EscapeDataString($nombre)
    $dom = Join-Path $env:TEMP "__marcas_$PID.html"
    try {
      Start-Process $Edge -ArgumentList ($arg + '--dump-dom', "`"$urlCopia`"") -Wait -WindowStyle Hidden -RedirectStandardOutput $dom
      $txt = [IO.File]::ReadAllText($dom)
    } finally { Remove-Item $copia, $dom -ErrorAction SilentlyContinue }
    if ($txt -notmatch '<pre id="__marcas">([^<]*)</pre>') { throw 'No se pudo leer la posición de los elementos a marcar.' }
    $pos = $Matches[1] -split '\|'
    $rects = for ($k = 0; $k -lt $Marcar.Count; $k++) {
      if (-not $pos[$k]) { Write-Warning "No se encontró el elemento '$($Marcar[$k])'; no se marca."; continue }
      $pos[$k] + $(if ($Marcar[$k] -match '@(\w+)$') { ",$($Matches[1])" })
    }
  }
  Start-Process $Edge -ArgumentList ($arg + "--screenshot=`"$Salida`"", "`"$url`"") -Wait -WindowStyle Hidden
} finally { if ($servidor -and -not $servidor.HasExited) { Stop-Process $servidor -Force } }
if (-not (Test-Path $Salida)) { throw 'Edge no generó la captura.' }
Write-Host "Captura guardada: $Salida"
if ($rects) { & (Join-Path $PSScriptRoot 'Marcar-Captura.ps1') -Imagen $Salida -Rect $rects }
