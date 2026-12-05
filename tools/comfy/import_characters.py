"""Uebernimmt die ausgewaehlten Figuren (Toon-Stil E, style_toon.py) ins Projekt.

Aufruf (ComfyUI-Python, dort sind numpy/scipy/PIL dabei):
  "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/comfy/import_characters.py

Ergebnis in assets/characters/:
  <figur>_full.png      Ganzkoerper, freigestellt (transparent), laengste Seite FULL_SIDE
  <figur>_portrait.jpg  Dialog-Portraet mit Aquarell-Hintergrund, PORTRAIT_SIDE x PORTRAIT_SIDE
  maus_work.png         Arbeitspose fuer Mine/Holzfaellen (leere Pfoten), laengste Seite WORK_SIDE
Freistellen wie key_assets.py (weisser Hintergrund vom Rand aus geflutet).
"""
import glob
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from key_assets import key  # noqa: E402

SRC = "G:/Comfy-Desktop/ComfyUI-Shared/output"
DST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "characters")
FULL_SIDE = 768
PORTRAIT_SIDE = 1024

# figur im Projekt: (Figur in style_toon.py, Variante Ganzkoerper, Variante Portraet)
# Seeds: style_toon.seed("E", figur, art, variante)
PICKS = {
    "maus": ("maus", 3, 2),
    "baer": ("baer", 1, 1),
    "kroete": ("kroete", 1, 2),
    "fuchs": ("fuchs", 3, 2),
    "hahn": ("hahn", 1, 1),
    "rabe": ("rabe", 1, 1),
    "eule": ("eule4", 3, 2),
    # Arbeitspose (Mine/Holzfaellen), ohne Portraet; das Spiel zeichnet das Werkzeug an die Pfoten
    "maus_work": ("maus_work", 3, None),
}
WORK_SIDE = 400
# Ganzkoerper, die nach links schauen, werden gespiegelt: das Spiel erwartet Blick nach rechts (flip_h beim Laufen nach links).
MIRROR = {"rabe", "hahn"}

# Eingeschlossene Hintergrund-Luecken (Punkt im Rohbild, 832x1216), die mit freigestellt werden.
# Nicht per Farbe automatisch: Augen und Zaehne sind genauso reinweiss.
HOLES = {
    "maus": [(262, 558)],               # zwischen Spitzhackenstiel und Kopf
    "baer": [(337, 408), (621, 542)],   # zwischen Axtblatt und Kopf, unter dem Stiel
}


def newest(prefix):
    files = sorted(glob.glob(os.path.join(SRC, prefix + "_*.png")), key=os.path.getmtime)
    if not files:
        raise SystemExit("fehlt im ComfyUI-Output: " + prefix)
    return files[-1]


def main():
    os.makedirs(DST, exist_ok=True)
    only = sys.argv[1:]
    for name, (src, vf, vp) in PICKS.items():
        if only and name not in only:
            continue
        full = newest("toon_E_%s_full_v%d" % (src, vf))
        if vp is None:
            size = key(full, os.path.join(DST, name + ".png"), WORK_SIDE, HOLES.get(name, ()))
            print(name, size, "<-", os.path.basename(full))
            continue
        out_full = os.path.join(DST, name + "_full.png")
        size = key(full, out_full, FULL_SIDE, HOLES.get(name, ()))
        if name in MIRROR:
            Image.open(out_full).transpose(Image.FLIP_LEFT_RIGHT).save(out_full)
        por = Image.open(newest("toon_E_%s_portrait_v%d" % (src, vp))).convert("RGB")
        if por.width != PORTRAIT_SIDE:
            por = por.resize((PORTRAIT_SIDE, PORTRAIT_SIDE), Image.LANCZOS)
        por.save(os.path.join(DST, name + "_portrait.jpg"), quality=92)
        print(name, "full", size, "<-", os.path.basename(full))


if __name__ == "__main__":
    main()
