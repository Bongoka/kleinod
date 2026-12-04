# Projekt: Game (Godot 4.7.2)

## Stand
- Spielidee, Genre, Stil und Zielplattform sind **noch nicht festgelegt**. Nichts davon annehmen, sondern Karl fragen.

## Technik
- Godot 4.7.2 Standard (kein .NET), Sprache: GDScript.
- Nur Godot-4-Syntax verwenden (z. B. `@export`, `@onready`, `await`, `super()`), keine Godot-3-Muster.
- Editor: `G:\Godot\Godot_v4.7.2-stable_win64.exe`
- Konsole/CLI: `G:\Godot\Godot_v4.7.2-stable_win64_console.exe`
- Renderer: Forward+, Physik: Jolt, Treiber: D3D12.

## Umgebung
- Windows 11, NVIDIA RTX 4090 (24 GB).
- ComfyUI Desktop, lokal auf `http://127.0.0.1:8188`.
  - Programm: `G:\Godot\Comfy Desktop\Comfy Desktop.exe`
  - Installation: `G:\Godot\Comfy Desktop Output\ComfyUI`
  - Modelle: `G:\Comfy-Desktop\ComfyUI-Shared\models`
- Bildmodell: FLUX 3 Image Klein (diffusion_models/flux3-image-klein-base-int8-convrot,
  text_encoders/qwen3vl_4b_int8_convrot, vae/flux2-vae).
  Lizenzbedingungen des Modells vor kommerzieller Nutzung prüfen.

## Grafik-Assets
- Nur lokal generieren, keine Cloud- oder Partner-Dienste, keine API-Keys.
- Keine SVG-Platzhalter als Ersatz für echte Assets.
- In 1024 px generieren, mit festem Seed (reproduzierbar), Seed notieren.
- Freisteller (transparenter Hintergrund) mit rembg.
- Workflows im API-Format unter `tools/comfy/workflows/`.
- Rohbilder bleiben im ComfyUI-Output; nur ausgewählte Assets ins Projekt.

## MCP-Server (.mcp.json)
- `godot-docs`: Godot-Doku durchsuchen. **Bei API-Fragen nachschlagen statt raten.**
  Lokal installiert in `.mcp-tools/` (npx-Start scheitert, weil das Paket auf eine .ts-Datei zeigt).
  Neu installieren: `npm install --prefix .mcp-tools @nuskey8/godot-docs-mcp@1.0.2`
- `godot`: Godot starten, Projekt ausführen, Debug-Ausgabe lesen, Projektinfo.
- `comfy`: lokales ComfyUI steuern (offizieller comfy-mcp aus `.venv-tools`, nur lokal).

## Arbeitsweise
- Klein anfangen, ein Schritt nach dem anderen.
- Nach jedem funktionierenden Schritt committen (Git, Branch `main`).
- Karl ist Einsteiger und testet selbst im Editor: Schritte kurz erklären,
  sagen, was er wo anklicken bzw. ausprobieren soll.
- Kommunikation auf Deutsch.
