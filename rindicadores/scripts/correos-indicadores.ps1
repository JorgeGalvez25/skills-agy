param(
    [string]$Clave = '',
    [string]$Raiz = 'C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Indicadores',
    [string]$Cuenta = 'jorgegalvez@igas.com.mx',
    [switch]$Sobrescribir,
    [switch]$SoloConsultar
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$MESES = @(
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
)

if ([string]::IsNullOrWhiteSpace($Clave)) {
    $prev = (Get-Date).AddMonths(-1)
    $Clave = $prev.ToString('yyyyMM')
}

if ($Clave -notmatch '^(\d{4})(0[1-9]|1[0-2])$') {
    Write-Output "ERROR: clave de mes invalida '$Clave'. Usa formato YYYYMM (ej. 202611)."
    exit 1
}

$anio = [int]$Matches[1]
$mesNum = [int]$Matches[2]
$mm = $Matches[2]
$mmyyyy = "$mm$anio"
$mesNombre = $MESES[$mesNum - 1]
$mesMayus = $mesNombre.ToUpperInvariant()

$carpetaMes = Join-Path $Raiz $Clave
$carpetaCreada = $false
if (-not (Test-Path $carpetaMes -PathType Container)) {
    if (-not $SoloConsultar) {
        New-Item -ItemType Directory -Force -Path $carpetaMes | Out-Null
        $carpetaCreada = $true
    }
}

function Quitar-Acentos([string]$texto) {
    if (-not $texto) { return '' }
    $norm = $texto.Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $norm.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($ch)
        }
    }
    return $sb.ToString().Normalize([System.Text.NormalizationForm]::FormC)
}

function Escapar-Html([string]$texto) {
    if (-not $texto) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($texto)
}

function Obtener-Cid($adjunto) {
    try {
        return '' + $adjunto.PropertyAccessor.GetProperty('http://schemas.microsoft.com/mapi/proptag/0x3712001F')
    } catch {
        return ''
    }
}

function Buscar-AdjuntoDocumento($mail) {
    $candidatos = @()
    foreach ($a in $mail.Attachments) {
        $cid = Obtener-Cid $a
        if ($cid) { continue }
        $ext = [System.IO.Path]::GetExtension($a.FileName).ToLowerInvariant()
        if ($ext -in @('.xlsx', '.xls', '.docx', '.pdf')) {
            $candidatos += $a
        }
    }
    if ($candidatos.Count -eq 0) { return $null }
    # Priorizar Excel si hay varios adjuntos
    $excel = $candidatos | Where-Object { [System.IO.Path]::GetExtension($_.FileName).ToLowerInvariant() -in @('.xlsx', '.xls') } | Select-Object -First 1
    if ($excel) { return $excel }
    return $candidatos[0]
}

