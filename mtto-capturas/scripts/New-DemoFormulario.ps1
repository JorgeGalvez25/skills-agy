<#
.SYNOPSIS
  Prepara un proyecto Delphi de demostración que carga el DFM real de un formulario, para
  capturarlo funcionando con datos simulados.

.DESCRIPTION
  Copia el DFM (de la punta de una rama con -Repo/-Tip, o de un archivo) y le quita lo que
  impide abrirlo fuera del sistema: componentes que no son VCL estándar (consultas, bases de
  datos, sockets, componentes de terceros), eventos On*, referencias a otros módulos
  (DataSource = DMCONS.DSQ...) y referencias a los componentes quitados. Posiciones, fuentes,
  colores, imágenes e ImageList quedan intactos.
  Genera en -Carpeta: UDEMO.dfm, UDEMO.pas (clase con los mismos campos y un FormShow vacío
  donde van los datos simulados), DEMO.dpr y DEMO.res (si se indica -Res, para el ícono real).
  No modifica el repositorio.

.PARAMETER Dfm
  Ruta del .dfm. Con -Tip es relativa a la raíz de -Repo.
.PARAMETER Res
  .res del proyecto principal (P???MENU.res) para que la ventana lleve el ícono real. Con -Tip, relativa a -Repo.
.PARAMETER Conservar
  Clases no estándar que se deben conservar (su biblioteca se pasa después con -Rutas al capturar).
.PARAMETER Usos
  Unidades adicionales para el uses de UDEMO.pas (las de las clases de -Conservar).
.PARAMETER SinBorde
  El sistema muestra la forma sin barra de título (incrustada en otra con Parent/BorderStyle := bsNone).
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Dfm,
  [Parameter(Mandatory)][string]$Carpeta,
  [string]$Repo,
  [string]$Tip,
  [string]$Res,
  [string[]]$Conservar = @(),
  [string[]]$Usos = @(),
  [switch]$SinBorde,
  [string]$Delphi = "${env:ProgramFiles(x86)}\Borland\Delphi7"
)
$ErrorActionPreference = 'Stop'
$enc = [Text.Encoding]::GetEncoding(1252)   # Las fuentes Delphi 7 están en Windows-1252.

# VCL estándar de Delphi 7 (unidades incluidas en el uses de UDEMO.pas).
$estandar = @'
TPanel TLabel TEdit TMemo TButton TBitBtn TSpeedButton TCheckBox TRadioButton TRadioGroup TGroupBox
TListBox TComboBox TScrollBar TStaticText TImage TShape TBevel TSplitter TScrollBox TPaintBox
TPageControl TTabSheet TTabControl TListView TTreeView TStatusBar TToolBar TToolButton TCoolBar
TControlBar TProgressBar TTrackBar TUpDown TDateTimePicker TMonthCalendar TRichEdit THeaderControl
TAnimate THotKey TStringGrid TDrawGrid TMaskEdit TCheckListBox TLabeledEdit TColorBox TValueListEditor
TNotebook TPage THeader TTabSet TSpinEdit TSpinButton TImageList TMainMenu TPopupMenu TMenuItem TTimer
TActionList TAction TApplicationEvents TOpenDialog TSaveDialog TFontDialog TColorDialog TPrintDialog
TFindDialog TDataSource TDBGrid TDBEdit TDBText TDBMemo TDBComboBox TDBLookupComboBox TDBCheckBox
TDBNavigator TDBRadioGroup TDBListBox TDBImage TDBRichEdit TDBLookupListBox
'@ -split '\s+' | Where-Object { $_ }
$permitidas = @($estandar + $Conservar | ForEach-Object { $_.ToUpper() })

New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null
$Carpeta = (Resolve-Path $Carpeta).Path

function Get-ArchivoGit([string]$Ruta, [string]$Destino) {
  # Se lee el flujo binario de git show para no alterar bytes (DFM en 1252, .res binario).
  $psi = New-Object Diagnostics.ProcessStartInfo 'git', ('-C "{0}" show "{1}:{2}"' -f $Repo, $Tip, ($Ruta -replace '\\', '/'))
  $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $p = [Diagnostics.Process]::Start($psi)
  $fs = [IO.File]::Create($Destino); $p.StandardOutput.BaseStream.CopyTo($fs); $fs.Close()
  $err = $p.StandardError.ReadToEnd(); $p.WaitForExit()
  if ($p.ExitCode -ne 0) { throw "git show ${Tip}:$Ruta falló: $err" }
}

function Copy-Origen([string]$Ruta, [string]$Destino) {
  if ($Tip) { Get-ArchivoGit $Ruta $Destino } else { Copy-Item -LiteralPath $Ruta -Destination $Destino -Force }
}

