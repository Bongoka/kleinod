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
    # Runde 3b: Eule alt, weise, weiss (Schneeeule), wandernder alter Zauberer; Post bleibt als Detail.
    "eule3": {
        "look": "A very old, wise snowy owl wizard who also delivers the mail: pure white feathers with a few small grey "
                "speckles, a long flowing white beard of feathers reaching down to the belly, bushy white eyebrow feathers, "
                "wise piercing golden eyes behind small round spectacles, deep wrinkles of age, a tall pointed grey wizard hat "
                "with a wide drooping brim, a long weathered grey travelling cloak, a long gnarled wooden staff, "
                "a worn brown leather mail satchel with a few sealed letters.",
        "full": "Pose: standing tall and dignified, leaning slightly on the long gnarled staff held upright in one hand, "
                "the staff rising above the hat, the other wing-hand raised holding up a single sealed letter, "
                "long beard and cloak falling down, calm wise expression. Silhouette: tall pointed hat, long beard, staff.",
        "portrait": "Pose: looking wisely over the spectacles with a faint knowing smile under the long white beard, "
                    "one wing-hand holding up a sealed letter, the tall grey hat brim shading the eyes, staff beside him.",
        "wash": "cool silver-blue and pale lavender",
    },
    # Runde 3c: Schneeeule ohne Hut (den hat schon der Rabe), Mondkugel-Stab statt Wanderstab.
    "eule4": {
        "look": "A very old, wise snowy owl wizard who also delivers the mail: no hat, a big round bare head of pure white "
                "feathers with a few small grey speckles, a long flowing white beard of feathers, bushy white eyebrow feathers, "
                "wise golden eyes behind small round spectacles perched on the beak, a long deep midnight-blue robe "
                "embroidered with small silver crescent moons, a worn brown leather mail satchel with a few sealed letters, "
                "a slim elegant silver-white magic staff topped with a big glowing sphere that looks exactly like the full moon, "
                "pale cream with soft grey craters, giving off a cool silvery glow.",
        "full": "Pose: standing tall and dignified, holding the moon staff upright in one hand so the big glowing full-moon "
                "sphere floats high above the head, the other wing-hand raised holding up a single sealed letter, "
                "long beard and robe falling down, calm wise expression. Silhouette: big round head, the moon sphere high above.",
        "portrait": "Pose: looking wisely over the spectacles with a faint knowing smile under the long white beard, "
                    "one wing-hand holding up a sealed letter, the glowing full-moon sphere of the staff beside the head "
                    "lighting the face with a silvery glow.",
        "wash": "deep night blue and silver",
    },
    # Arbeitspose fuer Mine/Holzfaellen: Werkzeug zeichnet das Spiel separat an die Pfoten (rechter Rand, halbe Hoehe).
    "maus_work": {
        "look": "A small, very eager, honest and brave young mouse: soft grey fur with a cream belly, very big round ears, "
                "big shining determined eyes, a pink nose, a long thin tail, a bright red scarf, simple brown work overalls, "
                "little mining goggles pushed up on the forehead between the ears.",
        "full": "Pose: side view facing right, standing firmly, both empty paws held together far forward to the right at "
                "chest height, closed around nothing as if gripping an invisible tool handle, holding nothing at all, "
                "no tool, no pickaxe, determined happy smile, tail curling behind on the left.",
        "portrait": "",
        "wash": "soft coral and sky blue",
    },
    # Runde 3: weitere Figuren. Farben bewusst getrennt von Hahn (rot/blau), Rabe (schwarz/violett), Eule (blau/braun).
    "baer": {
        "look": "A huge, strong but calm and easygoing brown bear lumberjack: massive broad shoulders, big round belly, "
                "small round ears, a forest green and black checkered flannel shirt with rolled-up sleeves, brown suspenders, "
                "worn tan trousers, heavy boots, a giant double-bladed wood axe much bigger than a normal axe.",
        "full": "Pose: standing relaxed with a wide stance, the giant axe resting casually across one shoulder with the big "
                "blade sticking up behind the head, the other paw hooked lazily into the suspenders, "
                "eyes calmly half-closed, gentle content smile. Huge wide silhouette.",
        "portrait": "Pose: the giant axe resting on the shoulder, blade behind the head, calm half-closed eyes, "
                    "a gentle relaxed smile, one big paw scratching the beard-like fur on the chin.",
        "wash": "moss green and soft birch-bark grey",
    },
    "kroete": {
        "look": "A fat, lazy, super chilled-out toad: round heavy body with a big pale yellow belly, bumpy olive-green skin, "
                "wide mouth, sleepy heavy-lidded eyes, a wide-brimmed floppy straw sun hat with a small pink flower, "
                "a long grass stalk chewed in the corner of the mouth.",
        "full": "Pose: sitting lounged back on a big mushroom, slouched, belly up, one hand behind the head, "
                "the other resting on the belly, legs stretched out and crossed, hat tipped down over one eye, totally relaxed.",
        "portrait": "Pose: slouched, chin resting lazily in one hand, the straw hat tipped down over one eye, "
                    "a sleepy lopsided grin, grass stalk in the mouth, mid-yawn.",
        "wash": "pond blue and pale lilac",
    },
    "fuchs": {
        "look": "A naive, wildly adventurous and slightly crazy young fox who is a gem cutter: bright orange fur with white "
                "chest and tail tip, huge bushy tail, big pointed ears, a wide manic toothy grin, big sparkling excited eyes, "
                "brass jeweler's goggles with a magnifying loupe pushed up on the forehead, a teal leather work apron "
                "full of little tools, a small sparkling cut gemstone.",
        "full": "Pose: leaping forward on one leg mid-jump with excitement, holding the sparkling gemstone high up toward the sky, "
                "the other arm flung out, the huge bushy tail flaring wide behind, ears perked straight up.",
        "portrait": "Pose: holding the sparkling gemstone right up to one eye looking through the magnifying loupe, "
                    "the other eye wide open, a wide crazy delighted grin, ears perked, little sparkles around the gem.",
        "wash": "turquoise and teal",
    },
    "maus": {
        "look": "A small, very eager, honest, brave and helpful young mouse, the hero: soft grey fur with a cream belly, "
                "very big round ears, big shining determined eyes, a pink nose, a long thin tail, a flowing bright red scarf, "
                "simple brown work overalls, little mining goggles pushed up on the forehead between the ears, "
                "a sturdy miner's pickaxe with a wooden handle and an iron head.",
        "full": "Pose: mid-swing, holding the pickaxe with both paws raised high above and behind the head ready to strike, "
                "leaning eagerly forward, one foot stepping ahead, the red scarf and the tail flying behind, "
                "a big determined happy smile. The big round ears and the pickaxe make the silhouette.",
        "portrait": "Pose: hugging the pickaxe handle proudly to the chest with both paws, big round ears perked up, "
                    "shining eager eyes, a wide honest brave smile, red scarf fluttering.",
        "wash": "soft coral and sky blue",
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
CH_IDX = {"hahn": 1, "rabe": 2, "eule": 3, "eule2": 4, "baer": 5, "kroete": 6, "fuchs": 7, "maus": 8, "eule3": 9, "eule4": 10, "maus_work": 11}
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
