# Baut das Spiel für Windows (.zip) und/oder Android (.apk).
# Aufruf:  powershell -ExecutionPolicy Bypass -File tools\export.ps1 [windows|android|web|all]
# Voraussetzung: Export-Vorlagen in Godot installiert (Editor -> Export-Vorlagen verwalten).
# Für Android zusätzlich: JDK 17 und Android SDK, Pfade in Godot unter
# Editor -> Editoreinstellungen -> Export -> Android eingetragen.
param([string]$Target = "all")

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$godot = Join-Path (Split-Path -Parent $root) "Godot_v4.7.2-stable_win64_console.exe"

function Export-Preset($preset, $out) {
    New-Item -ItemType Directory -Force (Split-Path -Parent (Join-Path $root $out)) | Out-Null
    Write-Host "== Export $preset -> $out"
    & $godot --headless --path $root --export-release $preset $out
    if (-not (Test-Path (Join-Path $root $out))) { throw "Export '$preset' fehlgeschlagen." }
}

if ($Target -in @("windows", "all")) {
    Export-Preset "Windows" "build/windows/Kleinod.exe"
    $zip = Join-Path $root "build/Kleinod-Windows.zip"
    if (Test-Path $zip) { Remove-Item $zip }
    Compress-Archive -Path (Join-Path $root "build/windows/*") -DestinationPath $zip
    Write-Host "Fertig: $zip"
}
if ($Target -in @("android", "all")) {
    Export-Preset "Android" "build/android/Kleinod.apk"
    Write-Host "Fertig: $(Join-Path $root 'build/android/Kleinod.apk')"
}
if ($Target -in @("web", "all")) {
    Export-Preset "Web" "build/web/index.html"
    # GitHub Pages: keine Jekyll-Verarbeitung, Dateien unverändert ausliefern
    New-Item -ItemType File -Force (Join-Path $root "build/web/.nojekyll") | Out-Null
    Write-Host "Fertig: $(Join-Path $root 'build/web')  (lokal testen: tools\serve_web.ps1)"
}
