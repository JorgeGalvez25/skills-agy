<#
.SYNOPSIS
  Prepara un proyecto C# de demostración que carga el diseño real (Designer.cs y .resx) de un
  formulario WinForms, para capturarlo funcionando con datos simulados.

.DESCRIPTION
  Extrae la carpeta del proyecto (.csproj) que contiene el formulario (de la punta de una rama con
  -Repo/-Tip, o de la copia de trabajo) a -Carpeta\src, sin tocar el repositorio. En esa copia:
  - quita del Designer.cs las suscripciones a eventos (+=) y los DataSource = typeof(...);
  - sustituye el .cs del formulario por uno de demostración (misma clase, constructor con
    InitializeComponent, método CargarDatos donde van los datos simulados y Main).
  Genera DEMO.csproj (WinExe, .NET 4.8) con el formulario, su .resx, Properties\Resources del
  proyecto, las referencias del .csproj original y las de -Incluir/-Referencias.
  El .cs original queda como <Forma>.original.cs para consultarlo.

.PARAMETER Forma
  Ruta del .cs del formulario (p. ej. NuevoAdicional\frmAddLitros.cs). Con -Tip, relativa a la raíz de -Repo.
.PARAMETER Incluir
  Archivos .cs adicionales que se compilan (controles de usuario, formulario base), relativos a -Repo.
  Se agregan también su .Designer.cs y .resx si existen.
.PARAMETER Referencias
  Rutas de ensamblados adicionales (.dll de terceros o de otros proyectos).
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Forma,
  [Parameter(Mandatory)][string]$Carpeta,
  [Parameter(Mandatory)][string]$Repo,
  [string]$Tip,
  [string[]]$Incluir = @(),
  [string[]]$Referencias = @()
)
$ErrorActionPreference = 'Stop'
$Repo = (Resolve-Path $Repo).Path
$Forma = $Forma -replace '/', '\'
New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null
$Carpeta = (Resolve-Path $Carpeta).Path
$src = Join-Path $Carpeta 'src'
if (Test-Path $src) { Remove-Item $src -Recurse -Force }
New-Item -ItemType Directory -Path $src | Out-Null

function Get-Lista([string]$Dir) {
  # Nombres de archivo de una carpeta del repo (en la punta o en la copia de trabajo).
  if ($Tip) {
    $arg = if ($Dir) { "$($Dir -replace '\\', '/')/" } else { '.' }
    @(git -C $Repo ls-tree --name-only $Tip -- $arg | ForEach-Object { Split-Path $_ -Leaf })
  } else { @(Get-ChildItem -LiteralPath (Join-Path $Repo $Dir) -File | ForEach-Object Name) }
}

# Proyecto que contiene el formulario: primer .csproj subiendo desde su carpeta.
$dir = Split-Path $Forma -Parent
$csproj = $null
while ($true) {
  $f = Get-Lista $dir | Where-Object { $_ -like '*.csproj' } | Select-Object -First 1
  if ($f) { $csproj = if ($dir) { Join-Path $dir $f } else { $f }; break }
  if (-not $dir) { throw "No se encontró el .csproj de $Forma." }
  $dir = Split-Path $dir -Parent
}
$dirProy = $dir

