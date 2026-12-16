<#
.SYNOPSIS
  Compila una demo Android (New-DemoAndroid.ps1), la ejecuta en un emulador del tamaño indicado y
  guarda la captura de la pantalla pedida.

.DESCRIPTION
  Compila con Gradle (assembleDebug) usando un JDK 17 o 21 (JAVA_HOME, ~/.jdks o el de Android
  Studio), crea si falta un AVD "mtto_<ancho>x<alto>_<dpi>" con la imagen de sistema instalada,
  lo arranca sin ventana si no está corriendo, instala el APK, abre DemoActivity con el extra
  "pantalla" y captura con screencap. La demo oculta las barras del sistema: la captura es el área de la app.
  El emulador queda encendido para las siguientes capturas; -Apagar lo cierra al terminar.

.PARAMETER Carpeta
  Carpeta de la demo (la que tiene demo.json).
.PARAMETER Pantalla
  Valor del extra "pantalla" que DemoActivity usa para elegir qué dibujar.
.PARAMETER Salida
  Ruta del .png.
.PARAMETER Ancho
  Ancho de la pantalla del dispositivo en píxeles (orientación natural del equipo: si es mayor que
  el alto, el equipo es horizontal).
.PARAMETER Alto
  Alto en píxeles.
.PARAMETER Dpi
  Densidad (160 = mdpi, 1 dp = 1 px; 320 = xhdpi, 1 dp = 2 px).
.PARAMETER Espera
  Milisegundos después de abrir la actividad antes de capturar.
.PARAMETER SinCompilar
  Usa el APK ya compilado.
.PARAMETER Marcar
  Áreas que se señalan con flecha roja, en píxeles de la captura: "x,y,ancho,alto[,lado]".
.PARAMETER Apagar
  Apaga el emulador al terminar.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Carpeta,
  [Parameter(Mandatory)][string]$Pantalla,
  [Parameter(Mandatory)][string]$Salida,
  [int]$Ancho = 720,
  [int]$Alto = 1280,
  [int]$Dpi = 320,
  [int]$Espera = 2500,
  [switch]$SinCompilar,
  [string[]]$Marcar,
  [switch]$Apagar
)
$ErrorActionPreference = 'Stop'
$Carpeta = (Resolve-Path $Carpeta).Path
$info = Get-Content "$Carpeta\demo.json" -Raw | ConvertFrom-Json
$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$adb = "$sdk\platform-tools\adb.exe"
$emu = "$sdk\emulator\emulator.exe"

