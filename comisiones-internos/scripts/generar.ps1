param(
  [Parameter(Mandatory = $true)]
  [string[]]$TT,
  [string]$Mes,
  [switch]$Sobrescribir
)
$ErrorActionPreference = 'Stop'
$sk = Split-Path $PSScriptRoot
$tplHoras = "$sk\plantillas\HorasCambio.xlsx"
$vtigerJs = Join-Path (Split-Path $sk) 'mtto-comun\vtiger.js'
$procesos = 'C:\Users\jorge\Dropbox\MTTO\ReportesMTTO\CambiosProceso.xlsm'
$raizComisiones = 'C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Comisiones'
$mesesEs = @{ 1='Enero'; 2='Febrero'; 3='Marzo'; 4='Abril'; 5='Mayo'; 6='Junio'; 7='Julio'; 8='Agosto'; 9='Septiembre'; 10='Octubre'; 11='Noviembre'; 12='Diciembre' }

# Normalizar IDs de TT
$tts = @()
foreach ($item in $TT) {
  foreach ($part in ($item -split '[\s,]+')) {
    $t = $part.Trim().ToUpper()
    if ($t) {
      if ($t -notmatch '^TT\d+$') { throw "ID de caso inválido: '$t' (formato esperado: TT#####)." }
      if ($tts -notcontains $t) { $tts += $t }
    }
  }
}
if (-not $tts.Count) { throw 'Indica al menos un TT (ej. -TT TT104919,TT105977).' }

# Resolver carpeta del mes (por omisión: mes inmediato anterior)
if (-not $Mes) {
  $d = (Get-Date).AddMonths(-1)
  $mesClave = $d.ToString('yyyyMM')
  $mesDir = Join-Path $raizComisiones "$($d.Year)\$mesClave-$($mesesEs[$d.Month])"
} elseif ($Mes -match '^(\d{4})(\d{2})$') {
  $anio = [int]$Matches[1]; $numMes = [int]$Matches[2]
  if ($numMes -lt 1 -or $numMes -gt 12) { throw "Mes inválido: '$Mes'. Formato: YYYYMM." }
  $mesClave = $Mes
  $mesDir = Join-Path $raizComisiones "$anio\$mesClave-$($mesesEs[$numMes])"
} else {
  $mesDir = $Mes
  $mesClave = if ((Split-Path $mesDir -Leaf) -match '^(\d{6})-') { $Matches[1] } else { '' }
}

