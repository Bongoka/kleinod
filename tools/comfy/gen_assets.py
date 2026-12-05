"""Generiert die Sprite-Rohbilder lokal ueber ComfyUI (FLUX 3 Image Klein).

Aufruf:  python tools/comfy/gen_assets.py [name ...]
Ohne Namen werden alle Assets erzeugt. Ergebnis landet im ComfyUI-Output
(Prefix "kleinod_<name>"). Freistellen/Kopieren ins Projekt: key_assets.py.

Feste Seeds stehen unten in ASSETS (reproduzierbar). Kein Prompt-Upsampler,
damit der Stil ueber alle Assets gleich bleibt.
"""
import json
import sys
import time
import urllib.request

URL = "http://127.0.0.1:8188"

STYLE_HERO = (
    "Soft children's book watercolor illustration, pale pastel colors, round soft shapes, "
    "gentle paper texture, delicate thin ink outline. A single cute character, full body, "
    "three-quarter view facing right, standing, centered, small in frame with generous empty margin. "
    "Isolated on a perfectly plain flat pure white background, no shadow, no ground, no scenery, no text."
)
STYLE_ENEMY = (
    "Dark storybook illustration, the creature is drawn in deep ink-black with glowing neon purple (#b026ff) "
    "eyes and accents, slightly menacing but readable, soft watercolor edges. A single creature, full body, "
    "side view facing right, centered, small in frame with generous empty margin. "
    "Isolated on a perfectly plain flat pure white background, no shadow, no ground, no scenery, no text."
)
STYLE_PROP = (
    "Soft children's book watercolor illustration, pale pastel colors, gentle paper texture, delicate thin ink outline, "
    "game sprite seen from a slightly elevated front view. A single object, centered, small in frame with generous empty margin. "
    "Isolated on a perfectly plain flat pure white background, no shadow, no ground, no scenery, no text."
)

STYLE_GEM = ("Hand-drawn children's storybook illustration in the same style as soft watercolor game art: crisp confident dark ink outlines around "
             "the silhouette and every facet, facets shaded in soft watercolor whites, pale silvery greys and light cool greys only, completely colorless, "
             "glossy premium jewel with bright white highlights, a few small four-pointed star sparkles, gentle paper texture. "
             "Seen exactly straight from above, perfectly centered and symmetric, the outline clearly shows the cut shape, filling most of the frame. "
             "Isolated on a perfectly plain flat pure white background, no shadow, no surface, no text.")

STYLE_BG = ("Soft painterly watercolor illustration in a children's book style, gentle paper texture, warm cozy atmosphere, "
            "no characters, no text.")
STYLE_TEX = ("Seamless tileable top-down texture, flat even lighting, soft watercolor painting on paper, "
             "uniform density across the whole image, no objects, no horizon, no perspective, no text.")

ASSETS = {
    # Helden
    "hero_bero": (STYLE_HERO, "A chubby friendly brown bear warrior, the tank of the group, wearing a simple dented iron chest plate, holding a round wooden shield, calm smile.", 1101),
    "hero_finn": (STYLE_HERO, "A cheerful slim river otter adventurer wearing a floppy green fishing hat with a little fishing lure on it, holding a short sword, quiet hard-working look.", 1102),
    "hero_grimm": (STYLE_HERO, "A small grumpy grey-violet bat with big ears and folded leathery wings, standing upright, holding a small curved sickle, gloomy pessimistic expression, young.", 1103),
    "hero_uhu": (STYLE_HERO, "A kind old grandmother owl healer with round spectacles and a knitted shawl, holding a gnarled wooden staff topped with a leaf, warm wise smile.", 1104),
    # Gegner
    "enemy_wasp": (STYLE_ENEMY, "A wasp insect with striped ink-black body, translucent dark wings, sharp stinger, glowing purple eyes.", 2101),
    "enemy_spitter": (STYLE_ENEMY, "A fat grub-like slime-spitting beetle larva with a wide dripping mouth, glowing purple slime drops, glowing purple eyes.", 2102),
    "enemy_beetle": (STYLE_ENEMY, "A huge heavy armored rhinoceros beetle boss with a thick shiny black carapace, massive horn, glowing purple cracks in the armor and glowing purple eyes.", 2103),
    "enemy_moth_queen": (STYLE_ENEMY, "A large regal moth queen boss with wide dusty black wings with glowing purple eye spots, feathery antennae, a small crown of thorns, glowing purple eyes.", 2104),
    "enemy_moth": (STYLE_ENEMY, "A small shabby zombie moth with torn black wings and glowing purple eyes.", 2105),
    # Welt
    "prop_tree": (STYLE_PROP, "A round fluffy pastel green deciduous tree with a short brown trunk.", 3101),
    "prop_rock": (STYLE_PROP, "A cluster of grey-blue cave boulders with a few small pale ice-blue crystals growing from them.", 3102),
    "prop_spike": (STYLE_PROP, "Two jagged ink-black thorny rock spikes with a single small glowing purple tip.", 3103),
    "prop_ore": (STYLE_PROP, "A small grey rock mound with shiny silver metal ore veins and sparkling nuggets.", 3104),
    "prop_crystal": (STYLE_PROP, "A small grey rock mound with three clear colorless raw crystals growing out of it.", 3105),
    "bld_forge": (STYLE_PROP, "A small cozy village blacksmith hut with a peach-colored wall, terracotta roof, a chimney with a little smoke, an anvil beside the wooden door.", 3201),
    "bld_grind": (STYLE_PROP, "A small cozy village gem cutter's workshop with pale blue walls, slate blue roof, a round grinding wheel and a sparkling gemstone sign above the wooden door.", 3202),
    "bld_home": (STYLE_PROP, "A small cozy village cottage home with buttery yellow walls, ochre roof, round windows, flowers by the wooden door.", 3203),
    # Schleifbank
    "obj_wheel": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly straight from the front, perfectly circular"),
                  "A round flat grey sandstone grinding wheel disc with fine radial grain and a small wooden center hub.", 3301),
    # Schleiferei: Zettel, Siegel, Holzschild (Laden-Look statt App-Oberfläche)
    "ui_parchment": ("Soft watercolor painting on paper, gentle texture, delicate thin ink outline. Seen exactly straight from above, flat, "
                     "filling most of the frame, isolated on a perfectly plain flat pure white background, no shadow. "
                     "Absolutely no characters, no people, no drawings, no writing, no text, no symbols on the paper.",
                     "A single blank empty sheet of aged parchment paper, warm cream color, slightly wrinkled, soft torn uneven edges, faint brown stains.",
                     5104, (768, 1024)),
    "ui_seal": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly straight from above"),
                "A single blank round wax seal made of pale ivory-white wax with a simple embossed faceted gemstone symbol in the middle and an irregular drippy round edge.", 5102),
    "ui_plaque": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly straight from the front, flat"),
                  "A single plain wide rectangular dark walnut wood board sign with slightly rounded corners and two tiny brass nails at the ends, "
                  "no carving, nothing written on it, filling the width of the frame.", 5103, (1024, 512)),
    # Prunkstücke: farblose Kristalle pro Zielform (im Spiel eingefärbt und additiv eingeblendet)
