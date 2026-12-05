extends Node
## Autoload "Data": Spieldaten und reine Rechenfunktionen (Port von engine.js).
## Hier gibt es keine Grafik und keinen Spielstand, nur Zahlen und Formeln.

# ---------------------------------------------------------------- Edelsteine
const GEM_TYPES := {
	"rubin":   {"name": "Rubin",   "color": Color("#d9455f"), "stat": "dmg",   "label": "Schaden",   "k": 35.0},
	"smaragd": {"name": "Smaragd", "color": Color("#3fae72"), "stat": "hp",    "label": "Leben",     "k": 35.0},
	"saphir":  {"name": "Saphir",  "color": Color("#4a86d8"), "stat": "heal",  "label": "Heilkraft", "k": 35.0},
	"topas":   {"name": "Topas",   "color": Color("#e3a53a"), "stat": "armor", "label": "Panzerung (gegen Wuchtschläge)", "k": 25.0},
	"opal":    {"name": "Opal",    "color": Color("#7fcfc4"), "stat": "ward",  "label": "Reinheit (gegen Gift)", "k": 25.0},
}

## Schwierigkeit eines Rohsteins (grade 1..3). Pro Schwierigkeit gibt es mehrere Zielformen,
## jeder neue Rohstein bekommt zufällig eine davon.
const TIERS := ["", "Leicht", "Mittel", "Schwer"]
const TIER_SHAPES := [[], ["quadrat", "dreieck", "sechseck"], ["achteck", "rechteck", "raute"], ["smaragd", "zehneck", "langsechseck"]]
## Wie schnell die Scheibe in den Stein frisst (härtere Aufträge = weniger Spielraum).
const TIER_SPEED := [1.0, 0.85, 1.0, 1.2]

static func _regular(n: int, start: float = 0.0) -> Array:
	var f := []
	for k in n:
		f.append([start + k * 360.0 / n, 1.0])
	return f

## Zielformen als Facetten [Richtung in Grad, Abstand von der Mitte], nach Richtung sortiert.
## sym = Drehsymmetrie in Grad.
var SHAPES := {
	"quadrat": {"name": "Quadrat", "sym": 90.0, "facets": _regular(4)},
	"dreieck": {"name": "Dreieck", "sym": 120.0, "facets": _regular(3, 90.0)},
	"sechseck": {"name": "Sechseck", "sym": 60.0, "facets": _regular(6)},
	"achteck": {"name": "Achteck", "sym": 45.0, "facets": _regular(8)},
	"rechteck": {"name": "Rechteck", "sym": 180.0, "facets": [[0, 1.5], [90, 1.0], [180, 1.5], [270, 1.0]]},
	"raute": {"name": "Raute", "sym": 180.0, "facets": [[30, 1.0], [150, 1.0], [210, 1.0], [330, 1.0]]},
	"smaragd": {"name": "Smaragdschliff", "sym": 180.0,
		"facets": [[0, 1.5], [45, 1.5], [90, 1.0], [135, 1.5], [180, 1.5], [225, 1.5], [270, 1.0], [315, 1.5]]},
	"zehneck": {"name": "Zehneck", "sym": 36.0, "facets": _regular(10)},
	"langsechseck": {"name": "Langes Sechseck", "sym": 180.0,
		"facets": [[0, 1.7], [60, 1.0], [120, 1.0], [180, 1.7], [240, 1.0], [300, 1.0]]},
}

func shape_of(st: Dictionary) -> Dictionary:
	return SHAPES.get(st.get("shape", ""), SHAPES[TIER_SHAPES[clampi(int(st.grade), 1, 3)][0]])

## Seltenheit aus der Gesamtwertung (0..1). Die Werte eines Steins hängen nur davon ab.
const RARITIES := [
	{"name": "Gewöhnlich",   "min": 0.0,  "mult": 0.35, "color": Color("#a8a29a")},
	{"name": "Ungewöhnlich", "min": 0.55, "mult": 0.5, "color": Color("#6cc070")},
	{"name": "Selten",       "min": 0.72, "mult": 0.65, "color": Color("#4f9be0")},
	{"name": "Episch",       "min": 0.85, "mult": 0.85, "color": Color("#a45ee0")},
	{"name": "Legendär",     "min": 0.94, "mult": 1.1,  "color": Color("#f2b93a")},
]

func rarity_of(total: float) -> int:
	var r := 0
	for i in RARITIES.size():
		if total >= RARITIES[i].min:
			r = i
	return r

# ---------------------------------------------------------------- Metalle / Ausrüstung
const METALS := {
	"eisen":  {"name": "Eisen",       "pot": 0.8, "color": Color("#8f9aa6")},
	"silber": {"name": "Silberstahl", "pot": 1.1, "color": Color("#c4d3e2")},
	"mond":   {"name": "Mondmetall",  "pot": 1.4, "color": Color("#e8d79a")},
}

