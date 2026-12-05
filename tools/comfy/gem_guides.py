"""Zeichnet Vorlagen fuer die Schaustueck-Bilder (gem_<form>_<farbe>).

Die Vorlage hat genau den Umriss der Zielform aus dem Spiel (tools/comfy/gem_shapes.json,
erzeugt von tests/export_shapes.tscn) und den Grundaufbau des Steins: dunkler Facettenring,
hellere leuchtende Tafel in der Mitte, helle Kantenlinien. ComfyUI malt sie dann per
Bild-zu-Bild im gewuenschten Stil neu (gen_assets.py), so stimmt die Form immer.

Aufruf (mit dem Python aus ComfyUI, braucht Pillow):
  "<ComfyUI>/standalone-env/python.exe" -I tools/comfy/gem_guides.py <ausgabeordner>
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SIZE = 1024
EXTENT = 0.62      # groesste Ausdehnung des Steins im Bild
TABLE = 0.56       # Groesse der Tafel relativ zum Umriss

# Farbe pro Steinart: (tief, mittel, hell)
COLORS = {
    "rubin":   ((92, 8, 30), (200, 28, 58), (255, 170, 190)),
    "smaragd": ((6, 70, 36), (30, 170, 80), (190, 255, 200)),
    "saphir":  ((20, 18, 96), (40, 100, 230), (180, 230, 255)),
    "topas":   ((130, 56, 6), (236, 150, 30), (255, 236, 150)),
    "opal":    ((8, 86, 92), (60, 200, 196), (230, 210, 255)),
}
LIGHT = (-0.6, -0.8)   # Licht von oben links


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def guide(pts, col):
    deep, mid, light = col
    img = Image.new("RGB", (SIZE, SIZE), "white")
    d = ImageDraw.Draw(img)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    k = SIZE * EXTENT / max(max(xs) - min(xs), max(ys) - min(ys))
    outer = [(SIZE / 2 + (x - cx) * k, SIZE / 2 + (y - cy) * k) for x, y in pts]
    inner = [(SIZE / 2 + (x - cx) * k * TABLE, SIZE / 2 + (y - cy) * k * TABLE) for x, y in pts]
    n = len(outer)
    # Facettenring: jede Facette je nach Ausrichtung zum Licht heller oder dunkler
    for i in range(n):
        a, b = outer[i], outer[(i + 1) % n]
        mx, my = (a[0] + b[0]) / 2 - SIZE / 2, (a[1] + b[1]) / 2 - SIZE / 2
        ln = math.hypot(mx, my) or 1.0
        lit = (mx / ln * LIGHT[0] + my / ln * LIGHT[1] + 1) / 2
        d.polygon([a, b, inner[(i + 1) % n], inner[i]], fill=mix(deep, mid, 0.15 + 0.55 * lit))
    # Tafel: am Rand tief, zur Mitte hin hell
    steps = 24
    for s in range(steps):
        t = s / (steps - 1)
        f = TABLE * (1 - 0.85 * t)
        poly = [(SIZE / 2 + (x - cx) * k * f, SIZE / 2 + (y - cy) * k * f) for x, y in pts]
        d.polygon(poly, fill=mix(mix(deep, mid, 0.6), mix(mid, light, 0.5), t))
    img = img.filter(ImageFilter.GaussianBlur(3))
    d = ImageDraw.Draw(img)
    # Lichtsichel in der Tafel
    r = SIZE * EXTENT * TABLE * 0.32
    box = [SIZE / 2 - r, SIZE / 2 - r, SIZE / 2 + r, SIZE / 2 + r]
    d.arc(box, 110, 220, fill=light, width=int(r * 0.22))
    # helle Kantenlinien
    edge = mix(light, (255, 255, 255), 0.5)
    w = max(3, SIZE // 260)
    d.line(outer + [outer[0]], fill=mix(deep, (0, 0, 0), 0.3), width=w + 2, joint="curve")
    d.line(inner + [inner[0]], fill=edge, width=w, joint="curve")
    for i in range(n):
        d.line([outer[i], inner[i]], fill=edge, width=w)
    return img


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "guides")
    os.makedirs(out, exist_ok=True)
    shapes = json.load(open(os.path.join(HERE, "gem_shapes.json"), encoding="utf-8"))
    for sk, pts in shapes.items():
        for ck, col in COLORS.items():
            guide(pts, col).save(os.path.join(out, "guide_gem_%s_%s.png" % (sk, ck)))
    print("ok", len(shapes) * len(COLORS), "Vorlagen in", out)


if __name__ == "__main__":
    main()
