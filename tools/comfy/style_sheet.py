"""Baut aus den Stil-Testbildern (style_explore.py) eine Uebersicht pro Stil.

Aufruf (ComfyUI-Python, dort ist PIL dabei):
  "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/comfy/style_sheet.py <ausgabeordner>
Ergebnis: <ausgabeordner>/stil_<X>.jpg
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

SRC = "G:/Comfy-Desktop/ComfyUI-Shared/output"
NAMES = {"A": "A - Tusche & Aquarell", "B": "B - Gouache-Holzschnitt", "C": "C - Leuchtende Nacht", "D": "D - Bilderbuch kraeftig"}
CHARS = ["hahn", "rabe", "eule"]
CELL = 560


def newest(prefix):
    files = sorted(glob.glob(os.path.join(SRC, prefix + "_*.png")), key=os.path.getmtime)
    return files[-1] if files else None


def fit(img, w, h):
    img = img.copy()
    img.thumbnail((w, h))
    canvas = Image.new("RGB", (w, h), (250, 247, 240))
    canvas.paste(img, ((w - img.width) // 2, (h - img.height) // 2))
    return canvas


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    try:
        font = ImageFont.truetype("arialbd.ttf", 40)
    except OSError:
        font = ImageFont.load_default()
    for st, title in NAMES.items():
        full_h = int(CELL * 1216 / 832)
        sheet = Image.new("RGB", (CELL * 3, 70 + CELL + full_h), (250, 247, 240))
        d = ImageDraw.Draw(sheet)
        d.text((20, 14), title, fill=(30, 30, 30), font=font)
        found = 0
        for i, ch in enumerate(CHARS):
            p = newest("stil_%s_%s_portrait" % (st, ch))
            f = newest("stil_%s_%s_full" % (st, ch))
            if p:
                sheet.paste(fit(Image.open(p).convert("RGB"), CELL, CELL), (i * CELL, 70))
                found += 1
            if f:
                sheet.paste(fit(Image.open(f).convert("RGB"), CELL, full_h), (i * CELL, 70 + CELL))
                found += 1
        if found:
            path = os.path.join(out, "stil_%s.jpg" % st)
            sheet.save(path, quality=88)
            print(path, found, "Bilder")


if __name__ == "__main__":
    main()