## Holzarten: hp = wie viele Axt-Treffer (bei Schaden 1), need = nötige Axt, fire = Güte-Bonus im Schmiedefeuer.
const WOODS := {
	"fichte": {"name": "Fichtenholz", "tree": "Fichte", "hp": 40.0, "need": 1, "fire": 0.03, "logs": 3},
	"eiche":  {"name": "Eichenholz",  "tree": "Eiche",  "hp": 80.0, "need": 2, "fire": 0.07, "logs": 3},
	"glut":   {"name": "Glutholz",    "tree": "Glutbaum", "hp": 130.0, "need": 3, "fire": 0.12, "logs": 2},
}

## Äxte: Schaden pro Hieb. Bessere Äxte schmiedet man in der Schmiede.
const AXES := [
	{},
	{"name": "Steinaxt", "dmg": 1.0, "tex": "obj_axe_stein", "cost": {}},
	{"name": "Eisenaxt", "dmg": 2.0, "tex": "obj_axe_eisen", "cost": {"eisen": 4, "fichte": 4}},
	{"name": "Silberaxt", "dmg": 3.4, "tex": "obj_axe_silber", "cost": {"silber": 4, "eiche": 4}},
]

const WEAPONS := {
	"schwert": {"name": "Schwert",      "hero": "otter",  "stat": "dmg"},
	"hammer":  {"name": "Streitkolben", "hero": "baer",   "stat": "dmg"},
	"sichel":  {"name": "Sichel",       "hero": "fleder", "stat": "dmg"},
	"stab":    {"name": "Stab",         "hero": "eule",   "stat": "heal"},
}

# ---------------------------------------------------------------- Helden
const HERO_DEFS := [
	{"id": "baer", "name": "Holger", "role": "Tank", "hp": 700.0, "atk": 14.0, "spd": 1.3, "range": 10.0, "r": 15.0, "speed": 70.0,
	 "tex": "baer_full", "weapon": "hammer",
	 "ab": [{"id": "spott", "name": "Spott", "cd": 14.0, "tip": "Zieht alle Gegner in der Nähe auf Holger"},
			{"id": "erdstoss", "name": "Erdstoß", "cd": 10.0, "tip": "Flächenschaden um Holger"}]},
	{"id": "otter", "name": "Kiesel", "role": "Nahkämpfer", "hp": 420.0, "atk": 24.0, "spd": 1.0, "range": 10.0, "r": 12.0, "speed": 88.0,
	 "tex": "maus_full", "weapon": "schwert",
	 "ab": [{"id": "wucht", "name": "Wucht", "cd": 8.0, "tip": "Starker Schlag aufs Ziel"},
			{"id": "wirbel", "name": "Wirbel", "cd": 12.0, "tip": "Flächenschaden um Kiesel"}]},
	{"id": "fleder", "name": "Grimm", "role": "Fernkämpfer", "hp": 300.0, "atk": 18.0, "spd": 1.1, "range": 140.0, "r": 11.0, "speed": 80.0,
	 "tex": "rabe_full", "weapon": "sichel",
	 "ab": [{"id": "sturm", "name": "Flügelsturm", "cd": 10.0, "tip": "Flächenschaden um das Ziel"}]},
	{"id": "eule", "name": "Harald", "role": "Heiler", "hp": 340.0, "atk": 0.0, "heal": 24.0, "spd": 1.5, "range": 130.0, "r": 12.0, "speed": 70.0,
	 "tex": "eule_full", "weapon": "stab",
	 "ab": [{"id": "heil", "name": "Heilung", "cd": 5.0, "tip": "Starke Einzelheilung"},
			{"id": "brise", "name": "Brise", "cd": 16.0, "tip": "Heilt alle Helden in der Nähe"}]},
]

func hero_def(id: String) -> Dictionary:
	for h in HERO_DEFS:
		if h.id == id:
			return h
	return {}

# ---------------------------------------------------------------- Begegnungen
const ENEMY_TEX := {
	"wasp": "enemy_wasp", "spitter": "enemy_spitter", "beetle": "enemy_beetle",
	"moth": "enemy_moth_queen", "mothling": "enemy_moth",
}

