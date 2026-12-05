# Baut die Web-Version neu und lädt sie nach GitHub Pages hoch.
# Spiel danach unter https://bongoka.github.io/kleinod-web/ (nach 1-2 Minuten).
# Aufruf:  powershell -ExecutionPolicy Bypass -File tools\deploy_web.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot "export.ps1") web
$web = Join-Path $root "build/web"
git -C $web add -A
git -C $web commit -m "Web-Version aktualisiert $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
git -C $web push
Write-Host "Hochgeladen: https://bongoka.github.io/kleinod-web/"
