"""Stil-Erkundung fuer die Charaktere (Hahn-Ritter, Hexen-Rabe, Post-Eulen-Zauberer).

Aufruf:  python tools/comfy/style_explore.py [stil ...]     (Stile: A B C)
Ergebnis im ComfyUI-Output, Prefix "stil_<stil>_<figur>_<art>".
Jede Kombination hat einen festen Seed (siehe seed()), also reproduzierbar.
Danach: style_sheet.py baut eine Uebersicht pro Stil.
"""
import json
import sys
import time

from gen_assets import _workflow, post, get

# Gemeinsame Grundidee: Kinderbuch (Tiere, Aquarell, Papier) + stark stilisierte Figuren
# mit kraeftigen Farben, harten Kontrasten und markanten Silhouetten.
STYLES = {
    "A": ("Tusche & Aquarell",
          "Bold stylized storybook illustration: thick confident black brush-ink outlines with varying line weight, "
          "hard-edged graphic black shadow shapes, vivid saturated watercolor washes with visible pigment blooms and "
          "granulation on textured cotton paper. Strong angular stylized proportions, dramatic heroic pose, "
          "very strong light-dark contrast, a bright warm rim light on one side."),
    "B": ("Gouache-Holzschnitt",
          "Stylized children's picture book art in opaque gouache with a linocut feel: large flat shapes of saturated color, "
          "carved crisp edges, deep inky shadows, a limited bold palette built on complementary contrast "
          "(warm vermilion and gold against deep teal and ink blue), subtle paper grain and dry-brush texture. "
          "Exaggerated graphic silhouette, chunky elegant shapes, dramatic theatrical lighting."),
    "C": ("Leuchtende Nacht",
          "Dramatic painted storybook illustration: expressive watercolor and ink on paper, deep dark ink-wash shadows "
          "covering half of the figure, glowing saturated magical accent colors, luminous edge lighting in a contrasting hue, "
          "sharp stylized anatomy with long tapered shapes, bold black contour lines, splatters of pigment. "
          "Moody, mythic and heroic, high contrast, rich jewel-tone colors."),
    "D": ("Bilderbuch kraeftig",
          "Charming children's picture book watercolor illustration, but bold: rounded cute proportions with a slightly "
          "oversized head and big expressive eyes, yet a strong stylized silhouette, thick dark ink outlines, "
          "intense saturated watercolor colors instead of pastels, crisp hard-edged shadow shapes, warm glowing highlights, "
          "visible wet-on-wet blooms and paper texture, strong contrast between light and shadow."),
}

CHARACTERS = {
    "hahn": "A proud, noble and loyal anthropomorphic rooster knight, chest puffed out, head held high, "
            "a big bright crimson comb and wattles, glossy copper-orange and golden neck feathers, "
            "a long arching tail of emerald and black sickle feathers, polished silver breastplate over a royal blue tabard "
            "with a golden sun emblem, a red cape, a knightly longsword and a kite shield.",
    "rabe": "A mysterious, dark anthropomorphic raven sorcerer, glossy blue-black feathers with violet sheen, "
            "piercing pale silver eyes, a tall crooked wide-brimmed witch hat with a frayed band and a small bone charm, "
            "a tattered layered black cloak, a curved black beak, one clawed hand holding a small glowing violet flame, "
            "secretive half-hidden expression.",
    "eule": "A wise old anthropomorphic owl wizard who is also the mail carrier, fluffy tawny and cream feathers, "
            "big round amber eyes with small round spectacles, a long deep-blue wizard robe with star embroidery, "
            "a pointed floppy wizard hat with letters tucked into its band, a fat leather mail satchel full of sealed envelopes "
            "slung across the body, a tall wooden staff, a few letters floating magically around.",
}

KINDS = {
    "portrait": ("Character portrait for a dialogue window: head and upper body only, cut at the waist, "
                 "three-quarter view facing left, expressive face, the character fills most of the frame. "
                 "Behind the figure a simple loose watercolor color splash backdrop, no scenery, no text.", (1024, 1024)),
    "full": ("Full body game character, standing in a confident pose, three-quarter view facing right, "
             "the whole figure from head to feet visible, centered with generous empty margin. "
             "Isolated on a perfectly plain flat pure white background, no shadow, no ground, no scenery, no text.", (832, 1216)),
}

CHAR_IDX = {"hahn": 1, "rabe": 2, "eule": 3}
STYLE_IDX = {"A": 1, "B": 2, "C": 3, "D": 4}
KIND_IDX = {"portrait": 1, "full": 2}


def seed(st, ch, kd):
    return 9000 + 100 * STYLE_IDX[st] + 10 * CHAR_IDX[ch] + KIND_IDX[kd]


def run(st, ch, kd):
    style = STYLES[st][1]
    kind, (w, h) = KINDS[kd]
    prompt = CHARACTERS[ch] + " " + kind + " " + style
    prefix = "stil_%s_%s_%s" % (st, ch, kd)
    wf = _workflow(prompt, seed(st, ch, kd), prefix, w, h)
    pid = post("/prompt", {"prompt": wf})["prompt_id"]
    t0 = time.time()
    while True:
        hist = get("/history/" + pid)
        if pid in hist:
            status = hist[pid].get("status", {})
            if status.get("status_str") == "error":
                print(prefix, "FEHLER", json.dumps(status)[:400], flush=True)
                return
            outs = hist[pid]["outputs"].get("9", {}).get("images", [])
            if outs:
                print(prefix, "ok", outs[0]["filename"], "%.0fs" % (time.time() - t0), flush=True)
                return
        time.sleep(2)


def main():
    styles = sys.argv[1:] or list(STYLES)
    for st in styles:
        for ch in CHARACTERS:
            for kd in KINDS:
                run(st, ch, kd)


if __name__ == "__main__":
    main()