func encounter(id: String) -> Dictionary:
	match id:
		"kaefer":
			return {"id": "kaefer", "name": "Panzerkäfer", "kind": "beetle",
				"desc": "Ein Koloss. Er markiert einen Kreis auf dem Boden und zermalmt alles darin.",
				"hint": "Zieh Helden aus dem lila Kreis, bevor er zuschlägt. Panzerung und Leben fangen Treffer ab, Spott hält ihn auf Holger.",
				"waves": [[{"name": "Panzerkäfer", "kind": "beetle", "hp": 5200.0, "atk": 24.0, "spd": 2.0, "r": 34.0, "speed": 34.0, "boss": true}]],
				"abilities": [{"type": "crush", "dmg": 450.0, "every": 8.0, "first": 6.0, "warn": 2.2}],
				"loot": {"types": ["smaragd", "topas", "rubin"], "grades": [2, 3], "n": 2, "chance": 1.0, "metal": ["silber", 2]}}
		"koenigin":
			return {"id": "koenigin", "name": "Mottenkönigin", "kind": "moth",
				"desc": "Gift, Schrei und Kokons.",
				"hint": "Der Schrei trifft alle in der Nähe der Königin – weg vom Kreis. Gift tickt lange: Reinheit und Heilung zählen. Räume die Motten auf.",
				"waves": [[{"name": "Mottenkönigin", "kind": "moth", "hp": 10500.0, "atk": 26.0, "spd": 2.0, "r": 36.0, "speed": 30.0, "boss": true}]],
				"abilities": [{"type": "rot", "dps": 30.0, "dur": 12.0, "every": 8.0, "first": 4.0, "count": 2},
							  {"type": "scream", "dmg": 160.0, "every": 15.0, "first": 9.0, "warn": 2.2},
							  {"type": "moths", "every": 20.0, "first": 12.0, "count": 2}],
				"loot": {"types": ["saphir", "opal", "smaragd"], "grades": [3, 3], "n": 2, "chance": 1.0, "metal": ["mond", 4]}}
	return {}

## Wespenschwarm aus der Welt. zone "A" = Wald, "B" = Höhle.
func roam_encounter(zone: String, n: int) -> Dictionary:
	var a_zone := zone == "A"
	var wasp := {"name": "Wespe" if a_zone else "Dunkelwespe", "kind": "wasp",
		"hp": 260.0 if a_zone else 760.0, "atk": 13.0 if a_zone else 26.0, "spd": 1.5 if a_zone else 1.35,
		"r": 11.0, "speed": 80.0 if a_zone else 90.0}
	var first_n := int(ceil(n * 0.6))
	var first := []
	var second := []
	for i in first_n:
		first.append(wasp.duplicate())
	for i in n - first_n:
		second.append(wasp.duplicate())
	if not a_zone:
		second.append({"name": "Schleimspucker", "kind": "spitter", "hp": 420.0, "atk": 20.0, "spd": 2.2, "r": 13.0,
			"speed": 50.0, "range": 150.0, "mode": "weakest"})
	return {"id": "roam" + zone, "name": "Wespenschwarm" if a_zone else "Dunkelwespen", "kind": "wasp",
		"desc": "", "hint": "", "waves": [first, second], "abilities": [],
		"loot": {"types": ["rubin", "topas", "smaragd"] if a_zone else ["saphir", "opal", "smaragd"],
			"grades": [1, 2] if a_zone else [2, 3], "n": 1, "chance": 0.6,
			"metal": ["eisen" if a_zone else "silber", 1 + randi() % 2]}}

# ---------------------------------------------------------------- Schleifen: Geometrie
## Ein Stein ist eine Liste von 360 Radien (einer pro Grad).

