# Die Web-Version wird jetzt automatisch von GitHub gebaut (.github/workflows/pages.yml),
# sobald etwas auf main gepusht wird. Dieses Skript pusht nur noch den aktuellen Stand.
# Spiel danach unter https://bongoka.github.io/kleinod/ (nach ein paar Minuten).
# Fortschritt: https://github.com/Bongoka/Kleinod/actions
# Aufruf:  powershell -ExecutionPolicy Bypass -File tools\deploy_web.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
git -C $root push origin main
Write-Host "Gepusht. GitHub baut jetzt die Web-Version: https://github.com/Bongoka/Kleinod/actions"
