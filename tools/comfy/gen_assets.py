"""Generiert die Sprite-Rohbilder lokal ueber ComfyUI (FLUX 3 Image Klein).

Aufruf:  python tools/comfy/gen_assets.py [name ...]
Ohne Namen werden alle Assets erzeugt. Ergebnis landet im ComfyUI-Output
(Prefix "kleinod_<name>"). Freistellen/Kopieren ins Projekt: key_assets.py.

Feste Seeds stehen unten in ASSETS (reproduzierbar). Kein Prompt-Upsampler,
damit der Stil ueber alle Assets gleich bleibt.

Schaustuecke (gem_<form>_<farbe>) entstehen per Bild-zu-Bild aus Vorlagen mit dem exakten
Umriss der Zielform. Reihenfolge:
  1. Godot: tests/export_shapes.tscn  -> tools/comfy/gem_shapes.json (nur wenn Formen geaendert)
  2. tools/comfy/gem_guides.py        -> tools/comfy/guides/guide_gem_*.png
  3. dieses Skript mit den gem_-Namen (Staerke ueber KLEINOD_DENOISE, Standard 0.82)
"""
import json
import os
import sys
import uuid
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

# Schaustücke im Spiele-Icon-Stil: farbenfroh, stilisiert, magisch. Pro Form UND Farbe ein eigenes Bild,
# damit die Farbverläufe im Stein echt sind (statt einen farblosen Kristall einzufärben).
STYLE_JEWEL = (
    "Stylized fantasy mobile RPG game item icon, polished hand-painted digital illustration with a magical, enchanted feel. "
    "Construction of the jewel: one big flat central table facet that takes up about half of the stone, surrounded by a ring of "
    "broad slanted bevel facets that follow the outline. The bevel ring is painted in the darkest, deepest, most saturated tone of the color, "
    "each bevel facet with its own smooth gradient from dark to medium and faint glassy inner reflections and light streaks, like looking into deep colored glass. The central table is translucent and glows from within: "
    "deep color at its border, brightening toward the middle, with a bright curved crescent swirl of luminous, almost white light inside it, "
    "like magic light trapped in glass. Every facet edge is drawn as a thin crisp bright line in a very light tint of the color, "
    "almost white, which makes the cut read clearly. A few tiny white speckle highlights and one or two small glossy white glints "
    "on the upper left facets. Strong contrast between dark outer facets and the bright glowing core. "
    "Clean smooth cel-shaded painting with soft gradients, bold saturated jewel colors, not photorealistic, no grain, no texture noise. "
    "Seen exactly straight from above, looking down onto the table facet, perfectly centered and symmetric, "
    "the outline clearly shows the cut shape with straight sides and sharp corners. The stone is small in the frame, about 65 percent of the image width, "
    "with a generous empty white margin on all four sides, nothing touches the image border. "
    "Isolated on a perfectly plain flat pure white background, no shadow, no surface, no metal setting, no sparkles around it, no text, no watermark."
)
JEWEL_SHAPES = [   # Umriss kommt exakt aus der Vorlage (gem_guides.py), hier nur Schliffart
    ("quadrat", "square step-cut gemstone"),
    ("dreieck", "triangular trillion-cut gemstone with sharp corners"),
    ("sechseck", "hexagon-cut gemstone"),
    ("achteck", "octagon-cut gemstone"),
    ("rechteck", "rectangular step-cut gemstone"),
    ("raute", "rhombus-shaped lozenge-cut gemstone with sharp corners"),
    ("smaragd", "emerald-cut gemstone with cut-off corners and long parallel step facets"),
    ("zehneck", "ten-sided decagon-cut gemstone"),
    ("langsechseck", "elongated hexagon-cut gemstone with pointed ends"),
]
# Einzelne Bilder, deren Umriss beim ersten Seed nicht sauber war: (Seed-Zuschlag, Denoise)
JEWEL_REROLL = {
    "gem_sechseck_saphir": (500, 0.74), "gem_zehneck_topas": (500, 0.74), "gem_raute_topas": (500, 0.74),
    "gem_dreieck_saphir": (500, 0.74), "gem_langsechseck_rubin": (500, 0.74), "gem_rechteck_topas": (500, 0.74),
}
JEWEL_COLORS = [
    ("rubin", "Ruby red: bevels in deep wine red and crimson, the glowing core in bright cherry red with a pale pink light swirl."),
    ("smaragd", "Emerald green: bevels in deep forest green, the glowing core in vivid emerald with a pale mint and lime light swirl."),
    ("saphir", "Sapphire blue: bevels in deep indigo and royal blue, the glowing core in bright blue with a pale cyan light swirl."),
    ("topas", "Golden topaz: bevels in deep amber and burnt orange, the glowing core in warm gold with a pale lemon-yellow light swirl."),
    ("opal", "Turquoise opal: bevels in deep teal, the glowing core in bright aqua with a pale light swirl shimmering in soft pink, violet and gold."),
]

