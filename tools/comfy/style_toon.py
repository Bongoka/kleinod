"""Stil-Runde 2: minimalistischer Toon-Look (dicke, raue schwarze Outline, flache Farben)
mit Aquarell-Hintergrund und klaren Signatur-Posen pro Figur.

Aufruf:  python tools/comfy/style_toon.py [stil ...]        (Stile: E F)
Ergebnis im ComfyUI-Output, Prefix "toon_<stil>_<figur>_<art>_v<variante>".
Feste Seeds siehe seed(). Uebersicht: style_toon_sheet.py.
"""
import json
import sys
import time

from gen_assets import _workflow, post, get

OUTLINE = ("very thick, rough, uneven hand-drawn black ink outline with dry-brush texture and slightly jagged edges, "
           "the outline is heavier on the outer silhouette, simple bold shapes, chunky stylized proportions with a large head, "
           "big expressive almond-shaped eyes with black pupils, clean instantly readable silhouette")

STYLES = {
    "E": ("Toon flach",
          "Minimalist cel-shaded cartoon illustration: " + OUTLINE + ", flat solid colors with exactly one hard-edged "
          "darker shadow tone and no gradients, few details, bold saturated colors."),
    "F": ("Toon mit Aquarell-Fuellung",
          "Minimalist cel-shaded cartoon illustration: " + OUTLINE + ", bold saturated colors filled with light watercolor "
          "texture and slight paper grain inside the shapes, exactly one hard-edged darker shadow tone, few details."),
}

# Aussehen bewusst knapp (minimalistisch), Pose = Wiedererkennung.
CHARACTERS = {
    "hahn": {
        "look": "A proud, noble, loyal rooster knight: big bright red comb and wattles, golden-orange feathers, "
                "a small polished silver breastplate, a royal blue tabard with a yellow sun emblem, a red cape, "
                "long arching dark green tail feathers.",
        "full": "Pose: chest puffed far forward, chin held high, noble heroic expression with confidently narrowed eyes and closed beak, the sword raised straight up "
                "to the sky in one wing-hand, a round shield on the other arm, legs planted wide apart, cape flowing behind.",
        "portrait": "Pose: chest puffed out, chin raised high, noble heroic expression with confidently narrowed eyes and a closed beak, looking into the distance, the sword resting upright against "
                    "the shoulder, one wing-hand pressed to the sun emblem on the chest like a vow.",
        "wash": "pale sky blue and soft gold",
    },
    "rabe": {
        "look": "A mysterious, gloomy raven witch: glossy black feathers with a violet sheen, a long sharp black beak, "
                "a very tall crooked pointed witch hat with a wide floppy brim, small glowing pale eyes, a ragged black cloak, a violet hat band; the black areas are shaded in dark blue-violet tones so the inner shapes stay readable.",
        "full": "Pose: hunched forward with a crooked back, the hat brim hiding half of the face, the ragged cloak spread wide "
                "like dark wings, one long claw raised high holding a bright glowing violet flame clearly visible above the palm, thin bird legs.",
        "portrait": "Pose: hunched, peeking out from under the hat brim with one glowing eye, the cloak pulled up to the beak, "
                    "one long claw raised beside the face holding a bright glowing violet flame clearly visible above the palm.",
        "wash": "dusky violet and rose",
    },
    "eule": {
        "look": "A round, chubby, wise old owl wizard who is also the mail carrier: egg-shaped body, tawny and cream feathers, "
                "huge round amber eyes with small round spectacles, a floppy pointed blue wizard hat, "
                "a short blue robe, a bulging brown leather mail satchel full of envelopes.",
        "full": "Pose: one wing-hand holding a single sealed letter high up in the air presenting it, "
                "the other hand on a tall crooked wooden staff, round body leaning slightly back, satchel on the hip.",
        "portrait": "Pose: holding a sealed letter up next to the face presenting it, peering over the spectacles "
                    "with a knowing kind smile, satchel strap across the chest.",
        "wash": "warm ochre and peach",
    },
    # Runde 2b: Eule mit klarer Silhouette (hoher steifer Hut, Federohren, drei Spitzen: Brief - Hut - Stab)
    "eule2": {
        "look": "A round, chubby, wise old owl wizard who is also the mail carrier: egg-shaped body, tawny and cream feathers, "
                "huge round amber eyes with small round spectacles, two big pointed feather ear tufts sticking out sideways "
                "from under the hat brim, a very tall stiff pointed blue wizard hat standing straight up, almost as tall as the "
                "body, with a small crooked bend at the tip and a yellow star on it, a short blue robe, "
                "a bulging brown leather mail satchel full of envelopes.",
        "full": "Pose: front view, one wing-hand stretched far out to the side and up, holding a single sealed letter high "
                "in the air, the other hand gripping a tall crooked wooden staff that rises above the hat on the other side, "
                "round body, short feet planted firmly, satchel on the hip. Wide, clear silhouette: letter, tall hat and staff "
                "form three separate points against the sky.",
        "portrait": "Pose: holding a sealed letter up next to the face presenting it, peering over the spectacles "
                    "with a knowing kind smile, feather ear tufts sticking out, satchel strap across the chest.",
        "wash": "warm ochre and peach",
    },
}

KINDS = {
    "portrait": ("Dialogue portrait: head and upper body only, cut at the waist, the character fills most of the frame. "
                 "Behind the figure a loose wet watercolor wash backdrop in {wash} with soft blooms, drips and white paper "
                 "showing at the edges; the character itself stays flat cel-shaded with the thick rough black outline. No text.",
                 (1024, 1024)),
    "full": ("Full body game character, the whole figure from head to feet visible, centered with generous empty margin. "
             "Isolated on a perfectly plain flat pure white background, no shadow, no ground, no scenery, no text.",
             (832, 1216)),
}

VARIANTS = 2
CH_IDX = {"hahn": 1, "rabe": 2, "eule": 3, "eule2": 4}
ST_IDX = {"E": 5, "F": 6}
KD_IDX = {"portrait": 1, "full": 2}


def seed(st, ch, kd, v):
    return 9000 + 1000 * v + 100 * ST_IDX[st] + 10 * CH_IDX[ch] + KD_IDX[kd]


def run(st, ch, kd, v):
    c = CHARACTERS[ch]
    kind, (w, h) = KINDS[kd]
    prompt = " ".join([c["look"], c[kd], kind.format(wash=c["wash"]), STYLES[st][1]])
    prefix = "toon_%s_%s_%s_v%d" % (st, ch, kd, v)
    pid = post("/prompt", {"prompt": _workflow(prompt, seed(st, ch, kd, v), prefix, w, h)})["prompt_id"]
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
    for st in sys.argv[1:] or list(STYLES):
        for v in range(1, VARIANTS + 1):
            for ch in CHARACTERS:
                for kd in KINDS:
                    run(st, ch, kd, v)


if __name__ == "__main__":
    main()