$orig = Join-Path $Carpeta 'original.dfm'
Copy-Origen $Dfm $orig
if ([IO.File]::ReadAllBytes($orig)[0] -eq 0xFF) {
  # DFM binario: se pasa a texto con la utilería de Delphi.
  & (Join-Path $Delphi 'bin\convert.exe') -i -t $orig | Out-Null
}
$lineas = $enc.GetString([IO.File]::ReadAllBytes($orig)) -split "`r?`n"

$reObj = '^(\s*)(object|inherited|inline) (\w+): (\w+)'
if ($lineas[0] -notmatch $reObj) { throw "No parece un DFM de texto: $Dfm" }
if ($Matches[2] -ne 'object') { throw "El formulario usa herencia visual ($($Matches[2])); no se puede abrir sin su ancestro." }
$forma = $Matches[3]; $clase = $Matches[4]

# Campos persistentes de VCL (TIBStringField y similares se cambian por el estándar).
$camposVcl = @'
TStringField TWideStringField TIntegerField TSmallintField TWordField TLargeintField TAutoIncField
TFloatField TCurrencyField TBCDField TFMTBCDField TBooleanField TDateField TTimeField TDateTimeField
TSQLTimeStampField TMemoField TBlobField TGraphicField TBytesField TVarBytesField TVariantField
'@ -split '\s+' | Where-Object { $_ }
function Get-ClaseCampo([string]$c) {
  $c2 = $c -replace '^TIB', 'T'
  if ($camposVcl -contains $c2) { $c2 } else { $null }
}

# Paso 1: componentes que se quitan (con sus hijos). Los datasets con campos persistentes
# (TQuery, TRxMemoryData, TIBQuery...) se convierten en TClientDataSet con los mismos campos.
$quitados = New-Object System.Collections.Generic.List[string]
$convertidos = New-Object System.Collections.Generic.List[string]
$resumen = New-Object System.Collections.Generic.List[string]
$salto = $null
for ($i = 1; $i -lt $lineas.Count; $i++) {
  $l = $lineas[$i]
  if ($null -ne $salto) {
    if ($l -match $reObj) { $quitados.Add($Matches[3]) }
    if ($l -eq "${salto}end") { $salto = $null }
    continue
  }
  if ($l -match $reObj -and $permitidas -notcontains $Matches[4].ToUpper()) {
    $ind = $Matches[1]; $nombre = $Matches[3]; $claseQ = $Matches[4]
    $hijos = @(); $todos = $true
    for ($j = $i + 1; $j -lt $lineas.Count -and $lineas[$j] -ne "${ind}end"; $j++) {
      if ($lineas[$j] -match "^$ind  object \w+: (\w+)\s*$") { $hijos += $Matches[1]; if (-not (Get-ClaseCampo $Matches[1])) { $todos = $false } }
    }
    if ($hijos.Count -and $todos) {
      $convertidos.Add($nombre); $resumen.Add("${nombre}: $claseQ  -> TClientDataSet con sus $($hijos.Count) campos")
      for (; $i -lt $j; $i++) { }
      continue
    }
    $salto = $ind; $quitados.Add($nombre)
    # Los componentes visuales guardan Width; los no visuales solo Left/Top.
    $visual = $false
    for ($j = $i + 1; $j -lt $lineas.Count -and $lineas[$j] -notmatch '^\s*(object|inherited|inline|end)\b'; $j++) {
      if ($lineas[$j] -match '^\s+Width = ') { $visual = $true; break }
    }
    $resumen.Add("${nombre}: $claseQ$(if ($visual) { '  (VISUAL)' })")
  }
}

# El diseñador guarda las posiciones con la forma desplazada (ScrollBar.Position): se regresan a su lugar.
$despV = 0; $despH = 0
foreach ($l in $lineas) {
  if ($l -match '^  VertScrollBar\.Position = (\d+)') { $despV = [int]$Matches[1] }
  if ($l -match '^  HorzScrollBar\.Position = (\d+)') { $despH = [int]$Matches[1] }
}