# Consultar tareas de ProjectTask en VTiger (UTF-8 explícito para PowerShell 5.1)
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = 'node'
$psi.Arguments = "`"$vtigerJs`" horas $($tts -join ' ')"
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
$psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
$proc = [System.Diagnostics.Process]::Start($psi)
$stdout = $proc.StandardOutput.ReadToEnd()
$stderr = $proc.StandardError.ReadToEnd()
$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "Error al consultar VTiger: $($stderr.Trim())" }
$datos = $stdout | ConvertFrom-Json
if ($datos.faltan -and $datos.faltan.Count -gt 0) {
  throw "No existen en VTiger: $($datos.faltan -join ', ')"
}

$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false; $xl.DisplayAlerts = $false
$resumen = @()
try {
  # Títulos y estatus de CambiosProceso
  $wp = $xl.Workbooks.Open($procesos, 0, $true)
  $ur = $wp.Worksheets.Item(1).UsedRange; $v = $ur.Value2; $n = $ur.Rows.Count
  $wp.Close($false)
  $titulos = @{}; $estatus = @{}
  for ($r = 2; $r -le $n; $r++) {
    $id = ([string]$v[$r,1]).Trim()
    if ($id) { $titulos[$id] = (([string]$v[$r,2]).Trim() -replace '\s*-\s*', '-'); $estatus[$id] = [string]$v[$r,4] }
  }

  # Preparar y validar todos los casos antes de escribir archivos
  $plan = @()
  foreach ($caso in $datos.casos) {
    $ttId = [string]$caso.tt
    if (-not $titulos[$ttId]) { throw "$ttId no está en CambiosProceso.xlsm" }
    $tareasRaw = @($caso.tareas)
    if (-not $tareasRaw.Count) { throw "$ttId no tiene tareas registradas en VTiger" }

    $porCod = @{}
    $otrasHoras = 0.0
    $fueraMes = 0
    $tareas = @()
    $primera = $null; $ultima = $null
    foreach ($tr in $tareasRaw) {
      $tarea = [string]$tr.tarea
      $desc = [string]$tr.descripcion
      $hr = [double]$tr.horas
      $f = [datetime]::ParseExact([string]$tr.fecha, 'yyyy-MM-dd', $null)
      $tareas += ,@($tarea, $desc, $hr, $f.ToOADate())
      if ($null -eq $primera -or $f -lt $primera) { $primera = $f }
      if ($null -eq $ultima -or $f -gt $ultima) { $ultima = $f }
      if ($mesClave -and $f.ToString('yyyyMM') -ne $mesClave) { $fueraMes++ }
      if ($tarea -like 'Codificaci*') {
        $asig = [string]$tr.asignado
        if (-not $porCod.ContainsKey($asig)) {
          $porCod[$asig] = [pscustomobject]@{ Asignado = $asig; Corto = [string]$tr.corto; Horas = 0.0 }
        }
        $porCod[$asig].Horas += $hr
      } else {
        $otrasHoras += $hr
      }
    }

    $codificadores = @($porCod.Values | Sort-Object -Property Horas -Descending)
    if ($codificadores.Count -gt 0) {
      $dev = $codificadores[0].Asignado
      $carpeta = $codificadores[0].Corto
      $otrosCod = if ($codificadores.Count -gt 1) {
        ($codificadores[1..($codificadores.Count - 1)] | ForEach-Object { "$($_.Asignado) ($($_.Horas)h)" }) -join ', '
      } else { '' }
    } else {
      $dev = [string]$caso.asignado
      $carpeta = [string]$caso.asignadoCorto
      $otrosCod = 'Sin tareas de Codificación (se usó Asignado a del caso)'
    }
    if (-not $carpeta) { throw "No se pudo determinar la carpeta de colaborador para $ttId" }

    $destDir = Join-Path $mesDir "CambiosInternos\$carpeta"
    $dest = Join-Path $destDir "HorasCambio$ttId.xlsx"
    if ((Test-Path $dest) -and -not $Sobrescribir) { throw "Ya existe $dest" }

    $plan += [pscustomobject]@{
      TT = $ttId; Dev = $dev; Carpeta = $carpeta; DestDir = $destDir; Dest = $dest
      Tareas = $tareas; Primera = $primera; Ultima = $ultima
      OtrasHoras = $otrasHoras; OtrosCod = $otrosCod; FueraMes = $fueraMes
    }
  }

  # Crear carpetas destino faltantes y generar cada Excel
  foreach ($p in $plan) {
    if (-not (Test-Path $p.DestDir)) {
      New-Item -ItemType Directory -Path $p.DestDir -Force | Out-Null
    }
    $wb = $xl.Workbooks.Open($tplHoras)
    $ws = $wb.Worksheets.Item(1)
    $ws.Rows('3:11').Delete() | Out-Null
    $k = $p.Tareas.Count
    if ($k -gt 1) { $ws.Rows(2).Copy() | Out-Null; $ws.Rows("3:$($k+1)").Insert() | Out-Null }
    # Fecha de cada registro en D; el concentrado toma la primera
    $ws.Range("C1:C$($k+1)").Copy($ws.Range('D1')) | Out-Null
    $ws.Range('D1').Value2 = 'Fecha'
    $ws.Range("D2:D$($k+1)").NumberFormatLocal = 'dd/mm/aaaa'
    $ws.Columns.Item('D').ColumnWidth = 12
    $arr = New-Object 'object[,]' $k, 4
    for ($i = 0; $i -lt $k; $i++) { for ($j = 0; $j -lt 4; $j++) { $arr[$i,$j] = $p.Tareas[$i][$j] } }
    $ws.Range("A2:D$($k+1)").Value2 = $arr
    $t = $k + 2; $u = $k + 1
    $ws.Cells.Item($t,3).Formula = "=SUMIF(A2:A$u,""Codificación"",C2:C$u)+SUMIF(A2:A$u,""Codificacion"",C2:C$u)"
    $ws.Cells.Item($t+2,6).Value2 = $p.Dev
    $c = $t + 6
    $ws.Cells.Item($c,6).Formula = "=C$t*(1-C$($t+1))"
    $ws.Cells.Item($c,8).Formula = "=F$c*G$c"
    $ws.Cells.Item($c,9).Formula = "=H$c*0.15"
    $ws.Cells.Item($c,10).Formula = "=I$c*0.75"
    $ws.Cells.Item($c,11).Formula = "=I$c*0.25"
    $ws.Range('A1').Select() | Out-Null
    $wb.SaveAs($p.Dest, 51)
    $imp = [double]$ws.Cells.Item($c,8).Value2
    $hrs = [double]$ws.Cells.Item($c,6).Value2
    $wb.Close($false)
    $resumen += [pscustomobject]@{
      CarpetaMes = $mesDir
      Carpeta = $p.Carpeta
      TT = $p.TT
      Codifico = $p.Dev
      Horas = $hrs
      Importe = $imp
      Primera = $p.Primera.ToString('dd/MM/yyyy')
      Ultima = $p.Ultima.ToString('dd/MM/yyyy')
      OtrasHoras = $p.OtrasHoras
      OtrosCodificadores = $p.OtrosCod
      FechasFueraMes = $p.FueraMes
      Estatus = $estatus[$p.TT]
      Titulo = $titulos[$p.TT]
      Archivo = $p.Dest
    }
  }
} finally { $xl.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl) }
$resumen | Format-List