# Copia de la carpeta del proyecto y de -Incluir (solo lectura sobre el repositorio).
$rutas = @($(if ($dirProy) { $dirProy } else { '.' })) + ($Incluir | ForEach-Object { $_ -replace '/', '\' })
if ($Tip) {
  $tar = Join-Path $Carpeta 'src.tar'
  git -C $Repo archive -o $tar $Tip -- ($rutas | ForEach-Object { $_ -replace '\\', '/' })
  if ($LASTEXITCODE) { throw "git archive $Tip falló." }
  & "$env:SystemRoot\System32\tar.exe" -xf $tar -C $src
  Remove-Item $tar
} else {
  foreach ($r in $rutas) {
    $d = Join-Path $src (Split-Path $r -Parent)
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    Copy-Item -LiteralPath (Join-Path $Repo $r) -Destination $d -Recurse -Force
  }
}

$enc = New-Object Text.UTF8Encoding $true
function Read-Fuente([string]$Ruta) {
  # Fuentes en UTF-8 o, si no son UTF-8 válido, en Windows-1252.
  $b = [IO.File]::ReadAllBytes($Ruta)
  try { (New-Object Text.UTF8Encoding $false, $true).GetString($b).TrimStart([char]0xFEFF) }
  catch { [Text.Encoding]::GetEncoding(1252).GetString($b) }
}
$pForma = Join-Path $src $Forma
$base = $pForma -replace '\.cs$', ''
$pDis = "$base.Designer.cs"
if (-not (Test-Path $pDis)) { throw "No existe $($Forma -replace '\.cs$', '.Designer.cs'); la pantalla no se hizo con el diseñador de WinForms." }

# Designer.cs sin eventos ni tipos de datos de otros proyectos.
$quitadas = New-Object System.Collections.Generic.List[string]
$dis = foreach ($l in (Read-Fuente $pDis) -split "`r?`n") {
  if ($l -match '^\s*this\.[\w.]+\s*\+=' -or $l -match '\.DataSource = typeof\(') { $quitadas.Add($l.Trim()); continue }
  $l
}
[IO.File]::WriteAllLines($pDis, $dis, $enc)
$texto = $dis -join "`n"
if ($texto -notmatch '(?m)^namespace ([\w.]+)') { throw 'No se encontró el namespace en el Designer.cs.' }
$ns = $Matches[1]
if ($texto -notmatch 'partial class (\w+)') { throw 'No se encontró la clase en el Designer.cs.' }
$clase = $Matches[1]

# Clase base y usings del .cs original.
$orig = Read-Fuente $pForma
Move-Item $pForma "$base.original.cs" -Force
$padre = if ($orig -match "partial class $clase\s*:\s*([\w.]+)") { $Matches[1] } else { 'Form' }
$usings = @([regex]::Matches($orig, '(?m)^using System[\w.]*;') | ForEach-Object Value) +
  'using System;', 'using System.Data;', 'using System.Drawing;', 'using System.Windows.Forms;' | Select-Object -Unique

$demo = @"
$($usings -join "`r`n")

namespace $ns
{
    public partial class $clase : $padre
    {
        public $clase()
        {
            InitializeComponent();
        }

        protected override void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            CargarDatos();
        }

        private void CargarDatos()
        {
            // DATOS SIMULADOS
        }

        // Posición de los controles en la ventana, para las flechas de Capturar-Formulario.ps1 -Marcar.
        protected override void WndProc(ref Message m)
        {
            if (m.Msg != 0x0400 + 77) { base.WndProc(ref m); return; }
            var l = new System.Collections.Generic.List<string> { "VENTANA;" + Width };
            Action<Control> agregar = null;
            agregar = c =>
            {
                foreach (Control h in c.Controls)
                {
                    if (!h.Visible) continue;
                    var r = c.RectangleToScreen(h.Bounds);
                    if (h.Name != "") l.Add(string.Format("{0};{1};{2};{3};{4}", h.Name, r.X - Left, r.Y - Top, r.Width, r.Height));
                    var ts = h as ToolStrip;
                    if (ts != null)
                        foreach (ToolStripItem i in ts.Items)
                        {
                            var ri = ts.RectangleToScreen(i.Bounds);
                            if (i.Visible && i.Name != "") l.Add(string.Format("{0};{1};{2};{3};{4}", i.Name, ri.X - Left, ri.Y - Top, ri.Width, ri.Height));
                        }
                    agregar(h);
                }
            };
            agregar(this);
            System.IO.File.WriteAllLines(System.IO.Path.Combine(Application.StartupPath, "marcas.txt"), l.ToArray());
        }

        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new $clase());
        }
    }
}
"@
[IO.File]::WriteAllText($pForma, $demo, $enc)

