<#
.SYNOPSIS
  Dibuja en una captura PNG una flecha roja que señala un área (un botón nuevo, un campo, un dato
  que se quiere resaltar).

.DESCRIPTION
  La flecha apunta al centro del lado del área que tenga espacio libre (se prueba en este orden:
  derecha, izquierda, abajo y arriba, o solo el lado indicado) y lleva un contorno blanco para verse sobre cualquier fondo.
  Modifica el PNG en su lugar. Capturar-Formulario.ps1 y Capturar-Web.ps1 lo usan con -Marcar.

.PARAMETER Imagen
  Ruta del .png.
.PARAMETER Rect
  Una o varias áreas en píxeles de la imagen: "x,y,ancho,alto[,lado]". El lado opcional (derecha,
  izquierda, abajo o arriba) fija de dónde llega la flecha, para no tapar otro control.
.PARAMETER Largo
  Largo de la flecha en píxeles.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Imagen,
  [Parameter(Mandatory)][string[]]$Rect,
  [int]$Largo = 60
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$Imagen = (Resolve-Path $Imagen).Path

# Se copia a memoria para poder sobrescribir el archivo.
$tmp = [Drawing.Image]::FromFile($Imagen)
$bmp = New-Object Drawing.Bitmap $tmp
$tmp.Dispose()
$g = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$rojo = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(220, 0, 0)), 5
$blanco = New-Object Drawing.Pen ([Drawing.Color]::White), 9
foreach ($p in $rojo, $blanco) {
  $p.StartCap = 'Round'
  $p.CustomEndCap = New-Object Drawing.Drawing2D.AdjustableArrowCap 3.5, 3.5
}
$margen = 8
$n = 0
try {
  foreach ($r in $Rect) {
    $x, $y, $w, $h, $lado = $r -split ','
    $x = [int]$x; $y = [int]$y; $w = [int]$w; $h = [int]$h
    $cx = $x + $w / 2; $cy = $y + $h / 2
    # Punta a 3 px del lado del área; cola hacia afuera.
    $opciones = @(
      @{ Lado = 'derecha'; Px = $x + $w + 3; Py = $cy; Dx = 1; Dy = 0 },
      @{ Lado = 'izquierda'; Px = $x - 3; Py = $cy; Dx = -1; Dy = 0 },
      @{ Lado = 'abajo'; Px = $cx; Py = $y + $h + 3; Dx = 0; Dy = 1 },
      @{ Lado = 'arriba'; Px = $cx; Py = $y - 3; Dx = 0; Dy = -1 })
    if ($lado) { $opciones = @($opciones | Where-Object { $_.Lado -eq $lado.Trim() }); if (-not $opciones) { throw "Lado no válido en '$r'." } }
    # Espacio libre hasta el borde de la imagen; si ningún lado alcanza el largo, se acorta en el de más espacio.
    foreach ($o in $opciones) {
      $o.Libre = @{ derecha = $bmp.Width - $margen - $o.Px; izquierda = $o.Px - $margen; abajo = $bmp.Height - $margen - $o.Py; arriba = $o.Py - $margen }[$o.Lado]
    }
    $o = $opciones | Where-Object { $_.Libre -ge $Largo } | Select-Object -First 1
    if (-not $o) { $o = $opciones | Sort-Object { $_.Libre } -Descending | Select-Object -First 1 }
    $l = [Math]::Min($Largo, $o.Libre)
    if ($l -lt 20) { Write-Warning "No hay espacio para la flecha del área $r; no se dibuja."; continue }
    foreach ($p in $blanco, $rojo) {
      $g.DrawLine($p, [single]($o.Px + $o.Dx * $l), [single]($o.Py + $o.Dy * $l), [single]$o.Px, [single]$o.Py)
    }
    $n++
  }
  $g.Dispose()
  $bmp.Save($Imagen, [Drawing.Imaging.ImageFormat]::Png)
} finally { $bmp.Dispose() }
Write-Host "Flechas dibujadas ($n): $Imagen"
