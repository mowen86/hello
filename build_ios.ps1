# Assemble iOS Flutter project (and build IPA on macOS with Xcode).
# Usage: powershell -ExecutionPolicy Bypass -File .\build_ios.ps1

$ErrorActionPreference = 'Stop'
$PlatformDir = $PSScriptRoot
$RootDir = Split-Path -Parent $PlatformDir
$SharedSrc = Join-Path $RootDir '手机播放器'
$ConfigFile = Join-Path $PlatformDir 'app_config.yaml'
$PlistTemplate = Join-Path $PlatformDir 'Info.plist.template'

function Read-Config([string]$Path) {
    $map = @{}
    foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        $t = $line.Trim()
        if ($t -eq '' -or $t.StartsWith('#')) { continue }
        $idx = $t.IndexOf(':')
        if ($idx -gt 0) {
            $map[$t.Substring(0, $idx).Trim()] = $t.Substring($idx + 1).Trim()
        }
    }
    return $map
}

$cfg = Read-Config $ConfigFile
$appName = $cfg['app_name']
$org = $cfg['org']
$projectName = $cfg['project_name']
$bundleId = $cfg['bundle_id']
$version = $cfg['version']

$flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
if (-not $flutter) {
    throw 'Flutter SDK not found in PATH. Install Flutter and add flutter\bin to PATH.'
}
Write-Host "Using Flutter: $flutter"

$WorkRoot = Join-Path $env:TEMP 'mobile_player_build'
$WorkDir = Join-Path $WorkRoot ('ios_' + $projectName)
if (Test-Path -LiteralPath $WorkDir) { Remove-Item -LiteralPath $WorkDir -Recurse -Force }
New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null

Write-Host "Syncing shared Flutter source to $WorkDir"
$rc = robocopy $SharedSrc $WorkDir /E /XD '.dart_tool' 'build' '_build' '输出' /NFL /NDL /NJH /NJS /NP
if ($LASTEXITCODE -gt 7) { throw "robocopy failed with code $LASTEXITCODE" }

Push-Location -LiteralPath $WorkDir
try {
    Write-Host 'Generating iOS platform scaffolding...'
    & flutter create --platforms=ios --org $org --project-name $projectName $WorkDir
    if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }

    $plist = (Get-Content -LiteralPath $PlistTemplate -Raw -Encoding UTF8).
        Replace('{{APP_NAME}}', $appName)
    $plistPath = Join-Path $WorkDir 'ios/Runner/Info.plist'
    [System.IO.File]::WriteAllText($plistPath, $plist, (New-Object System.Text.UTF8Encoding($false)))

    $podFile = Join-Path $WorkDir 'ios/Podfile'
    if (Test-Path -LiteralPath $podFile) {
        $pod = Get-Content -LiteralPath $podFile -Raw -Encoding UTF8
        $pod = [regex]::Replace($pod, "platform :ios, '[^']+'", ("platform :ios, '" + $cfg['deployment_target'] + "'"))
        [System.IO.File]::WriteAllText($podFile, $pod, (New-Object System.Text.UTF8Encoding($false)))
    }

    $projFile = Join-Path $WorkDir 'ios/Runner.xcodeproj/project.pbxproj'
    if (Test-Path -LiteralPath $projFile) {
        $proj = Get-Content -LiteralPath $projFile -Raw -Encoding UTF8
        $proj = [regex]::Replace($proj, 'PRODUCT_BUNDLE_IDENTIFIER = [^;]+;', ('PRODUCT_BUNDLE_IDENTIFIER = ' + $bundleId + ';'))
        [System.IO.File]::WriteAllText($projFile, $proj, (New-Object System.Text.UTF8Encoding($false)))
    }

    Write-Host 'Resolving dependencies...'
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }

    $outDir = Join-Path $PlatformDir '输出'
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null

    $isMac = ($IsMacOS -eq $true)
    if ($isMac) {
        Write-Host 'Building release IPA on macOS...'
        & flutter build ipa --release
        if ($LASTEXITCODE -ne 0) { throw 'flutter build ipa failed' }
        $ipa = Join-Path $WorkDir 'build/ios/ipa/*.ipa'
        $found = Get-Item -Path $ipa -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) {
            $outFile = Join-Path $outDir ("app_ios_v" + $version + ".ipa")
            Copy-Item -LiteralPath $found.FullName -Destination $outFile -Force
            Write-Host "DONE: $outFile"
        }
    }
    else {
        # Windows cannot compile iOS binaries; export a ready-to-open Xcode project.
        $zipFile = Join-Path $outDir ("xcode_project_v" + $version + ".zip")
        if (Test-Path -LiteralPath $zipFile) { Remove-Item -LiteralPath $zipFile -Force }
        Compress-Archive -Path (Join-Path $WorkDir '*') -DestinationPath $zipFile
        Write-Host "PROJECT READY: $zipFile"
        Write-Host 'NOTE: iOS IPA compilation requires macOS + Xcode. Copy the zip to a Mac,'
        Write-Host '      unzip, run "flutter pub get", then "flutter build ipa --release".'
    }
}
finally {
    Pop-Location
}