function Guardar-CorreoComoDocx($mail, [string]$rutaDocx, $wordRef) {
    $tmpDir = Join-Path $env:TEMP ("rindicadores_mail_" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    try {
        $html = '' + $mail.HTMLBody
        $idx = 0
        foreach ($a in $mail.Attachments) {
            $cid = Obtener-Cid $a
            if (-not $cid) { continue }
            $idx++
            $safeName = ("img_{0}_{1}" -f $idx, ($a.FileName -replace '[^a-zA-Z0-9._-]', '_'))
            $imgPath = Join-Path $tmpDir $safeName
            $a.SaveAsFile($imgPath)
            $html = $html -replace ('cid:' + [regex]::Escape($cid)), $safeName
        }

        # Extraer contenido interior de <body> si existe
        $cuerpoInner = $html
        if ($html -match '(?is)<body[^>]*>(.*)</body>') {
            $cuerpoInner = $Matches[1]
        }

        $asuntoHtml = Escapar-Html ('' + $mail.Subject)
        $deHtml = Escapar-Html ('' + $mail.SenderEmailAddress)
        $paraHtml = Escapar-Html ('' + $mail.To)
        $ccHtml = Escapar-Html ('' + $mail.CC)
        $fechaHtml = Escapar-Html ($mail.ReceivedTime.ToString('dd/MM/yyyy HH:mm'))

        $ccFila = ''
        if ($ccHtml) {
            $ccFila = "<tr><td style='font-weight:bold;color:#444;padding:2px 8px 2px 0;white-space:nowrap;'>CC:</td><td style='padding:2px 0;'>$ccHtml</td></tr>"
        }

        $docHtml = @"
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  body { font-family: Calibri, Arial, sans-serif; font-size: 11pt; color: #111; background: #fff; margin: 0; }
  .cabecera { border-bottom: 2px solid #4F81BD; padding-bottom: 8px; margin-bottom: 14px; }
  .asunto { font-size: 14pt; font-weight: bold; color: #1F497D; margin: 0 0 8px 0; }
  .meta { border-collapse: collapse; font-size: 10pt; color: #333; }
  img { max-width: 100%; height: auto; }
</style>
</head>
<body>
  <div class="cabecera">
    <p class="asunto">$asuntoHtml</p>
    <table class="meta">
      <tr><td style="font-weight:bold;color:#444;padding:2px 8px 2px 0;white-space:nowrap;">De:</td><td style="padding:2px 0;">$deHtml</td></tr>
      <tr><td style="font-weight:bold;color:#444;padding:2px 8px 2px 0;white-space:nowrap;">Para:</td><td style="padding:2px 0;">$paraHtml</td></tr>
      $ccFila
      <tr><td style="font-weight:bold;color:#444;padding:2px 8px 2px 0;white-space:nowrap;">Fecha:</td><td style="padding:2px 0;">$fechaHtml</td></tr>
    </table>
  </div>
  <div class="cuerpo">
    $cuerpoInner
  </div>
</body>
</html>
"@
        $htmPath = Join-Path $tmpDir 'correo.htm'
        [System.IO.File]::WriteAllText($htmPath, $docHtml, (New-Object System.Text.UTF8Encoding($true)))

        if (-not $wordRef.Value) {
            $w = New-Object -ComObject Word.Application
            $w.Visible = $false
            $w.DisplayAlerts = 0
            $wordRef.Value = $w
        }
        $word = $wordRef.Value
        $doc = $word.Documents.Open([string]$htmPath, $false, $true)
        try {
            # Márgenes compactos (0.5" arriba/abajo, 0.625" lados) para que el correo y su firma quepan en 1 página
            $doc.PageSetup.TopMargin = 36
            $doc.PageSetup.BottomMargin = 36
            $doc.PageSetup.LeftMargin = 45
            $doc.PageSetup.RightMargin = 45

            # Incrustar imágenes y ajustar ancho al margen de la página
            $anchoMax = $doc.PageSetup.PageWidth - $doc.PageSetup.LeftMargin - $doc.PageSetup.RightMargin
            foreach ($shape in $doc.InlineShapes) {
                try {
                    if ($shape.LinkFormat) {
                        $shape.LinkFormat.SavePictureWithDocument = $true
                        $shape.LinkFormat.BreakLink()
                    }
                } catch {}
                try {
                    if ($shape.Width -gt $anchoMax) {
                        $escala = $anchoMax / $shape.Width
                        $shape.LockAspectRatio = -1
                        $shape.Width = $anchoMax
                    }
                } catch {}
            }
            # 16 = wdFormatXMLDocument (.docx)
            $doc.SaveAs2([string]$rutaDocx, 16)
        } finally {
            $doc.Close($false)
        }
    } finally {
        if (Test-Path $tmpDir) {
            Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
        }
    }
}

# Conectar a Outlook (solo lectura)
try {
    $ol = New-Object -ComObject Outlook.Application
    $ns = $ol.GetNamespace('MAPI')
    $store = $ns.Stores | Where-Object { $_.DisplayName -eq $Cuenta } | Select-Object -First 1
    if (-not $store) {
        Write-Output "ERROR: no se encontro la cuenta $Cuenta en Outlook."
        exit 1
    }
    $inbox = $store.GetDefaultFolder(6)
} catch {
    Write-Output "ERROR: no se pudo conectar con Outlook (verifica que este abierto). Detalle: $($_.Exception.Message)"
    exit 1
}

$desde = Get-Date -Year $anio -Month $mesNum -Day 1 -Hour 0 -Minute 0 -Second 0
$items = $inbox.Items
$items.Sort('[ReceivedTime]', $true)

$patMesAnio = [regex]::Escape($mesMayus) + '\s*(DE\s*)?' + $anio

$encontrados = @{
    4 = @()
    5 = @()
    6 = @()
}

foreach ($it in $items) {
    if ($it.Class -ne 43) { continue }
    if ($it.ReceivedTime -lt $desde) { break }
    $subjNorm = (Quitar-Acentos ('' + $it.Subject)).ToUpperInvariant()
    if ($subjNorm -notmatch $patMesAnio) { continue }

    $remitente = ('' + $it.SenderEmailAddress).ToLowerInvariant()

    if ($subjNorm -match 'CUMPLIMIENTO\s+A\s+PROCESOS\s+MANTENIMIENTO|CUMPLIMIENTO.*PROCESOS.*MANTENIMIENTO') {
        $encontrados[4] += $it
    } elseif ($subjNorm -match 'REPORTE\s+MENSUAL\s+CASOS\s+FALLOS|ENCUESTA.*CASOS\s+FALLOS') {
        $encontrados[5] += $it
    } elseif ($subjNorm -match 'INFORME\s+RESULTADOS\s+ENCUESTA\s+CAMBIOS|RESULTADOS\s+ENCUESTA.*CAMBIOS') {
        $encontrados[6] += $it
    }
}

$definiciones = @(
    @{ Numero = 4; Nombre = 'Cumplimiento con políticas y procesos'; DocxPorDefecto = 'CumplimientoPoliticasyProcesos.docx'; PatronExistente = '*CumplimientoPoliticasyProcesos*' },
    @{ Numero = 5; Nombre = 'Satisfacción de clientes en fallos entregados'; DocxPorDefecto = "${mmyyyy}_Resultados Encuestas_Casos Fallos_${mesNombre}.docx"; PatronExistente = "*Casos Fallos*" },
    @{ Numero = 6; Nombre = 'Satisfacción de clientes en cambios y mejoras'; DocxPorDefecto = "${mmyyyy}_Resultados Encuestas_Cambios_${mesNombre}.docx"; PatronExistente = "*Encuesta*Cambios*" }
)

$wordAntes = @(Get-Process WINWORD -ErrorAction SilentlyContinue | ForEach-Object Id)
$wordRef = [ref]$null
$resultados = @()
$avisosGlobales = @()

try {
    foreach ($def in $definiciones) {
        $num = $def.Numero
        $lista = $encontrados[$num]
        $avisos = @()

        if ($lista.Count -eq 0) {
            # Verificar si ya existe algún archivo en la carpeta del mes aunque no esté el correo
            $prevFile = $null
            if (Test-Path $carpetaMes) {
                $prevFile = Get-ChildItem -Path $carpetaMes -File -Filter $def.PatronExistente -ErrorAction SilentlyContinue | Select-Object -First 1
            }
            $resultados += [pscustomobject]@{
                numero  = $num
                nombre  = $def.Nombre
                estado  = if ($prevFile) { 'existente_sin_correo' } else { 'faltante' }
                archivo = if ($prevFile) { $prevFile.FullName } else { $null }
                tipo    = $null
                correo  = $null
                avisos  = @("No se encontró en Outlook el correo de $($def.Nombre) para $mesNombre $anio.")
            }
            continue
        }

        if ($lista.Count -gt 1) {
            $avisos += "Se encontraron $($lista.Count) correos coincidentes; se tomó el más reciente ($($lista[0].ReceivedTime.ToString('dd/MM/yyyy HH:mm')))."
        }

        $mail = $lista[0]
        $adj = Buscar-AdjuntoDocumento $mail
        $textoLimpio = (('' + $mail.Body) -replace '\r?\n', ' ' -replace '\s+', ' ').Trim()
        if ($textoLimpio.Length -gt 400) { $textoLimpio = $textoLimpio.Substring(0, 400) + '...' }

        $infoCorreo = [pscustomobject]@{
            fecha  = $mail.ReceivedTime.ToString('dd/MM/yyyy HH:mm')
            de     = '' + $mail.SenderEmailAddress
            para   = '' + $mail.To
            cc     = '' + $mail.CC
            asunto = '' + $mail.Subject
            texto  = $textoLimpio
        }

        if ($adj) {
            $nombreArchivo = $adj.FileName
            $tipo = 'adjunto'
        } else {
            $nombreArchivo = $def.DocxPorDefecto
            $tipo = 'correo_docx'
        }

        $rutaSalida = Join-Path $carpetaMes $nombreArchivo
        $existe = Test-Path $rutaSalida

        if ($SoloConsultar) {
            $estado = if ($existe) { 'existente' } else { 'simulado' }
        } elseif ($existe -and -not $Sobrescribir) {
            $estado = 'existente'
            $avisos += "El archivo ya existe (usa -Sobrescribir para reemplazarlo)."
        } else {
            if ($adj) {
                $adj.SaveAsFile($rutaSalida)
            } else {
                Guardar-CorreoComoDocx $mail $rutaSalida $wordRef
            }
            $estado = if ($existe) { 'sobrescrito' } else { 'creado' }
        }

        $resultados += [pscustomobject]@{
            numero  = $num
            nombre  = $def.Nombre
            estado  = $estado
            archivo = $rutaSalida
            tipo    = $tipo
            correo  = $infoCorreo
            avisos  = $avisos
        }
    }
} finally {
    if ($wordRef.Value) {
        try { $wordRef.Value.Quit($false) } catch {}
    }
    Get-Process WINWORD -ErrorAction SilentlyContinue |
        Where-Object { $wordAntes -notcontains $_.Id -and $_.MainWindowHandle -eq 0 } |
        ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
}

$faltantes = @($resultados | Where-Object { $_.estado -eq 'faltante' }).Count

$salida = [pscustomobject]@{
    clave         = $Clave
    mes           = "$mesNombre $anio"
    carpeta       = $carpetaMes
    carpetaCreada = $carpetaCreada
    faltantes     = $faltantes
    indicadores   = $resultados
    avisos        = $avisosGlobales
}

$salida | ConvertTo-Json -Depth 5