# DEMO.csproj con las referencias y recursos del proyecto original.
[xml]$xp = [IO.File]::ReadAllText((Join-Path $src $csproj))
$ns0 = New-Object Xml.XmlNamespaceManager $xp.NameTable
$ns0.AddNamespace('m', 'http://schemas.microsoft.com/developer/msbuild/2003')
$raiz = $xp.SelectSingleNode('//m:RootNamespace', $ns0).InnerText
$icono = $xp.SelectSingleNode('//m:ApplicationIcon', $ns0)
$dirOrigen = Join-Path $Repo $dirProy
$items = New-Object System.Collections.Generic.List[string]
foreach ($r in $xp.SelectNodes('//m:Reference', $ns0)) {
  $h = $r.SelectSingleNode('m:HintPath', $ns0)
  if ($h) {
    $dll = [IO.Path]::GetFullPath((Join-Path $dirOrigen $h.InnerText))
    if (Test-Path $dll) { $items.Add("    <Reference Include=`"$($r.Include)`"><HintPath>$dll</HintPath></Reference>") }
  } else { $items.Add("    <Reference Include=`"$($r.Include)`" />") }
}
foreach ($dll in $Referencias) { $items.Add("    <Reference Include=`"$([IO.Path]::GetFileNameWithoutExtension($dll))`"><HintPath>$((Resolve-Path $dll).Path)</HintPath></Reference>") }
$nombres = $xp.SelectNodes('//m:Reference', $ns0) | ForEach-Object { ($_.Include -split ',')[0] }
foreach ($n in 'System', 'System.Data', 'System.Drawing', 'System.Windows.Forms', 'System.Xml', 'System.Core') {
  if ($nombres -notcontains $n) { $items.Add("    <Reference Include=`"$n`" />") }
}

function Add-Forma([string]$Cs) {
  # Un .cs con su .Designer.cs y .resx (relativos a DEMO.csproj).
  $b = $Cs -replace '\.cs$', ''; $n = Split-Path $Cs -Leaf
  $items.Add("    <Compile Include=`"$Cs`" />")
  if (Test-Path (Join-Path $Carpeta "$b.Designer.cs")) { $items.Add("    <Compile Include=`"$b.Designer.cs`"><DependentUpon>$n</DependentUpon></Compile>") }
  if (Test-Path (Join-Path $Carpeta "$b.resx")) { $items.Add("    <EmbeddedResource Include=`"$b.resx`"><DependentUpon>$n</DependentUpon></EmbeddedResource>") }
}
Add-Forma "src\$Forma"
foreach ($i in $Incluir) { Add-Forma "src\$($i -replace '/', '\')" }

$prop = if ($dirProy) { "src\$dirProy\Properties" } else { 'src\Properties' }
if ((Test-Path (Join-Path $Carpeta "$prop\Resources.resx"))) {
  # LogicalName conserva el nombre del recurso del proyecto original (RootNamespace.Properties.Resources).
  $items.Add("    <Compile Include=`"$prop\Resources.Designer.cs`" />")
  $items.Add("    <EmbeddedResource Include=`"$prop\Resources.resx`"><LogicalName>$raiz.Properties.Resources.resources</LogicalName></EmbeddedResource>")
}
$ico = if ($icono) { "src\$(if ($dirProy) { "$dirProy\" })$($icono.InnerText)" }
$ico = if ($ico -and (Test-Path (Join-Path $Carpeta $ico))) { "    <ApplicationIcon>$ico</ApplicationIcon>" } else { '' }

@"
<?xml version="1.0" encoding="utf-8"?>
<Project ToolsVersion="15.0" DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <PropertyGroup>
    <Configuration>Debug</Configuration>
    <Platform>AnyCPU</Platform>
    <PlatformTarget>x86</PlatformTarget>
    <OutputType>WinExe</OutputType>
    <AssemblyName>DEMO</AssemblyName>
    <RootNamespace>$raiz</RootNamespace>
    <TargetFrameworkVersion>v4.8</TargetFrameworkVersion>
    <OutputPath>.\</OutputPath>
    <StartupObject>$ns.$clase</StartupObject>
    <GenerateResourceUsePreserializedResources>false</GenerateResourceUsePreserializedResources>
    <AutoGenerateBindingRedirects>false</AutoGenerateBindingRedirects>
$ico
  </PropertyGroup>
  <ItemGroup>
$($items -join "`r`n")
  </ItemGroup>
  <Import Project="`$(MSBuildToolsPath)\Microsoft.CSharp.targets" />
</Project>
"@ | Set-Content -LiteralPath (Join-Path $Carpeta 'DEMO.csproj') -Encoding UTF8

Write-Host "Demo preparada en $Carpeta (clase $ns.$clase : $padre)."
Write-Host "Datos simulados en: $pForma (método CargarDatos). Original para consultar: $base.original.cs"
if ($padre -notmatch '^(System\.Windows\.Forms\.)?Form$') { Write-Host "Aviso: hereda de $padre; inclúyalo con -Incluir (su .cs, .Designer.cs y .resx) o la demo no compilará." }
$ajenos = [regex]::Matches($texto, 'new ([\w.]+)\(') | ForEach-Object { $_.Groups[1].Value } |
  Where-Object { $_ -notmatch '^System\.' } | Select-Object -Unique
if ($ajenos) {
  Write-Host 'Tipos que no son del framework (vienen del proyecto, de -Incluir o de una referencia; si no compilan, agréguelos):'
  $ajenos | ForEach-Object { Write-Host "  - $_" }
}
if ($quitadas.Count) { Write-Host "Se quitaron del Designer.cs $($quitadas.Count) líneas de eventos o DataSource = typeof(...)." }
Write-Host 'Siguiente: escribir los datos simulados en CargarDatos y ejecutar Capturar-Formulario.ps1.'