function Find-Jdk {
  $cands = @()
  if ($env:JAVA_HOME) { $cands += $env:JAVA_HOME }
  $cands += Get-ChildItem "$env:USERPROFILE\.jdks" -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object FullName
  $cands += 'C:\Program Files\Android\Android Studio\jbr'
  foreach ($c in $cands) {
    $java = Join-Path $c 'bin\java.exe'
    if (-not (Test-Path $java)) { continue }
    $v = (& cmd /c "`"$java`" -version 2>&1" | Select-Object -First 1)
    if ($v -match '"(17|21)[\."]') { return $c }
  }
  throw 'No se encontró un JDK 17 o 21 (Gradle 8 no acepta versiones más nuevas). Descomprime uno en ~/.jdks.'
}

# 1. Compilar
$apk = Get-ChildItem "$Carpeta\$($info.modulo)\build\outputs\apk\debug\*.apk" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $SinCompilar -or -not $apk) {
  $env:JAVA_HOME = Find-Jdk
  $ErrorActionPreference = 'Continue'
  Push-Location $Carpeta; [Environment]::CurrentDirectory = $Carpeta
  & "$Carpeta\gradlew.bat" assembleDebug --console=plain -q 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch '^w: ' } | Write-Host
  $codigo = $LASTEXITCODE
  Pop-Location; $ErrorActionPreference = 'Stop'
  if ($codigo) { throw "No compiló la demo (código $LASTEXITCODE). Corrige DemoActivity.kt y repite." }
  $apk = Get-ChildItem "$Carpeta\$($info.modulo)\build\outputs\apk\debug\*.apk" | Select-Object -First 1
}

# 2. Emulador del tamaño pedido
$avd = "mtto_${Ancho}x${Alto}_$Dpi"
$avdDir = "$env:USERPROFILE\.android\avd"
if (-not (Test-Path "$avdDir\$avd.avd")) {
  $img = Get-ChildItem "$sdk\system-images" -Recurse -Filter 'system.img' -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $img) { throw 'No hay imagen de sistema del emulador (sdkmanager "system-images;android-35;google_apis;x86_64").' }
  $rel = $img.Directory.FullName.Substring($sdk.Length + 1) + '\'
  $partes = $rel.TrimEnd('\').Split('\')
  New-Item -ItemType Directory -Force "$avdDir\$avd.avd" | Out-Null
  [IO.File]::WriteAllText("$avdDir\$avd.ini", "avd.ini.encoding=UTF-8`npath=$avdDir\$avd.avd`npath.rel=avd\$avd.avd`ntarget=$($partes[1])`n")
  $cfg = @"
AvdId=$avd
avd.ini.displayname=$avd
abi.type=$($partes[3])
hw.cpu.arch=x86_64
image.sysdir.1=$rel
tag.id=$($partes[2])
target=$($partes[1])
hw.lcd.width=$Ancho
hw.lcd.height=$Alto
hw.lcd.density=$Dpi
hw.initialOrientation=$(if ($Ancho -gt $Alto) { 'landscape' } else { 'portrait' })
hw.keyboard=yes
hw.mainKeys=no
hw.ramSize=2048
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader_indirect
disk.dataPartition.size=2G
showDeviceFrame=no
skin.dynamic=yes
skin.name=${Ancho}x$Alto
skin.path=_no_skin
fastboot.forceColdBoot=yes
"@
  [IO.File]::WriteAllText("$avdDir\$avd.avd\config.ini", $cfg)
  Write-Host "AVD creado: $avd"
}

function Get-Serial {
  $lista = & $adb devices
  # Las imágenes con Google Play piden autorizar la llave de adb; reiniciar el servidor la vuelve a ofrecer.
  # Solo si no hay otro emulador en uso: reiniciar el servidor desconecta a los demás.
  if (($lista -match 'emulator-\d+\s+unauthorized') -and -not ($lista -match 'emulator-\d+\s+device$')) { & $adb kill-server | Out-Null; & $adb start-server 2>&1 | Out-Null; Start-Sleep 3; $lista = & $adb devices }
  foreach ($l in $lista | Select-Object -Skip 1) {
    if ($l -match '^(emulator-\d+)\s+device') {
      $s = $Matches[1]
      $n = (& $adb -s $s emu avd name 2>$null | Select-Object -First 1)
      if ("$n".Trim() -eq $avd) { return $s }
    }
  }
}
$serial = Get-Serial
if (-not $serial) {
  Write-Host "Arrancando emulador $avd..."
  Start-Process $emu -ArgumentList "-avd $avd -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect" -WindowStyle Hidden
  $limite = (Get-Date).AddMinutes(6)
  while (-not ($serial = Get-Serial)) { if ((Get-Date) -gt $limite) { throw 'El emulador no arrancó.' }; Start-Sleep 3 }
  while ((& $adb -s $serial shell getprop sys.boot_completed 2>$null) -ne '1') { if ((Get-Date) -gt $limite) { throw 'El emulador no terminó de arrancar.' }; Start-Sleep 3 }
  & $adb -s $serial shell settings put global window_animation_scale 0
  & $adb -s $serial shell settings put global transition_animation_scale 0
  & $adb -s $serial shell settings put global animator_duration_scale 0
  & $adb -s $serial shell settings put system font_scale 1.0
}

# 3. Instalar, abrir y capturar
& $adb -s $serial wait-for-device
& $adb -s $serial shell settings put secure immersive_mode_confirmations confirmed
& $adb -s $serial install -r -t $apk.FullName | Out-Null
if ($LASTEXITCODE) { throw 'No se pudo instalar el APK.' }
& $adb -s $serial shell am force-stop $info.applicationId
& $adb -s $serial shell am start -W -n "$($info.applicationId)/$($info.actividad)" --es pantalla $Pantalla | Out-Null
Start-Sleep -Milliseconds $Espera
New-Item -ItemType Directory -Force (Split-Path $Salida) | Out-Null
& $adb -s $serial shell screencap -p /sdcard/mtto_cap.png
& $adb -s $serial pull /sdcard/mtto_cap.png $Salida | Out-Null
& $adb -s $serial shell rm /sdcard/mtto_cap.png
if (-not (Test-Path $Salida) -or (Get-Item $Salida).Length -eq 0) { throw "No se obtuvo la captura ($Salida vacío): el emulador se desconectó. Repite con -SinCompilar." }
$err = & $adb -s $serial logcat -d -t 200 AndroidRuntime:E '*:S' 2>$null | Select-String 'FATAL EXCEPTION' -Context 0, 8
& $adb -s $serial logcat -c
if ($err) { Write-Warning "La demo falló:`n$($err | Out-String)" }
if ($Marcar) { & "$PSScriptRoot\Marcar-Captura.ps1" -Imagen $Salida -Rect $Marcar }
if ($Apagar) { & $adb -s $serial emu kill | Out-Null }
Write-Host "Captura: $Salida"
