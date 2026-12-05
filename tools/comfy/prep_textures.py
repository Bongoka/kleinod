"""Übernimmt Hintergründe und macht Bodentexturen nahtlos kachelbar.
Aufruf: "G:/Godot/Comfy Desktop Output/ComfyUI/standalone-env/python.exe" -I tools/comfy/prep_textures.py
"""
import glob
import os

import numpy as np
from PIL import Image

SRC = "G:/Comfy-Desktop/ComfyUI-Shared/output"
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets")


def latest(name):
    return sorted(glob.glob(os.path.join(SRC, "kleinod_%s_*.png" % name)))[-1]


def seamless(img, size=512):
    a = np.asarray(img.convert("RGB").resize((size, size), Image.LANCZOS)).astype(np.float32)
    rolled = np.roll(np.roll(a, size // 2, 0), size // 2, 1)
    x = np.sin(np.linspace(0, np.pi, size)) ** 1.5
    w = (x[:, None] * x[None, :])[..., None]
    return Image.fromarray((a * w + rolled * (1 - w)).astype(np.uint8))


os.makedirs(os.path.join(ROOT, "tex"), exist_ok=True)
os.makedirs(os.path.join(ROOT, "bg"), exist_ok=True)
for n in ["grass", "cave", "nest"]:
    seamless(Image.open(latest("tex_" + n))).save(os.path.join(ROOT, "tex", n + ".png"))
Image.open(latest("bg_workshop")).convert("RGB").save(os.path.join(ROOT, "bg", "workshop.jpg"), quality=90)
print("ok")
Image.open(latest("bg_forge")).convert("RGB").save(os.path.join(ROOT, "bg", "forge.jpg"), quality=90)
Image.open(latest("bg_pond")).convert("RGB").save(os.path.join(ROOT, "bg", "pond.jpg"), quality=90)
Image.open(latest("bg_study")).convert("RGB").save(os.path.join(ROOT, "bg", "study.jpg"), quality=90)
for n in ["quarry", "cavemine", "forest"]:
    Image.open(latest("bg_" + n)).convert("RGB").save(os.path.join(ROOT, "bg", n + ".jpg"), quality=90)
seamless(Image.open(latest("tex_rock"))).save(os.path.join(ROOT, "tex", "rock.png"))
seamless(Image.open(latest("tex_cobble"))).save(os.path.join(ROOT, "tex", "cobble.png"))
im = Image.open(latest("bg_cavemine")).convert("RGB")
w, h = im.size
im.crop((int(w * 0.07), int(h * 0.09), int(w * 0.93), int(h * 0.91))).resize((w, h), Image.LANCZOS).save(os.path.join(ROOT, "bg", "cavemine.jpg"), quality=90)
