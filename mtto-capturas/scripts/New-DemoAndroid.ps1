<#
.SYNOPSIS
  Prepara una demo Android para capturar pantallas con datos simulados (Jetpack Compose o layouts XML).

.DESCRIPTION
  Compose: extrae el proyecto completo de la punta (git archive) y agrega, en el source set debug
  (app/src/debug), una DemoActivity que dibuja la pantalla pedida con las mismas funciones
  @Composable del sistema. Con Hilt, la actividad lleva @AndroidEntryPoint y puede pedir los
  ViewModel reales con hiltViewModel().

  XML: arma un proyecto independiente con la carpeta res del módulo (layouts, estilos, colores,
  fuentes, drawables), las mismas bibliotecas de vistas del build.gradle original (appcompat,
  material, constraintlayout, cardview) y una DemoActivity que infla el layout y lo llena, como el
  FormShow de las demos Delphi. No necesita compilar el código del sistema (sirve para proyectos con
  Gradle/AGP antiguos).

  Escribe demo.json (tipo, namespace, applicationId) para Capturar-Android.ps1.

.PARAMETER Repo
  Carpeta del repositorio.
.PARAMETER Tip
  Rama o commit de donde se toman los fuentes.
.PARAMETER Carpeta
  Carpeta de trabajo de la demo (se crea; si existe, debe estar vacía).
.PARAMETER Modulo
  Módulo de la app dentro del repo.
.PARAMETER Tipo
  Compose o Xml. Si se omite, se detecta (buildFeatures compose = Compose).
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Repo,
  [Parameter(Mandatory)][string]$Tip,
  [Parameter(Mandatory)][string]$Carpeta,
  [string]$Modulo = 'app',
  [ValidateSet('', 'Compose', 'Xml')][string]$Tipo = ''
)
$ErrorActionPreference = 'Stop'
$CAP = Split-Path $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding $false
function Write-Texto($ruta, $texto) {
  New-Item -ItemType Directory -Force (Split-Path $ruta) | Out-Null
  [IO.File]::WriteAllText($ruta, $texto, $utf8)
}
function Show-Git($ruta) { (& cmd /c "git -C `"$Repo`" show `"${Tip}:$ruta`" 2>nul") -join "`n" }

if ((Test-Path $Carpeta) -and (Get-ChildItem $Carpeta -Force | Select-Object -First 1)) { throw "La carpeta $Carpeta no está vacía." }
New-Item -ItemType Directory -Force $Carpeta | Out-Null
$Carpeta = (Resolve-Path $Carpeta).Path

$gradle = Show-Git "$Modulo/build.gradle.kts"; $kts = $true
if (-not $gradle) { $gradle = Show-Git "$Modulo/build.gradle"; $kts = $false }
if (-not $gradle) { throw "No se encontró $Modulo/build.gradle(.kts) en $Tip." }
$manifiesto = Show-Git "$Modulo/src/main/AndroidManifest.xml"

if (-not $Tipo) { $Tipo = if ($gradle -match 'compose\s*=?\s*true') { 'Compose' } else { 'Xml' } }
$appId = if ($gradle -match 'applicationId\s*=?\s*"([^"]+)"') { $Matches[1] } else { '' }
$ns = if ($gradle -match 'namespace\s*=?\s*["'']([^"'']+)') { $Matches[1] } elseif ($manifiesto -match 'package="([^"]+)"') { $Matches[1] } else { $appId }
if (-not $appId) { $appId = $ns }
$minSdk = if ($gradle -match 'minSdk(?:Version)?\s*=?\s*(\d+)') { $Matches[1] } else { '24' }
$tema = if ($manifiesto -match '<activity[^>]*?android:theme="@style/([^"]+)"') { $Matches[1] } elseif ($manifiesto -match '<application[^>]*?android:theme="@style/([^"]+)"') { $Matches[1] } else { '' }
$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$localProps = "sdk.dir=$($sdk -replace '\\', '\\' -replace ':', '\:')`n"
$pkgDir = $ns -replace '\.', '/'

if ($Tipo -eq 'Compose') {
  $tar = Join-Path $Carpeta 'src.tar'
  & git -C $Repo archive -o $tar $Tip
  & "$env:SystemRoot\System32\tar.exe" -xf $tar -C $Carpeta; Remove-Item $tar
  Write-Texto "$Carpeta\local.properties" $localProps
  $hilt = $gradle -match 'hilt'
  Write-Texto "$Carpeta\$Modulo\src\debug\AndroidManifest.xml" @"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application>
        <activity android:name="$ns.demo.DemoActivity" android:exported="true"$(if ($tema) { " android:theme=`"@style/$tema`"" }) />
    </application>
</manifest>
"@
  Write-Texto "$Carpeta\$Modulo\src\debug\java\$pkgDir\demo\DemoActivity.kt" @"
package $ns.demo

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
$(if ($hilt) { "import dagger.hilt.android.AndroidEntryPoint`n" })
// Demo para capturas: dibuja la pantalla pedida (extra "pantalla") con datos simulados.
$(if ($hilt) { "@AndroidEntryPoint`n" })class DemoActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
        val pantalla = intent.getStringExtra("pantalla") ?: ""
        setContent { Pantalla(pantalla) }
    }
}

@Composable
fun Pantalla(pantalla: String) {
    when (pantalla) {
        // "home" -> { TemaDelSistema { HomeScreen(...) } }
        else -> Text("Pantalla '`$pantalla' sin definir en DemoActivity.kt")
    }
}
"@
}
else {
  # Proyecto independiente: res del módulo + bibliotecas de vistas del original.
  $tar = Join-Path $Carpeta 'res.tar'
  & git -C $Repo archive -o $tar $Tip -- "$Modulo/src/main/res"
  & "$env:SystemRoot\System32\tar.exe" -xf $tar -C $Carpeta; Remove-Item $tar
  if ($Modulo -ne 'app') { Move-Item "$Carpeta\$Modulo" "$Carpeta\app" }
  # Solo bibliotecas que dibujan vistas; el resto (red, BD, escáner) no hace falta.
  $deps = [regex]::Matches($gradle, '(?m)^\s*implementation\s*\(?\s*["'']([^"'']+)["'']') | ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $_ -match '^(androidx\.(appcompat|cardview|constraintlayout|recyclerview|legacy|core)|com\.google\.android\.material):' } |
    ForEach-Object { "    implementation(`"$_`")" }
  Copy-Item "$CAP\plantillas\android\*" $Carpeta -Recurse
  Write-Texto "$Carpeta\local.properties" $localProps
  Write-Texto "$Carpeta\settings.gradle.kts" @"
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "DEMO"
include(":app")
"@
  Write-Texto "$Carpeta\build.gradle.kts" @"
plugins {
    id("com.android.application") version "8.13.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
"@
  Write-Texto "$Carpeta\gradle.properties" "android.useAndroidX=true`nandroid.enableJetifier=true`nandroid.nonTransitiveRClass=false`norg.gradle.jvmargs=-Xmx2048m`n"
  Write-Texto "$Carpeta\app\build.gradle.kts" @"
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "$ns"
    compileSdk = 35
    defaultConfig { applicationId = "$appId.demo"; minSdk = $minSdk; targetSdk = 35; versionCode = 1; versionName = "demo" }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    lint { abortOnError = false; checkReleaseBuilds = false }
}
dependencies {
$($deps -join "`n")
    implementation("androidx.core:core-ktx:1.13.1")
}
"@
  $appId = "$appId.demo"
  Write-Texto "$Carpeta\app\src\main\AndroidManifest.xml" @"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="DEMO"$(if ($tema) { " android:theme=`"@style/$tema`"" })>
        <activity android:name="$ns.demo.DemoActivity" android:exported="true" />
    </application>