STYLE_BLD = (
    "Soft children's book watercolor illustration, warm cozy pastel colors, gentle paper texture, delicate thin ink outline. "
    "A single small storybook village building seen from the front and slightly above, the front door clearly visible at the bottom center facing the viewer, "
    "standing on a small patch of grass. Centered, small in frame with generous empty margin. "
    "Isolated on a perfectly plain flat pure white background, no other buildings, no scenery, no text."
)
STYLE_LEAF = (
    "Soft children's book watercolor illustration, gentle paper texture, delicate thin ink outline. "
    "A single leaf hanging straight down, its short stem at the top center, the leaf tip pointing down, seen flat from the front. "
    "Centered, filling most of the frame. Isolated on a perfectly plain flat pure white background, no branch, no other leaves, no scenery, no text."
)
STYLE_FG = (
    "Soft children's book watercolor illustration, rich lush greens, gentle paper texture, delicate thin ink outline. "
    "Seen from below, as if very close to the viewer. Centered, filling most of the frame. "
    "Isolated on a perfectly plain flat pure white background, no trunk base, no ground, no scenery, no text."
)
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
    # Schaustücke: gem_<form>_<farbe>, Seed 7000 + 10*Form + Farbe (+ Nachbesserung aus JEWEL_REROLL)
**{"gem_%s_%s" % (sk, ck): (STYLE_JEWEL, "A single %s. %s" % (sd, cd), 7000 + 10 * si + ci)
   for si, (sk, sd) in enumerate(JEWEL_SHAPES) for ci, (ck, cd) in enumerate(JEWEL_COLORS)},
    # Werkstatt-Minispiele (Schmiede, Gießerei, Esse, Gravur, Erz sortieren)
    "obj_anvil": (STYLE_PROP, "A heavy dark iron blacksmith anvil with a horn on the right, standing on a short thick wooden stump, side view.", 3401),
    "obj_blade": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly from the side, flat"),
                  "A single broad flat double-edged sword blade without hilt, wide like a leaf blade, about one sixth as tall as it is long, "
                  "glowing orange-red hot freshly forged metal with bright yellow glowing patches and a darker central fuller groove, "
                  "lying perfectly horizontal, the pointed tip on the right, a short bare tang on the left, filling the width of the frame.", 3412, (1024, 512)),
    "obj_hammer": (STYLE_PROP, "A blacksmith's forging hammer with a heavy dark iron head and a worn light wooden handle, side view, the head at the top.", 3403),
    "obj_crucible": (STYLE_PROP, "A dark iron foundry crucible pot with a small pouring spout on the right and two side handles, "
                     "filled to the brim with glowing bright orange molten metal, side view.", 3404),
    "obj_bellows": (STYLE_PROP, "A big classic blacksmith hand bellows shaped like a wide pear: two dark brown wooden boards, pleated dark leather between them, "
                    "two wooden handles at the back on the left and a long brass nozzle pointing right, strong colors, side view.", 3415),
    "obj_tablet": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly straight from the front, flat"),
                   "A single blank flat smooth dark blue-grey slate stone tablet, wide rectangle with slightly rounded worn corners, "
                   "nothing carved or written on it, filling most of the frame.", 3406, (1024, 768)),
    "ore_eisen": (STYLE_PROP, "A single chunk of raw iron ore, dark grey rock with rusty red-brown streaks.", 3501),
    "ore_silber": (STYLE_PROP, "A single chunk of raw silver ore, pale grey rock with shiny bright silver-white metallic veins.", 3502),
    "ore_mond": (STYLE_PROP, "A single chunk of magical moon metal ore, pale cream rock with glowing soft golden crescent-shaped veins.", 3503),
    "ore_kohle": (STYLE_PROP, "A single lump of glossy black coal with sharp shiny facets.", 3504),
    "ore_stein": (STYLE_PROP, "A single chunk of worthless rubble, rough angular dull brown-beige sandstone rock with dirt and cracks.", 3515),
    # Abschrecken, Schloss, Tränke
    "obj_barrel": (STYLE_PROP, "A wide open wooden quenching barrel with iron bands, filled to the top with dark blue water, side view, slightly from above.", 3601),
    "obj_lock": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly straight from the front, flat"),
                 "A big round ornate brass lock plate of a treasure chest with a single large keyhole in the center, engraved rim, four rivets.", 3602),
    "obj_cauldron": (STYLE_PROP, "A round black iron witch's cauldron on three short legs, filled with glowing bubbling pale liquid, side view.", 3603),
    "ing_kraut": (STYLE_PROP, "A small bundle of fresh green healing herbs tied with string.", 3604),
    "ing_pilz": (STYLE_PROP, "A single cute red toadstool mushroom with white spots.", 3605),
    "ing_beere": (STYLE_PROP, "A small cluster of shiny dark blue berries with two leaves.", 3606),
    "ing_feder": (STYLE_PROP, "A single elegant golden-orange bird feather.", 3607),
    "ing_kristall": (STYLE_PROP, "A small pile of glittering violet crystal powder with one small violet crystal.", 3608),
    # Ruhige Spiele: Teich, Fische, Schrank
    "bg_pond": (STYLE_BG, "A calm village pond at golden late afternoon seen from the grassy shore, wide still blue-green water filling the lower two thirds, "
                "reeds and cattails at the left and right edges, a small wooden jetty in the lower left corner, soft willow trees on the far shore, "
                "gentle light reflections, peaceful and uncluttered open water in the center.", 4103, (1472, 832)),
    "bg_study": (STYLE_BG, "Interior of a cozy cottage room at evening, warm lamplight, wooden floorboards, a window with soft blue dusk light on the far right, "
                 "a woven rug, potted plants, soft dark vignette edges, the center of the picture calm, warm and uncluttered.", 4104, (1472, 832)),
    "obj_backpack": (STYLE_PROP, "An open worn brown leather adventurer's backpack lying on its side, flap open, a few raw colorful gemstones spilling out.", 3701),
    "obj_cloth": (STYLE_PROP, "A small soft folded polishing cloth of pale cream chamois leather, slightly crumpled.", 3702),
    "fish_rotauge": (STYLE_PROP, "A small silver roach fish with red eyes and reddish fins, side view facing right.", 3711),
    "fish_barsch": (STYLE_PROP, "A green-gold striped European perch fish with a spiky dorsal fin and orange fins, side view facing right.", 3712),
    "fish_karpfen": (STYLE_PROP, "A plump golden-brown carp fish with big scales and small barbels, side view facing right.", 3713),
    "fish_forelle": (STYLE_PROP, "A rainbow trout fish with pink stripe and black spots, side view facing right.", 3714),
    "fish_hecht": (STYLE_PROP, "A long slender olive green pike fish with pale spots and a long toothy snout, side view facing right.", 3715),
    "fish_wels": (STYLE_PROP, "A big dark grey catfish with long whiskers and a wide flat head, side view facing right.", 3716),
    "fish_gold": (STYLE_PROP, "A shiny golden crucian carp fish with gleaming gold scales, side view facing right.", 3717),
    "fish_mond": (STYLE_PROP, "A magical pale silver-blue moonfish with softly glowing fins and tiny star-like spots, side view facing right.", 3718),
    "obj_boot": (STYLE_PROP, "An old soggy brown leather boot with a hole and a little pond weed hanging from it.", 3719),
    # Draußen: Erz abbauen und Bäume fällen
    "hero_finn_work": (STYLE_HERO.replace("three-quarter view facing right, standing", "seen exactly from the side, facing right, standing with feet apart"),
                       "A cheerful slim river otter adventurer wearing a floppy green fishing hat, both empty paws held forward at chest height ready to grip a tool handle, holding nothing, determined look.", 1105),
    "obj_pickaxe": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly from the side, flat"),
                    "A sturdy miner's pickaxe with a long straight wooden handle pointing straight down and a curved iron double-pointed head at the top, horizontal.", 3801),
    "obj_axe_stein": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly from the side, flat"),
                      "A primitive stone axe: a grey chipped flint blade lashed with leather straps to the top of a straight wooden handle pointing straight down, blade facing right.", 3802),
    "obj_axe_eisen": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly from the side, flat"),
                      "A woodcutter's iron axe: a dark grey iron blade at the top of a straight wooden handle pointing straight down, blade facing right.", 3803),
    "obj_axe_silber": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen exactly from the side, flat"),
                       "A fine woodcutter's axe with a gleaming polished pale blue-silver steel blade with a small engraved rune, at the top of a straight dark wooden handle pointing straight down, blade facing right.", 3804),
    "tree_fichte": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from the side"),
                    "A single tall slim spruce fir tree with a straight brown trunk clearly visible at the bottom, dark green layered branches.", 3811, (768, 1024)),
    "tree_eiche": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from the side"),
                   "A single sturdy old oak tree with a thick gnarled brown trunk clearly visible at the bottom, a wide round crown of green leaves.", 3812, (768, 1024)),
    "tree_glut": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from the side"),
                  "A single magical ember tree with a dark charcoal trunk with softly glowing orange cracks, clearly visible at the bottom, and a crown of glowing orange-red autumn leaves.", 3813, (768, 1024)),
    "log_fichte": (STYLE_PROP, "A short cut log of pale spruce wood with light bark, showing the round end with growth rings.", 3821),
    "log_eiche": (STYLE_PROP, "A short cut log of dark brown oak wood with rough bark, showing the round end with growth rings.", 3822),
    "log_glut": (STYLE_PROP, "A short cut log of charcoal black wood with glowing orange cracks, showing the round glowing end.", 3823),
    "bg_quarry": (STYLE_BG, "A sunny rocky clearing at the edge of a forest, grey boulders and a low cliff face in the background, a few ferns, "
                  "soft green grass on the ground in the lower third, the center of the picture calm and uncluttered.", 4105, (1472, 832)),
    "bg_cavemine": (STYLE_BG, "Inside a softly lit crystal cave, dark blue-grey rock walls, a few small pale blue crystals glowing on the far walls, "
                    "flat stone floor in the lower third, the center of the picture calm, dark and uncluttered.", 4106, (1472, 832)),
    "bg_forest": (STYLE_BG, "A peaceful forest clearing in the morning, tall tree trunks in the background, soft light rays, mossy ground with ferns "
                  "in the lower third, the center of the picture calm and uncluttered.", 4107, (1472, 832)),
    "tex_rock": (STYLE_TEX, "Cross-section of layered grey-brown sedimentary rock with fine wavy strata lines and tiny pebbles, side view.", 4205),
    # Dorf: ein Haus pro Minispiel (einzelne Bilder, damit sie später aufgewertet werden können)
    "house_home": (STYLE_BLD, "A cozy round cottage home with buttery yellow plaster walls, a thick golden thatched straw roof, a round green door, flower boxes under the windows, a little smoking chimney.", 3901),
    "house_grind": (STYLE_BLD, "A gem cutter's workshop with pale blue walls and a slate blue roof, a large round stone grinding wheel next to the door and a hanging sign shaped like a sparkling gemstone, crystal jars in the window.", 3902),
    "house_forge": (STYLE_BLD, "A sturdy blacksmith forge with peach stone walls and a terracotta tile roof, a glowing orange hearth visible through a wide window, an iron anvil in front of the door, a tall stone chimney with smoke.", 3903),
    "house_foundry": (STYLE_BLD, "A small metal foundry with soot-darkened red brick walls and a green copper roof, a tall brick chimney, a glowing crucible and sand casting molds by the door.", 3904),
    "house_kiln": (STYLE_BLD, "A charcoal burner's wooden hut with a mossy roof, a round dome-shaped clay kiln beside it glowing with orange embers, a big leather bellows by the door, stacked firewood.", 3905),
    "house_quench": (STYLE_BLD, "A small grey stone water house with a big wooden water wheel on its side, a large wooden barrel full of water by the door, blue painted shutters.", 3906),
    "house_rune": (STYLE_BLD, "A narrow little round stone tower of a rune carver with a pointed violet roof, glowing pale blue rune symbols carved on stone tablets leaning by the door, a round window.", 3907),
    "house_shed": (STYLE_BLD, "An open wooden ore storage barn with a red roof, small mining carts and baskets full of grey, silver and yellow ore stones in front, a pickaxe leaning on the wall.", 3908),
    "house_lock": (STYLE_BLD, "A tiny locksmith's shop with mint green walls and a dark grey roof, a big golden key hanging as a shop sign above the door, small treasure chests and padlocks in the window.", 3909),
    "house_herb": (STYLE_BLD, "A crooked little herbalist's potion cottage with a mossy green roof, bundles of drying herbs hanging under the eaves, a bubbling black cauldron by the door, colorful potion bottles in the window, mushrooms around it.", 3910),
    "house_fishhut": (STYLE_BLD, "A tiny wooden fisherman's hut on short stilts with a reed roof, fishing rods and a net hanging on the wall, a small barrel by the door.", 3911),
    "deco_well": (STYLE_PROP, "A round stone village well with a small wooden roof and a wooden bucket.", 3921),
    "deco_lantern": (STYLE_PROP, "A slim wooden lamp post with a warm softly glowing lantern hanging from it.", 3922),
    "deco_bench": (STYLE_PROP, "A small wooden garden bench.", 3923),
    "deco_flowers": (STYLE_PROP, "A small low round clump of colorful wildflowers, pink, yellow and white.", 3924),
    "deco_fence": (STYLE_PROP, "A short section of a low rustic wooden picket fence, three posts long.", 3925),
    "deco_barrels": (STYLE_PROP, "Two wooden barrels and a small wooden crate standing together.", 3926),
    "deco_bush": (STYLE_PROP, "A round fluffy green bush with a few tiny white flowers.", 3927),
    "deco_sign": (STYLE_PROP, "A wooden village signpost with two blank arrow-shaped boards.", 3928),
    "deco_lily": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from directly above"), "Three floating round green water lily pads and one small pink water lily flower.", 3929),
    "deco_reeds": (STYLE_PROP, "A clump of tall green reeds with brown cattails.", 3930),
    "deco_cart": (STYLE_PROP, "A small wooden hand cart loaded with a few logs.", 3931),
    # Waldsiedlung: Baumstamm-Haus, Höhle, Riesenstämme (Krone außerhalb des Bildes), viel Gebüsch
    "house_trunk": (STYLE_BLD.replace("standing on a small patch of grass", "only the lower part of the trunk shown, the trunk continues straight up and is cut off by the top edge of the picture"),
                    "A huge ancient hollow tree trunk turned into a cozy animal home, a round green wooden door between big mossy roots at the base, two small round windows with warm light higher up the bark, a tiny lantern and a little wooden step, ivy on the bark, no leaves, no canopy.", 3961, (832, 1216)),
    "house_cave": (STYLE_BLD.replace("A single small storybook village building", "A single small storybook dwelling"),
                   "A cozy cave home dug into a big rounded mossy grey boulder hill, an arched wooden door frame set into the rock with a round wooden door, a hanging lantern, a small mine cart with ore beside the entrance, ferns and grass tufts on top of the rock.", 3962),
    "trunk_giant_a": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from the side"), "The lower part of a gigantic ancient tree trunk with huge gnarled spreading roots, thick brown mossy bark, a little ivy, the trunk goes straight up and is cut off by the top edge of the picture, no branches, no leaves.", 3963, (832, 1216)),
    "trunk_giant_b": (STYLE_PROP.replace("seen from a slightly elevated front view", "seen from the side"), "The lower part of an enormous old beech tree trunk, smooth grey-brown bark with patches of green moss, wide roots gripping the ground, a small mushroom cluster at the roots, the trunk goes straight up and is cut off by the top edge of the picture, no branches, no leaves.", 3964, (832, 1216)),
    "deco_bush_b": (STYLE_PROP, "A wide low dense dark green shrub with small leaves.", 3965),
    "deco_bush_c": (STYLE_PROP, "A tall rounded leafy light green bush, slightly uneven and wild.", 3966),
    "deco_fern": (STYLE_PROP, "A lush clump of green forest ferns with arching fronds.", 3967),
    "deco_berry": (STYLE_PROP, "A small round bush with dark green leaves and clusters of red berries.", 3968),
    "deco_mushrooms": (STYLE_PROP, "A small cluster of three cute forest mushrooms with red and cream caps in a tuft of moss.", 3969),
    "deco_stump": (STYLE_PROP, "An old cut tree stump with visible roots and a little moss on top.", 3970),
    "deco_log": (STYLE_PROP, "A fallen mossy log lying on its side with a small fern growing beside it.", 3971),
    "deco_rockmoss": (STYLE_PROP, "A small cluster of rounded grey stones covered with soft green moss.", 3972),
    "deco_grass": (STYLE_PROP, "A tuft of tall wild meadow grass with a few tiny blue flowers.", 3973),
    # Einzelne riesige Blätter direkt vor der Kamera (Stiel oben, Blatt hängt nach unten): die Welt wirkt winzig
    "fg_leaf_oak": (STYLE_LEAF, "One single large green oak leaf with rounded lobes and visible veins.", 3981, (768, 1024)),
    "fg_leaf_maple": (STYLE_LEAF, "One single large maple leaf, fresh green turning slightly yellow at the tips, visible veins.", 3982, (768, 1024)),
    "fg_leaf_beech": (STYLE_LEAF, "One single large smooth oval beech leaf, light spring green, fine parallel veins.", 3983, (768, 1024)),
    "fg_leaf_ivy": (STYLE_LEAF, "One single large heart-shaped dark green ivy leaf with pale veins.", 3984, (768, 1024)),
    "fg_leaf_birch": (STYLE_LEAF, "One single large serrated birch leaf, golden yellow-green, visible veins.", 3985, (768, 1024)),
    "fg_branch_a": (STYLE_FG, "A large lush leafy tree branch hanging down diagonally, dense layered green leaves in several shades.", 3941),
    "fg_branch_b": (STYLE_FG, "A big dense cluster of overlapping large green and yellow-green tree leaves, like the edge of a tree canopy.", 3942),
    "fg_branch_c": (STYLE_FG, "A leafy oak twig with many leaves, some green, a few turning golden.", 3943),
    "tex_cobble": (STYLE_TEX, "A cobblestone path of rounded warm beige, sand and light grey pebbles tightly packed, with a little moss between the stones.", 4206),
    "bg_forge": (STYLE_BG, "Interior of a cozy village blacksmith forge at evening, a glowing stone hearth with orange embers on the far left, "
                 "tongs and hammers hanging on the wall, a heavy dark wooden workbench in the lower foreground, warm orange firelight, "
                 "soft dark vignette edges, the center of the picture calm, dark and uncluttered.", 4102, (1472, 832)),
    # Hintergründe / Texturen (ohne Freistellen)
    "bg_workshop": (STYLE_BG, "Interior of a cozy gem cutter's workshop at evening, a sturdy wooden workbench in the lower foreground, warm candle and lantern light, "
                    "shelves with glass jars of colorful raw gemstones, hanging tools, soft dark vignette edges, the center of the picture calm and uncluttered.", 4101, (1472, 832)),
    "tex_grass": (STYLE_TEX, "Soft pale green meadow grass with tiny scattered clover leaves and a few small light flowers.", 4201),
    "tex_cave": (STYLE_TEX, "Cool grey-blue stone cave floor with small pebbles and faint cracks.", 4202),
    "tex_nest": (STYLE_TEX, "Dark ink-black and deep violet organic ground with faint glowing purple veins and spores.", 4203),
}


