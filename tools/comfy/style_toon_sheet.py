"""Uebersicht fuer style_toon.py: pro Stil und Variante ein Blatt.

Reihe 1: Dialog-Portraets, Reihe 2: Ganzkoerper, Reihe 3: Lesbarkeits-Test
(schwarze Silhouette und Figur in Spielgroesse nebeneinander).

Aufruf (ComfyUI-Python, dort sind numpy/scipy/PIL dabei):
  "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/comfy/style_toon_sheet.py <ausgabeordner> [eule]
Mit "eule": Vergleichsblatt der ueberarbeiteten Eule (eule2).
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

SRC = "G:/Comfy-Desktop/ComfyUI-Shared/output"
TITLES = {"E": "E - Toon flach", "F": "F - Toon mit Aquarell-Fuellung"}
CHARS = ["hahn", "rabe", "eule"]
CELL = 560
BG = (250, 247, 240)
GAME_H = 150  # ungefaehre Figurenhoehe im Spiel


def newest(prefix):
    files = sorted(glob.glob(os.path.join(SRC, prefix + "_*.png")), key=os.path.getmtime)
    return files[-1] if files else None


def fit(img, w, h, bg=BG):
    img = img.copy()
    img.thumbnail((w, h), Image.LANCZOS)
    canvas = Image.new("RGB", (w, h), bg)
    canvas.paste(img, ((w - img.width) // 2, (h - img.height) // 2), img if img.mode == "RGBA" else None)
    return canvas


def cutout(img):
    """Weissen Hintergrund vom Rand aus entfernen -> RGBA, auf Inhalt zugeschnitten."""
    a = np.asarray(img.convert("RGB")).astype(np.int16)
    cand = (255 - a.min(axis=2)) < 28
    lab, _ = ndimage.label(cand)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    rgba = np.dstack([a.astype(np.uint8), alpha])
    out = Image.fromarray(rgba, "RGBA")
    return out.crop(out.getbbox())


def silhouette(rgba):
    alpha = rgba.split()[3]
    black = Image.new("RGBA", rgba.size, (20, 20, 20, 255))
    black.putalpha(alpha)
    return black


def small(rgba, h):
    w = max(1, round(rgba.width * h / rgba.height))
    return rgba.resize((w, h), Image.LANCZOS)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    try:
        font = ImageFont.truetype("arialbd.ttf", 40)
        font_s = ImageFont.truetype("arial.ttf", 26)
    except OSError:
        font = font_s = ImageFont.load_default()
    full_h = int(CELL * 1216 / 832)
    test_h = GAME_H + 70
    for st, title in TITLES.items():
        for v in (1, 2):
            sheet = Image.new("RGB", (CELL * 3, 70 + CELL + full_h + test_h), BG)
            d = ImageDraw.Draw(sheet)
            d.text((20, 14), "%s  /  Variante %d" % (title, v), fill=(30, 30, 30), font=font)
            y_test = 70 + CELL + full_h
            d.text((20, y_test + 10), "Kurzer Blick: Silhouette + Spielgroesse", fill=(90, 90, 90), font=font_s)
            found = 0
            for i, ch in enumerate(CHARS):
                p = newest("toon_%s_%s_portrait_v%d" % (st, ch, v))
                f = newest("toon_%s_%s_full_v%d" % (st, ch, v))
                if p:
                    sheet.paste(fit(Image.open(p).convert("RGB"), CELL, CELL), (i * CELL, 70))
                    found += 1
                if f:
                    img = Image.open(f).convert("RGB")
                    sheet.paste(fit(img, CELL, full_h), (i * CELL, 70 + CELL))
                    cut = cutout(img)
                    sil = small(silhouette(cut), GAME_H)
                    fig = small(cut, GAME_H)
                    x = i * CELL + (CELL - sil.width - fig.width - 30) // 2
                    sheet.paste(sil, (x, y_test + 55), sil)
                    sheet.paste(fig, (x + sil.width + 30, y_test + 55), fig)
                    found += 1
            if found:
                path = os.path.join(out, "toon_%s_v%d.jpg" % (st, v))
                sheet.save(path, quality=88)
                print(path, found, "Bilder")


if __name__ == "__main__" and (len(sys.argv) < 3 or sys.argv[2] != "eule"):
    main()


def owl_sheet(out):
    """Vergleich der neuen Eulen (eule2) + Gruppen-Silhouette mit Hahn und Rabe aus E v1."""
    font = ImageFont.truetype("arialbd.ttf", 40)
    font_s = ImageFont.truetype("arial.ttf", 26)
    cw, fh = 420, int(420 * 1216 / 832)
    sheet = Image.new("RGB", (cw * 4, 70 + fh + 230 + 520 + 300), BG)
    d = ImageDraw.Draw(sheet)
    d.text((20, 14), "Eule neu - Stil E  (Varianten 1-4)", fill=(30, 30, 30), font=font)
    cuts = {}
    for v in range(1, 5):
        f = newest("toon_E_eule2_full_v%d" % v)
        img = Image.open(f).convert("RGB")
        sheet.paste(fit(img, cw, fh), ((v - 1) * cw, 70))
        d.text(((v - 1) * cw + 15, 80), str(v), fill=(30, 30, 30), font=font)
        cut = cutout(img)
        cuts[v] = cut
        sil, fig = small(silhouette(cut), GAME_H), small(cut, GAME_H)
        x = (v - 1) * cw + (cw - sil.width - fig.width - 20) // 2
        sheet.paste(sil, (x, 70 + fh + 40), sil)
        sheet.paste(fig, (x + sil.width + 20, 70 + fh + 40), fig)
    y = 70 + fh + 230
    for v in (1, 2):
        p = newest("toon_E_eule2_portrait_v%d" % v)
        sheet.paste(fit(Image.open(p).convert("RGB"), 500, 500), (40 + (v - 1) * 540, y))
        d.text((50 + (v - 1) * 540, y + 10), "Portraet %d" % v, fill=(30, 30, 30), font=font_s)
    y += 520
    d.text((20, y), "Gruppe als Silhouette (Hahn, Rabe, Eule 1-4):", fill=(90, 90, 90), font=font_s)
    group = [cutout(Image.open(newest("toon_E_%s_full_v1" % c)).convert("RGB")) for c in ("hahn", "rabe")]
    group += [cuts[v] for v in range(1, 5)]
    x = 30
    for g in group:
        s = small(silhouette(g), 200)
        sheet.paste(s, (x, y + 60), s)
        x += s.width + 40
    path = os.path.join(out, "toon_E_eule_neu.jpg")
    sheet.save(path, quality=88)
    print(path)


if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[2] == "eule":
    owl_sheet(sys.argv[1])
