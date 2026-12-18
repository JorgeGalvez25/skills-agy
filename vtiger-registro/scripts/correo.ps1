# Solicitud de cambio/mejora en Outlook (guardar en UTF-8 con BOM: PowerShell 5.1)
#   correo.ps1 -TT TT#####                                   -> JSON del correo de la solicitud (de, para, cc, fecha, tipo cambio|mejora|fallo, ruta svn, cuerpo, respuesta de soporte si la hay)
#   correo.ps1 -TT TT##### -Folio TT##### -Nombre 'José'      -> borrador "RE:" para el solicitante, CC al resto (no lo envía)
#   correo.ps1 -TT TT##### -Corregir 'obs 1','obs 2' -Nombre 'José' -> borrador "RE:" con lo que soporte debe corregir antes del registro (no lo envía); con -Folio, después del registro (fallo P1)
#   correo.ps1 -Pendientes [-Dias 3]                           -> JSON de las solicitudes recibidas en los últimos N días hábiles, una por TT
#   correo.ps1 -Asunto '<texto>' [-Folio TT##### -Nombre 'Saulo'] -> igual que -TT para una solicitud interna sin ticket de soporte ni svn; el borrador lleva CC a Diana
param(
  [string]$TT,
  [string]$Asunto,
  [string]$Folio,
  [string[]]$Corregir,
  [string]$Nombre,
  [ValidateSet('', 'cambio', 'mejora', 'fallo')][string]$Tipo,
  [switch]$Pendientes,
  [int]$Dias = 3
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$yo = 'jorgegalvez@igas.com.mx'
$diana = 'dianagonzalez@imagensoft.com.mx'
$excluir = @($yo, 'enriqueleyva@igas.com.mx')  # no van en la respuesta

# Correos con ruta svn en la Bandeja de entrada y sus subcarpetas, sin reenvíos: la solicitud (asunto «Solicitud de...», «Reporte de Caso»
# u otro genérico, o el nombre del reporte AAAAMMDD_TT#####_...) y las respuestas de soporte que la corrigen (RE:)
$ol = New-Object -ComObject Outlook.Application
$ns = $ol.GetNamespace('MAPI')
$hallados = New-Object Collections.ArrayList
$re = '^\s*(RE|RV|FW|FWD)\s*:'
$raices = @($ns.GetDefaultFolder(6)) + @($ns.GetDefaultFolder(6).Parent.Folders | Where-Object { $_.Name -eq 'Diana' })  # Bandeja de entrada y carpeta Diana
function Buscar($carpeta, $filtro, $campo = 'subject') {
  foreach ($x in $carpeta.Items.Restrict("@SQL=""urn:schemas:httpmail:$campo"" LIKE '%$filtro%'")) {
    if ($x.Class -eq 43 -and $x.Subject -notmatch '^\s*(RV|FW|FWD)\s*:' -and ($Asunto -or $x.Body -match 'svn://') -and
        -not ($hallados | Where-Object { $_.EntryID -eq $x.EntryID })) { [void]$hallados.Add($x) }
  }
  foreach ($s in $carpeta.Folders) { Buscar $s $filtro $campo }
}
# TT de soporte: el del nombre del archivo en la ruta svn; si no, el del asunto
function TTde($m) { $t = [regex]::Match((Svn $m), '\d{8}_(TT\d+)').Groups[1].Value; if (-not $t) { $t = [regex]::Match($m.Subject, 'TT\d+').Value }; $t.ToUpper() }
# Solicitud original (la primera que no es respuesta) y la última de quien la pidió, que trae la ruta corregida
function Original($g) { $o = $g | Where-Object { $_.Subject -notmatch $re } | Sort-Object ReceivedTime | Select-Object -First 1; if ($o) { $o } else { $g | Sort-Object ReceivedTime | Select-Object -First 1 } }
function Ultimo($g, $o) { $g | Where-Object { (Remitente $_) -eq (Remitente $o) } | Sort-Object ReceivedTime -Descending | Select-Object -First 1 }
function Correo($r) { if ($r.AddressEntry.Type -eq 'EX') { $r.AddressEntry.GetExchangeUser().PrimarySmtpAddress } else { $r.Address } }
function Tipo($m) {
  $s = Svn $m
  if ($s -match 'Reportes de Caso') { 'fallo' }
  elseif ($s -match 'Cambios a Productos|Solicitudes de Cambios') { if ($m.Subject -match 'mejora' -or $s -match 'mejora') { 'mejora' } else { 'cambio' } }
  elseif ($m.Subject -match 'mejora') { 'mejora' }
  elseif ($m.Subject -match 'cambio') { 'cambio' }
  elseif ($m.Subject -match 'fallo|reporte de caso|^\s*\d{8}_TT\d+') { 'fallo' }
  else { 'cambio' }
}
function Svn($m, [switch]$Propia) {  # -Propia: solo el texto de la respuesta, sin el correo citado
  $b = $m.Body; if ($Propia) { $b = ($b -split '(?m)^\s*(De|From):\s')[0] }
  ([regex]::Match($b, 'svn://[^\r\n<>]+')).Value.Trim() -replace '\s*/\s*', '/'  # sin espacios sobrantes junto a las /
}
# Ruta vigente: la que escribió soporte en su última respuesta; si solo cita el hilo, la de la solicitud
function SvnVigente($u, $m) { $s = Svn $u -Propia; if ($s) { $s } else { Svn $m } }
function Remitente($m) { if ($m.SenderEmailType -eq 'EX') { $m.Sender.GetExchangeUser().PrimarySmtpAddress } else { $m.SenderEmailAddress } }

if ($Pendientes) {
  # Desde las 00:00 del N-ésimo día hábil anterior a hoy (sin sábados ni domingos)
  $desde = (Get-Date).Date; $n = 0
  while ($n -lt $Dias) { $desde = $desde.AddDays(-1); if ($desde.DayOfWeek -notin 'Saturday', 'Sunday') { $n++ } }
  foreach ($r in $raices) { foreach ($f in 'solicitud', 'reporte', '_TT') { Buscar $r $f } }
  $lista = $hallados | Where-Object { $_.ReceivedTime -ge $desde -and (Remitente $_) -ne $yo -and
      $_.Subject -match 'solicitud\s+de\s+(cambio|mejora|fallo)|reporte\s+de\s+caso|^\s*((RE|RV)\s*:\s*)?\d{8}_TT\d+' } |
    ForEach-Object { [pscustomobject]@{ tt = TTde $_; m = $_ } } | Where-Object { $_.tt } |
    Group-Object tt | ForEach-Object {
      $g = $_.Group.m; $m = Original $g; $u = Ultimo $g $m
      [pscustomobject]@{ tt = $_.Name; asunto = $u.Subject; fecha = $m.ReceivedTime.ToString('yyyy-MM-dd HH:mm'); de = Remitente $m
        tipo = Tipo $m; svn = SvnVigente $u $m; respuesta = $(if ($u.EntryID -ne $m.EntryID) { $u.ReceivedTime.ToString('yyyy-MM-dd HH:mm') }) }
    } | Sort-Object fecha
  [pscustomobject]@{ desde = $desde.ToString('yyyy-MM-dd'); solicitudes = @($lista) } | ConvertTo-Json -Depth 3
  return
}

if ($Asunto) {  # solicitud interna: se identifica por el asunto
  $TT = $Asunto.Trim()
  foreach ($r in $raices) { Buscar $r $TT }
  $g = @($hallados | Where-Object { (Remitente $_) -ne $yo })
} else {
  if (-not $TT) { throw 'Falta -TT o -Asunto (o usa -Pendientes)' }
  $TT = $TT.Trim().ToUpper()
  foreach ($r in $raices) { Buscar $r $TT }
  if (-not ($hallados | Where-Object { $_.Subject -notmatch $re })) { foreach ($r in $raices) { Buscar $r $TT 'textdescription' } }  # asunto genérico sin el TT
  $g = @($hallados | Where-Object { (TTde $_) -eq $TT -and (Remitente $_) -ne $yo })
}
if (-not $g.Count) { throw "No encontré en Outlook el correo de la solicitud $TT" }
$m = Original $g
$u = Ultimo $g $m

$de = Remitente $m
$para = @(); $cc = @()
foreach ($r in $m.Recipients) { if ($r.Type -eq 2) { $cc += Correo $r } elseif ($r.Type -eq 1) { $para += Correo $r } }
$svn = SvnVigente $u $m
$tipo = if ($Tipo) { $Tipo } else { Tipo $m }

if (-not $Folio -and -not $Corregir) {
  $o = [ordered]@{ asunto = $m.Subject; fecha = $m.ReceivedTime.ToString('yyyy-MM-dd HH:mm'); de = $de; para = $para; cc = $cc
    tipo = $tipo; svn = $svn; adjuntos = @($m.Attachments | ForEach-Object { $_.FileName }); cuerpo = $m.Body.Trim() }
  if ($u.EntryID -ne $m.EntryID) { $o.respuesta = [ordered]@{ asunto = $u.Subject; fecha = $u.ReceivedTime.ToString('yyyy-MM-dd HH:mm'); cuerpo = $u.Body.Trim() } }
  [pscustomobject]$o | ConvertTo-Json -Depth 3
  return
}

# Borrador: Para el solicitante y CC el resto (sin $excluir), o solo Diana en -Corregir; reemplaza el borrador previo
if (-not $Nombre) { throw 'Falta -Nombre (nombre de pila del solicitante para el saludo)' }
$borradores = $ns.GetDefaultFolder(16)
if ($Corregir) {
  $marca = 'corregir lo siguiente'
  $items = ($Corregir | ForEach-Object { "<li>$([Net.WebUtility]::HtmlEncode($_))</li>" }) -join ''
  $cuerpo = @"
<p class=MsoNormal>$(if ($Folio) { "Ya registré la solicitud de $tipo $TT con el folio $($Folio.Trim().ToUpper()); para darle seguimiento te pido $marca" } else { "Para registrar la solicitud de $tipo $TT y darle folio, te pido $marca" }):<o:p></o:p></p>
<ul style='margin-top:0cm'>$items</ul>
<p class=MsoNormal>Con la corrección le damos seguimiento.<o:p></o:p></p>
<p class=MsoNormal><o:p>&nbsp;</o:p></p>
<p class=MsoNormal>Gracias.<o:p></o:p></p>
"@
} else {
  $Folio = $Folio.Trim().ToUpper()
  $marca = "folio: $Folio"
  if ($tipo -eq 'fallo' -and $svn -notmatch '\.docx$') { $svn += '.docx' }  # el reporte de caso es un Word
  # Ficha del caso (la misma del chat, sin liga) en una tabla
  $celda = "style='border:solid #BFBFBF 1.0pt;padding:2pt 6pt'"
  $filas = (node 'C:/Users/jorge/.gemini/config/skills/mtto-comun/vtiger.js' ficha $Folio | Out-String | ConvertFrom-Json) | ForEach-Object {
    "<tr><td $celda><b>$([Net.WebUtility]::HtmlEncode($_[0]))</b></td><td $celda>$([Net.WebUtility]::HtmlEncode($_[1]))</td></tr>" }
  if ($LASTEXITCODE) { throw "No pude leer la ficha de $Folio" }
  $cuerpo = @"
<p class=MsoNormal>Se registró solicitud de $(if ($tipo -eq 'fallo') { 'fallo' } else { 'cambio' }) con el siguiente folio: $Folio<o:p></o:p></p>
<p class=MsoNormal><o:p>&nbsp;</o:p></p>
<table class=MsoNormalTable border=0 cellspacing=0 cellpadding=0 style='border-collapse:collapse;font-family:Calibri,sans-serif;font-size:11pt'>$($filas -join '')</table>
$(if ($svn) { "<p class=MsoNormal><o:p>&nbsp;</o:p></p><p class=MsoNormal><span style='color:#2F5597'>$([Net.WebUtility]::HtmlEncode($svn))</span><o:p></o:p></p>" })
"@
}
$previos = @($borradores.Items | Where-Object { $_.Subject -like "*$TT*" -and $_.HTMLBody -like "*$marca*" })
foreach ($p in $previos) { $p.Delete() }
$r = $u.ReplyAll()
while ($r.Recipients.Count) { $r.Recipients.Remove(1) }
[void]$r.Recipients.Add($de)
$ccs = if ($Corregir) { @($diana) | Where-Object { $_ -ne $de } } else { @($para) + @($cc) + @(if ($Asunto) { $diana }) | Where-Object { $_ -and $_ -notin $excluir -and $_ -ne $de } | Select-Object -Unique }
foreach ($c in $ccs) { $x = $r.Recipients.Add($c); $x.Type = 2 }
[void]$r.Recipients.ResolveAll()
$saludo = if ((Get-Date).Hour -lt 12) { 'Buen día' } else { 'Buenas tardes' }
$texto = @"
<p class=MsoNormal>$saludo $Nombre,<o:p></o:p></p>
$cuerpo
"@
$r.HTMLBody = [regex]::Replace($r.HTMLBody, '(<body[^>]*>(\s*<div[^>]*>)?)', { param($g) $g.Value + $texto }, 'IgnoreCase')
$r.Save()
"Borrador ($tipo) '$($r.Subject)' Para $de, CC $((@($r.Recipients) | Where-Object { $_.Type -eq 2 } | ForEach-Object { $_.Address }) -join '; ')$(if ($previos.Count) { ' - reemplazó el anterior' })"
