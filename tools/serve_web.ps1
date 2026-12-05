# Startet einen kleinen lokalen Webserver für build/web und öffnet den Browser.
# Beenden mit Strg+C.
$root = Split-Path -Parent $PSScriptRoot
$py = "G:\Godot\Comfy Desktop Output\ComfyUI\standalone-env\python.exe"
Start-Process "http://localhost:8060"
& $py -I -m http.server 8060 --directory (Join-Path $root "build/web")