</manifest>
"@
  Write-Texto "$Carpeta\app\src\main\java\$pkgDir\demo\DemoActivity.kt" @"
package $ns.demo

import android.os.Bundle
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import $ns.R

// Demo para capturas: infla el layout de la pantalla pedida (extra "pantalla") y lo llena con datos simulados.
class DemoActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
        when (intent.getStringExtra("pantalla")) {
            // "main" -> { setContentView(R.layout.activity_main); ... }
            else -> setContentView(TextView(this).apply { text = "Pantalla sin definir en DemoActivity.kt" })
        }
    }
}
"@
}

$info = [ordered]@{ tipo = $Tipo; modulo = $(if ($Tipo -eq 'Xml') { 'app' } else { $Modulo }); namespace = $ns; applicationId = $appId; actividad = "$ns.demo.DemoActivity"; tema = $tema; repo = $Repo; tip = $Tip }
Write-Texto "$Carpeta\demo.json" ($info | ConvertTo-Json)
Write-Host "Demo $Tipo lista en $Carpeta"
Write-Host "  Actividad: $appId/$ns.demo.DemoActivity (tema: $(if ($tema) { $tema } else { 'el de la app' }))"
$pkgWin = $pkgDir -replace '/', '\'
$archivoDemo = if ($Tipo -eq 'Compose') { "$Modulo\src\debug\java\$pkgWin\demo\DemoActivity.kt" } else { "app\src\main\java\$pkgWin\demo\DemoActivity.kt" }
Write-Host "  Escribe cada pantalla en: $archivoDemo"