## Erzeugt einen Rohstein. grade 1..3 = Leicht / Mittel / Schwer.
## Größe und Form sind zufällig: kleine Brocken, lange Splitter, Kerben. Nicht aus jedem Rohstein
## lässt sich ein großer Stein schleifen – bewertet wird deshalb gegen das, was möglich gewesen wäre.
func gen_rough(grade: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var base := rng.randf_range(72.0, 124.0)
	var amp := base * (0.07 + 0.025 * grade)
	var harmonics := []
	for p in [[2, 1.0], [3, 0.75], [4, 0.45], [5, 0.4], [7, 0.25]]:
		harmonics.append([p[0], amp * p[1] * rng.randf_range(0.3, 1.0), rng.randf() * TAU])
	# Manche Rohsteine haben Kerben (abgeplatzte Stellen).
	var dents := []
	for k in rng.randi_range(0, grade):
		dents.append([rng.randf() * 360.0, rng.randf_range(8.0, 22.0), base * rng.randf_range(0.08, 0.2)])
	var r := []
	r.resize(360)
	for i in 360:
		var a := deg_to_rad(i)
		var v := base
		for h in harmonics:
			v += h[1] * sin(h[0] * a + h[2])
		for d in dents:
			var x: float = ang_diff(i, d[0]) / d[1]
			v -= d[2] * exp(-x * x)
		r[i] = maxf(v, base * 0.62)
	var pool: Array = TIER_SHAPES[clampi(grade, 1, 3)]
	return {"R": r, "shape": pool[rng.randi() % pool.size()]}

func ang_diff(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0

## Wie weit ragt der Stein in Richtung phi (Grad) heraus?
func max_proj(r: Array, phi: float) -> float:
	var m := 0.0
	for i in 360:
		var d := ang_diff(i, phi)
		if absf(d) < 90.0:
			var p: float = r[i] * cos(deg_to_rad(d))
			if p > m:
				m = p
	return m

## Schneidet eine gerade Facette in Richtung phi auf Höhe h. Ändert r und mask direkt.
func apply_cut(r: Array, mask: Array, phi: float, h: float) -> void:
	for i in 360:
		var d := ang_diff(i, phi)
		if absf(d) < 89.0:
			var lim := h / cos(deg_to_rad(d))
			if lim < r[i]:
				r[i] = lim
				mask[i] = 1

## Bonus eines fertigen Steins in Prozent. Hängt von Art, Seltenheit und Schwierigkeit ab.
func gem_bonus(g: Dictionary) -> float:
	if g.is_empty():
		return 0.0
	var tier: float = 0.5 + 0.25 * g.grade
	return GEM_TYPES[g.type].k * RARITIES[int(g.get("rarity", 0))].mult * tier

func gem_desc(g: Dictionary) -> String:
	return "+%d%% %s" % [roundi(gem_bonus(g)), GEM_TYPES[g.type].label]

func rarity_name(g: Dictionary) -> String:
	return RARITIES[int(g.get("rarity", 0))].name

func rarity_color(g: Dictionary) -> Color:
	return RARITIES[int(g.get("rarity", 0))].color

func stars(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(3 - n)

# ---------------------------------------------------------------- Werte der Helden
func item_bonus(it: Dictionary) -> Dictionary:
	var b := {"dmg": 0.0, "heal": 0.0, "hp": 0.0, "armor": 0.0}
	if it.is_empty():
		return b
	var p: float = METALS[it.metal].pot
	var q := pow(it.q, 1.3)
	if it.kind == "weapon":
		if WEAPONS[it.type].stat == "heal":
			b.heal = 40.0 * p * q
		else:
			b.dmg = 40.0 * p * q
	else:
		b.hp = 35.0 * p * q
		b.armor = 12.0 * p * it.q
	return b

func item_desc(it: Dictionary) -> String:
	var b := item_bonus(it)
	if it.kind == "weapon":
		return "+%d%% %s" % [roundi(b.dmg + b.heal), "Heilkraft" if b.heal > 0 else "Schaden"]
	return "+%d%% Leben, %d%% Wuchtschutz" % [roundi(b.hp), roundi(b.armor)]

func item_label(it: Dictionary) -> String:
	if it.get("name", "") != "":
		return "✦ " + it.name
	var base: String = WEAPONS[it.type].name if it.kind == "weapon" else "Rüstung"
	return base + " aus " + METALS[it.metal].name

func gem_label(g: Dictionary) -> String:
	if g.get("name", "") != "":
		return "✦ " + g.name
	return GEM_TYPES[g.type].name

## Endwerte eines Helden aus Waffe, Rüstung und den beiden eingesetzten Steinen.
func hero_stats(def: Dictionary, weapon: Dictionary, armor: Dictionary, gem_w: Dictionary, gem_a: Dictionary) -> Dictionary:
	var s := {"dmg": 0.0, "hp": 0.0, "heal": 0.0, "armor": 0.0, "ward": 0.0}
	for it in [weapon, armor]:
		var b := item_bonus(it)
		for k in b:
			s[k] += b[k]
	for g in [gem_w, gem_a]:
		if not g.is_empty():
			s[GEM_TYPES[g.type].stat] += gem_bonus(g)
	return {"maxhp": roundf(def.hp * (1.0 + s.hp / 100.0)), "dmg": 1.0 + s.dmg / 100.0, "heal": 1.0 + s.heal / 100.0,
		"armor": minf(0.7, s.armor / 100.0), "ward": minf(0.7, s.ward / 100.0), "raw": s}

# ---------------------------------------------------------------- Texturen
var _tex_cache := {}

## Lädt ein Sprite aus res://assets/sprites/ oder (Figuren) res://assets/characters/.
## Gibt null zurück, wenn es fehlt.
func tex(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var t: Texture2D = null
	for dir in ["res://assets/sprites/", "res://assets/characters/"]:
		var path: String = dir + name + ".png"
		if ResourceLoader.exists(path):
			t = load(path)
			break
	_tex_cache[name] = t
	return t
