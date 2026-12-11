# Lista los PR activos de igasmxproyectos en Markdown, primero los de Mantenimiento (guardar en UTF-8 con BOM)
param([string]$Filtro = '')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\..\mtto-revpr\scripts\comun.ps1"
$script:H = Get-Headers

$equipo = (Get-Content "$PSScriptRoot\..\..\mtto-comun\equipo.json" -Raw -Encoding UTF8 | ConvertFrom-Json).equipo
$sinAcento = { param($s) [regex]::Replace($s.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '') }
$nombresMtto = @($equipo | ForEach-Object { & $sinAcento $_.nombre }) + 'Jorge Galvez'
$votos = @{ 10 = 'Aprobado'; 5 = 'Aprobado c/sug.'; -5 = 'Espera autor'; -10 = 'Rechazado' }

$prs = (Invoke-Ado "$Org/_apis/git/pullrequests?searchCriteria.status=active&`$top=1000&api-version=7.1").value
$hoy = Get-Date
$filas = foreach ($p in $prs) {
  $rama = $p.sourceRefName -replace '^refs/heads/', ''
  $tt = Get-NumTT "$rama $($p.title)"
  $autor = $p.createdBy.displayName
  $mtto = ($nombresMtto -contains (& $sinAcento $autor)) -or ($p.reviewers.displayName -match '\\MTTO Reviewers$')
  $rev = @($p.reviewers | Where-Object { $_.vote -ne 0 } | ForEach-Object { "$($_.displayName -replace '^\[.*?\]\\', ''): $($votos[[int]$_.vote])" })
  $proj = $p.repository.project.name; $repo = $p.repository.name
  [pscustomobject]@{
    Mtto = $mtto; Dias = [int]($hoy - [datetime]$p.creationDate).TotalDays
    PR = "[$($p.pullRequestId)]($Org/$([uri]::EscapeDataString($proj))/_git/$([uri]::EscapeDataString($repo))/pullrequest/$($p.pullRequestId))"
    TT = $(if ($tt) { 'TT{0:D6}' -f $tt } else { '' })
    Repo = "$proj/$repo"; Ramas = "$rama → $($p.targetRefName -replace '^refs/heads/', '')"
    Autor = $autor; Titulo = ($p.title -replace '\|', '/')
    Estado = (@($(if ($p.isDraft) { 'Borrador' }); $(if ($p.mergeStatus -eq 'conflicts') { 'CONFLICTOS' }); $(if ($rev) { $rev -join ', ' } else { 'Sin votos' })) -join '; ')
  }
}
if ($Filtro) { $filas = $filas | Where-Object { ($_.PSObject.Properties.Value -join ' ') -match [regex]::Escape($Filtro) } }

function Write-Tabla($t, $l) {
  "## $t ($(@($l).Count))`n"
  if (-not $l) { "Ninguno.`n"; return }
  '| PR | TT | Repo | Ramas | Autor | Días | Estado | Título |'
  '|---|---|---|---|---|---:|---|---|'
  foreach ($f in ($l | Sort-Object Dias -Descending)) { "| $($f.PR) | $($f.TT) | $($f.Repo) | $($f.Ramas) | $($f.Autor) | $($f.Dias) | $($f.Estado) | $($f.Titulo) |" }
  ''
}
Write-Tabla 'Mantenimiento' ($filas | Where-Object Mtto)
Write-Tabla 'Otros equipos' ($filas | Where-Object { -not $_.Mtto })