# Paso 2: DFM limpio y lista de campos.
$salida = New-Object System.Collections.Generic.List[string]
$campos = New-Object System.Collections.Generic.List[string]
$graficas = New-Object System.Collections.Generic.HashSet[string]
$salto = $null
for ($i = 0; $i -lt $lineas.Count; $i++) {
  $l = $lineas[$i]
  if ($null -ne $salto) { if ($l -eq "${salto}end") { $salto = $null }; continue }
  if ($i -gt 0 -and $l -match $reObj) {
    if ($quitados -contains $Matches[3]) { $salto = $Matches[1]; continue }
    if ($convertidos -contains $Matches[3]) {
      # Solo se conservan su posición y sus campos.
      $ind = $Matches[1]; $l = "${ind}object $($Matches[3]): TClientDataSet"
      $salida.Add($l); $campos.Add("    $($Matches[3]): TClientDataSet;")
      for ($i++; $lineas[$i] -notmatch "^$ind  object " -and $lineas[$i] -ne "${ind}end"; $i++) {
        if ($lineas[$i] -match "^$ind  (Left|Top) = ") { $salida.Add($lineas[$i]) }
      }
      $i--; continue
    }
    $ind = $Matches[1]; $nombre = $Matches[3]; $claseC = $Matches[4]
    if ($claseC -like 'TIB*Field' -and (Get-ClaseCampo $claseC)) { $claseC = Get-ClaseCampo $claseC; $l = "${ind}object ${nombre}: $claseC" }
    $campos.Add("    ${nombre}: $claseC;")
  }
  # Un campo de búsqueda queda como campo de datos: su valor se simula.
  if ($l -match '^\s+(FieldKind = fkLookup|LookupDataSet|LookupKeyFields|LookupResultField|KeyFields|Lookup) ') { continue }
  if ($l -match '^\s+On\w+ = ') { continue }
  if ($l -match '^\s+[\w.]+ = (\w+)(\.\w+)?\s*$') {
    # Referencia a otro módulo (Unidad.Componente) o a un componente quitado.
    if ($Matches[2] -or $quitados -contains $Matches[1]) { continue }
  }
  if ($l -match '^\s+FormStyle = fsMDIChild\s*$') { $l = $l -replace 'fsMDIChild', 'fsNormal' }
  if ($l -match '^  (Vert|Horz)ScrollBar\.Position = ') { continue }
  if ($l -match '^    Top = (-?\d+)\s*$') { $l = "    Top = $([int]$Matches[1] + $despV)" }
  if ($l -match '^    Left = (-?\d+)\s*$') { $l = "    Left = $([int]$Matches[1] + $despH)" }
  if ($SinBorde -and $l -match '^  (BorderStyle|BorderIcons) = ') { continue }
  if ($SinBorde -and $i -eq 0) { $salida.Add($l); $salida.Add('  BorderStyle = bsNone'); continue }
  if ($l -match '\.Data = \{\s*$' -and $i + 1 -lt $lineas.Count -and $lineas[$i + 1] -match '^\s*([0-9A-F]{2})([0-9A-F]+)') {
    # Clase gráfica de la imagen (primer byte = longitud del nombre).
    $n = [Convert]::ToInt32($Matches[1], 16); $hex = $Matches[2]
    if ($n -gt 0 -and $hex.Length -ge $n * 2) {
      [void]$graficas.Add((-join (0..($n - 1) | ForEach-Object { [char][Convert]::ToInt32($hex.Substring($_ * 2, 2), 16) })).ToUpper())
    }
  }
  $salida.Add($l)
}
[IO.File]::WriteAllBytes((Join-Path $Carpeta 'UDEMO.dfm'), $enc.GetBytes(($salida -join "`r`n")))
Remove-Item $orig

$uses = @('Windows', 'Messages', 'SysUtils', 'Variants', 'Classes', 'Graphics', 'Controls', 'Forms', 'Dialogs',
  'StdCtrls', 'Buttons', 'ComCtrls', 'ExtCtrls', 'Menus', 'ImgList', 'Grids', 'ValEdit', 'Mask', 'CheckLst',
  'Spin', 'Tabs', 'ActnList', 'AppEvnts', 'Db', 'DBClient', 'MidasLib', 'DBGrids', 'DBCtrls', 'jpeg')

# Imágenes guardadas con una clase gráfica de terceros: sin su unidad, Delphi las descarta sin error.
$unidadGrafica = @{ TDXPNGIMAGE = 'dxGDIPlusClasses'; TPNGOBJECT = 'pngimage'; TPNGIMAGE = 'pngimage'; TGIFIMAGE = 'GIFImage' }
$sinUnidad = @()
foreach ($g in $graficas) {
  if ('TBITMAP', 'TICON', 'TMETAFILE', 'TJPEGIMAGE' -contains $g) { continue }
  if ($unidadGrafica.ContainsKey($g)) { if ($Usos -notcontains $unidadGrafica[$g]) { $Usos += $unidadGrafica[$g] } }
  else { $sinUnidad += $g }
}
$uses += $Usos
if ($campos -match ': TFMTBCDField;') { $uses += 'FMTBcd' }
if ($campos -match ': TSQLTimeStampField;') { $uses += 'SqlTimSt' }

# Unidades no estándar del uses del formulario original (para elegir -Usos de los componentes conservados).
$usosOriginal = @()
try {
  $pasOrig = Join-Path $Carpeta 'original.pas'
  Copy-Origen ([IO.Path]::ChangeExtension($Dfm, '.pas')) $pasOrig
  $txtPas = $enc.GetString([IO.File]::ReadAllBytes($pasOrig)); Remove-Item $pasOrig
  foreach ($m in [regex]::Matches($txtPas, '(?is)\buses\s+(.*?);')) {
    $usosOriginal += @($m.Groups[1].Value -replace '(?s)\{.*?\}|//[^\r\n]*', '' -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $uses -notcontains $_ })
  }
} catch { }

