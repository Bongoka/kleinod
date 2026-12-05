"""Stellt die generierten Sprites frei und kopiert sie ins Projekt.

Aufruf (mit dem Python aus ComfyUI, dort sind numpy/scipy/PIL dabei):
  "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/comfy/key_assets.py

Verfahren: Der weiße Hintergrund wird vom Bildrand aus geflutet (nur zusammenhängende,
fast weiße Fläche), am Rand weich ausgeblendet und der Weiß-Saum herausgerechnet.
Danach wird auf den Inhalt zugeschnitten und verkleinert.
(Ersatz für rembg, solange kein Freisteller-Modell installiert ist.)
"""
import glob
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

SRC = "G:/Comfy-Desktop/ComfyUI-Shared/output"
DST = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sprites")
MAX_SIDE = {"fg_leaf_": 720, "house_": 512, "house_trunk": 640, "trunk_giant_": 640, "deco_": 300, "deco_lily": 160, "fg_branch_": 720, "hero_finn_work": 360, "obj_pickaxe": 400, "obj_axe_": 360, "tree_": 640, "log_": 160, "fish_": 320, "obj_backpack": 440, "obj_cloth": 200, "obj_boot": 260, "obj_barrel": 520, "obj_lock": 520, "obj_cauldron": 520, "ing_": 160, "obj_blade": 900, "obj_tablet": 900, "obj_anvil": 560, "obj_crucible": 420, "obj_bellows": 420, "obj_hammer": 320, "ore_": 192, "bld_": 384, "enemy_beetle": 384, "enemy_moth_queen": 384, "ui_parchment": 720, "ui_plaque": 512, "ui_seal": 256, "gem_": 512}
DEFAULT_SIDE = 288


def key(path, out_path, max_side, holes=()):
    """holes: Punkte (x, y) im Rohbild, die in eingeschlossenen Hintergrund-Luecken liegen
    (z. B. zwischen Arm und Werkzeug). Diese Flaechen werden ebenfalls transparent."""
    img = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    dist = 255.0 - img.min(axis=2)  # 0 = reinweiß
    bg_cand = dist < 22
    lab, _ = ndimage.label(bg_cand)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    for x, y in holes:
        if lab[y, x] == 0:
            raise ValueError("%s: Lueckenpunkt %s liegt nicht auf weissem Hintergrund" % (path, (x, y)))
        border.add(lab[y, x])
    bg = np.isin(lab, list(border))
    # weicher Rand: Pixel nahe am Hintergrund bekommen Alpha aus ihrer "Nicht-Weiße"
    near = ndimage.binary_dilation(bg, iterations=3) & ~bg
    alpha = np.ones(dist.shape, np.float32)
    alpha[bg] = 0.0
    soft = np.clip((dist - 10.0) / 60.0, 0.0, 1.0)
    alpha[near] = soft[near]
    # Weiß-Saum herausrechnen (Farbe = (c - (1-a)*255) / a)
    a3 = np.maximum(alpha[..., None], 1e-3)
    rgb = np.clip((img - (1.0 - a3) * 255.0) / a3, 0, 255)
    rgba = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)
    ys, xs = np.nonzero(alpha > 0.05)
    pad = 6
    y0, y1 = max(0, ys.min() - pad), min(img.shape[0], ys.max() + pad)
    x0, x1 = max(0, xs.min() - pad), min(img.shape[1], xs.max() + pad)
    out = Image.fromarray(rgba[y0:y1, x0:x1], "RGBA")
    s = max_side / max(out.size)
    if s < 1:
        out = out.resize((round(out.size[0] * s), round(out.size[1] * s)), Image.LANCZOS)
    out.save(out_path)
    return out.size


def main():
    os.makedirs(DST, exist_ok=True)
    only = sys.argv[1:]
    latest = {}
    for p in sorted(glob.glob(os.path.join(SRC, "kleinod_*.png"))):
        name = os.path.basename(p)[len("kleinod_"):].rsplit("_", 2)[0]
        latest[name] = p  # höchste Nummer gewinnt
    for name, p in latest.items():
        if only and name not in only:
            continue
        side = DEFAULT_SIDE
        for k, v in MAX_SIDE.items():
            if name.startswith(k):
                side = v
        size = key(p, os.path.join(DST, name + ".png"), side)
        print(name, size)


if __name__ == "__main__":
    main()