# Bild-zu-Bild: liegt fuer ein Asset eine Vorlage guide_<name>.png in GUIDES, wird sie hochgeladen und
# nur teilweise neu gemalt (DENOISE). So bleibt der Umriss der Vorlage erhalten.
GUIDES = os.environ.get("KLEINOD_GUIDES", os.path.join(os.path.dirname(os.path.abspath(__file__)), "guides"))
DENOISE = float(os.environ.get("KLEINOD_DENOISE", "0.82"))


def workflow(prompt: str, seed: int, prefix: str, w: int = 1024, h: int = 1024, guide: str = "") -> dict:
    wf = _workflow(prompt, seed, prefix, w, h)
    if guide:
        wf["10"] = {"class_type": "LoadImage", "inputs": {"image": guide}}
        wf["11"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["10", 0], "vae": ["3", 0]}}
        wf["7"]["inputs"]["latent_image"] = ["11", 0]
        wf["7"]["inputs"]["denoise"] = DENOISE
        del wf["6"]
    return wf


def upload(path: str) -> str:
    bnd = uuid.uuid4().hex
    nl = chr(13) + chr(10)
    head = ("--" + bnd + nl + 'Content-Disposition: form-data; name="image"; filename="' + os.path.basename(path) + '"' + nl
            + "Content-Type: image/png" + nl + nl).encode()
    tail = (nl + "--" + bnd + nl + 'Content-Disposition: form-data; name="overwrite"' + nl + nl + "true" + nl
            + "--" + bnd + "--" + nl).encode()
    body = head + open(path, "rb").read() + tail
    req = urllib.request.Request(URL + "/upload/image", data=body, headers={"Content-Type": "multipart/form-data; boundary=" + bnd})
    return json.loads(urllib.request.urlopen(req).read())["name"]


def _workflow(prompt: str, seed: int, prefix: str, w: int = 1024, h: int = 1024) -> dict:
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
        global DENOISE
        if name in JEWEL_REROLL:
            seed += JEWEL_REROLL[name][0]
            DENOISE = JEWEL_REROLL[name][1]
        else:
            DENOISE = float(os.environ.get("KLEINOD_DENOISE", "0.82"))
        gp = os.path.join(GUIDES, "guide_" + name + ".png")
        guide = upload(gp) if os.path.exists(gp) else ""
        wf = workflow(subject + " " + style, seed, "kleinod_" + name, w, h, guide)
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
