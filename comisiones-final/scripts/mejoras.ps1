param([string]$Mes = (Get-Location).Path, [Parameter(Mandatory)][string]$Lista)
# Escribe en la hoja Mejoras (4 a 6 casos, sin horas) del concentrado ya generado y la deja oculta
$ErrorActionPreference = 'Stop'
$dir = Get-Item $Mes
if ($dir.Name -notmatch '^(\d{4})\d{2}-(.+)$') { throw "La carpeta $($dir.Name) no tiene el formato YYYYMM-Mes" }
$dest = "$Mes\Mantenimiento_Comisiones_$($Matches[2])_$($Matches[1]).xlsx"
if (-not (Test-Path $dest)) { throw "No existe $dest" }
$casos = @(Get-Content $Lista -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
if ($casos.Count -lt 4 -or $casos.Count -gt 6) { throw 'Mejoras debe llevar de 4 a 6 casos' }

$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false; $xl.DisplayAlerts = $false
try {
  $wb = $xl.Workbooks.Open($dest)
  $ws = $wb.Worksheets.Item('Mejoras')
  $ws.Visible = -1
  # Filas 4 a 17 con el formato de una fila de caso; las horas las captura el usuario
  $ws.Range('B7:H7').Copy() | Out-Null
  $ws.Range('B4:H17').PasteSpecial(-4122) | Out-Null
  $ws.Range('B4:G17').ClearContents() | Out-Null
  for ($r = 4; $r -le 17; $r++) { $ws.Range("H$r").Formula = "=SUM(C$($r):G$r)" }
  $ws.Rows('4:17').RowHeight = 15
  $r = 4
  foreach ($c in $casos) { $ws.Range("B$r").Value2 = [string]$c; $ws.Rows.Item($r).AutoFit() | Out-Null; $r++ }
  $xl.Calculate()
  $ws.Visible = 0
  $wb.Worksheets.Item(1).Activate()
  $wb.Save()
  $wb.Close($false)
} finally { $xl.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl) }
"Mejoras ($($casos.Count) casos, hoja oculta): $dest"