$pas = @"
unit UDEMO;

interface

uses
  $($uses -join ', ');

type
  $clase = class(TForm)
$($campos -join "`r`n")
    procedure FormShow(Sender: TObject);
    procedure AjustarRejillas;
  protected
    procedure WMMarcas(var M: TMessage); message WM_USER + 77;
  private
  end;

var
  ${forma}: $clase;

implementation

{`$R *.dfm}

procedure $clase.FormShow(Sender: TObject);
begin
  // DATOS SIMULADOS
end;

procedure $clase.AjustarRejillas;
var
  I, J, Disp, Usado, Mayor: Integer; G: TDBGrid;
begin
  // Si las columnas pasan del área visible (bordes y barra vertical), se angosta la más ancha para que se vean todas.
  for I := 0 to ComponentCount - 1 do
    if Components[I] is TDBGrid then
    begin
      G := TDBGrid(Components[I]);
      if G.Columns.Count = 0 then Continue;
      Disp := G.Width - GetSystemMetrics(SM_CXVSCROLL);
      if G.BorderStyle = bsSingle then Dec(Disp, 4);
      Usado := 0; Mayor := 0;
      if dgIndicator in G.Options then Usado := 12;
      for J := 0 to G.Columns.Count - 1 do
        if G.Columns[J].Visible then
        begin
          Inc(Usado, G.Columns[J].Width + 1);
          if G.Columns[J].Width > G.Columns[Mayor].Width then Mayor := J;
        end;
      if Usado > Disp then G.Columns[Mayor].Width := G.Columns[Mayor].Width - (Usado - Disp);
    end;
end;

procedure $clase.WMMarcas(var M: TMessage);
var
  L: TStringList; R: TRect; P: TPoint; I: Integer; C: TControl;
begin
  // Posición de los controles en la ventana, para las flechas de Capturar-Formulario.ps1 -Marcar.
  L := TStringList.Create;
  try
    GetWindowRect(Handle, R);
    L.Add(Format('VENTANA;%d', [R.Right - R.Left]));
    for I := 0 to ComponentCount - 1 do
      if Components[I] is TControl then
      begin
        C := TControl(Components[I]);
        if (C.Name = '') or (C.Parent = nil) or not (C.Visible and C.Parent.Showing) then Continue;
        P := C.Parent.ClientToScreen(Point(C.Left, C.Top));
        L.Add(Format('%s;%d;%d;%d;%d', [C.Name, P.X - R.Left, P.Y - R.Top, C.Width, C.Height]));
      end;
    L.SaveToFile(ExtractFilePath(ParamStr(0)) + 'marcas.txt');
  finally
    L.Free;
  end;
end;

end.
"@
[IO.File]::WriteAllBytes((Join-Path $Carpeta 'UDEMO.pas'), $enc.GetBytes(($pas -replace "`r?`n", "`r`n")))

$dpr = @"
program DEMO;

uses
  Forms,
  UDEMO in 'UDEMO.pas' {$forma};

$(if ($Res) { '{$R *.res}' })

begin
  Application.Initialize;
  Application.CreateForm($clase, $forma);
  $forma.OnShow := $forma.FormShow;
  $forma.AjustarRejillas;
  Application.Run;
end.
"@
[IO.File]::WriteAllBytes((Join-Path $Carpeta 'DEMO.dpr'), $enc.GetBytes(($dpr -replace "`r?`n", "`r`n")))

if ($Res) { Copy-Origen $Res (Join-Path $Carpeta 'DEMO.res') }

Write-Host "Demo preparada en $Carpeta (clase $clase, $($campos.Count) componentes)."
if ($resumen.Count) {
  Write-Host 'Componentes quitados (no son VCL estándar; los visuales que importen se conservan con -Conservar/-Usos o se simulan):'
  $resumen | ForEach-Object { Write-Host "  - $_" }
  if ($usosOriginal.Count) { Write-Host "Unidades no estándar del uses original (candidatas para -Usos): $($usosOriginal -join ', ')" }
}
if ($convertidos.Count) { Write-Host "Datasets con campos persistentes (llénalos con CreateDataSet y AppendRecord): $($convertidos -join ', ')." }
if ($graficas.Count) { Write-Host "Clases gráficas de las imágenes: $(@($graficas) -join ', ')." }
if ($sinUnidad.Count) { Write-Warning "Imágenes con clase gráfica desconocida ($($sinUnidad -join ', ')): no se verán. Agrega su unidad con -Usos." }
Write-Host 'Siguiente: escribir los datos simulados en FormShow de UDEMO.pas y ejecutar Capturar-Formulario.ps1.'