**{"gem_" + k: (STYLE_GEM, "A single " + v + " gemstone.", 6200 + i) for i, (k, v) in enumerate([
        ("quadrat", "square step-cut"), ("dreieck", "equilateral triangle trillion-cut"), ("sechseck", "regular hexagon-cut"),
        ("achteck", "regular octagon-cut"), ("rechteck", "rectangular 3 to 2 step-cut"), ("raute", "rhombus lozenge-cut with 60 and 120 degree corners"),
        ("smaragd", "emerald-cut, rectangular 3 to 2 with small cut corners,"), ("zehneck", "regular ten-sided decagon-cut"),
        ("langsechseck", "elongated hexagon-cut")])},
    # Hintergründe / Texturen (ohne Freistellen)
    "bg_workshop": (STYLE_BG, "Interior of a cozy gem cutter's workshop at evening, a sturdy wooden workbench in the lower foreground, warm candle and lantern light, "
                    "shelves with glass jars of colorful raw gemstones, hanging tools, soft dark vignette edges, the center of the picture calm and uncluttered.", 4101, (1472, 832)),
    "tex_grass": (STYLE_TEX, "Soft pale green meadow grass with tiny scattered clover leaves and a few small light flowers.", 4201),
    "tex_cave": (STYLE_TEX, "Cool grey-blue stone cave floor with small pebbles and faint cracks.", 4202),
    "tex_nest": (STYLE_TEX, "Dark ink-black and deep violet organic ground with faint glowing purple veins and spores.", 4203),
}


def workflow(prompt: str, seed: int, prefix: str, w: int = 1024, h: int = 1024) -> dict:
    return {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "flux3-image-klein-base-int8-convrot.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen3vl_4b_int8_convrot.safetensors", "type": "flux3", "device": "default"}},
        "3": {"class_type": "VAELoader", "inputs": {"vae_name": "flux2-vae.safetensors"}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["2", 0]}},
        "5": {"class_type": "CLIPTextEncode", "inputs": {"text": "", "clip": ["2", 0]}},
        "6": {"class_type": "EmptyFlux2LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
        "7": {"class_type": "KSampler", "inputs": {"seed": seed, "steps": 50, "cfg": 3.5, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0,
                                                   "model": ["1", 0], "positive": ["4", 0], "negative": ["5", 0], "latent_image": ["6", 0]}},
        "8": {"class_type": "VAEDecode", "inputs": {"samples": ["7", 0], "vae": ["3", 0]}},
        "9": {"class_type": "SaveImage", "inputs": {"filename_prefix": prefix, "images": ["8", 0]}},
    }


def post(path, data):
    req = urllib.request.Request(URL + path, data=json.dumps(data).encode(), headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def get(path):
    return json.loads(urllib.request.urlopen(URL + path).read())


def main():
    names = sys.argv[1:] or list(ASSETS)
    for name in names:
        style, subject, seed, *size = ASSETS[name]
        w, h = size[0] if size else (1024, 1024)
        wf = workflow(subject + " " + style, seed, "kleinod_" + name, w, h)
        pid = post("/prompt", {"prompt": wf})["prompt_id"]
        t0 = time.time()
        while True:
            h = get("/history/" + pid)
            if pid in h:
                st = h[pid].get("status", {})
                if st.get("status_str") == "error":
                    print(name, "FEHLER", json.dumps(st)[:500], flush=True)
                    break
                outs = h[pid]["outputs"].get("9", {}).get("images", [])
                if outs:
                    print(name, "ok", outs[0]["filename"], f"{time.time()-t0:.0f}s", flush=True)
                    break
            time.sleep(2)


if __name__ == "__main__":
    main()
