class_name World
extends Node2D
## Die Oberwelt: Dorf, Wald, Höhle, Nest. Party laufen lassen, Erz und Kristalle abbauen,
## Wespenschwärme und Bosse lösen Kämpfe aus.

signal building_entered(kind: String)
signal fight_requested(enc: Dictionary, roamer: Dictionary)
signal boss_approached(boss: Dictionary)
signal toast(text: String)
signal collected(text: String, color: Color, world_pos: Vector2)
signal node_entered(node: Dictionary)      # Erzvorkommen, Kristall oder Baum: öffnet das passende Minispiel
signal zone_entered(name: String)

const MW := 88
const MH := 40
const TS := 44.0
const BAND0 := 8
const BAND1 := 32
const GATEX := 52
const SPAWN := Vector2(10.4, 19.6)
## Orte ohne Gebäude, die man betreten kann (wie eine Tür).
const SPOTS := []

## Kieselgrund ist eine Lichtung im Wald: Die Häuser stehen frei, nicht auf dem Raster.
## pos = Mitte der Unterkante (in Kacheln, Kommazahlen erlaubt), w = Breite der Grundfläche, hgt = Bildhöhe,
## ext = so viele Pixel wächst der Stamm nach oben aus dem Bild (Baumstamm-Haus). Tür = pos + (0, 0.45).
## Jedes Haus ist ein eigenes Bild (house_<id>), damit es später aufgewertet werden kann.
const BUILDINGS := [
	{"pos": Vector2(3.8, 12.9), "w": 3.0, "kind": "forge", "name": "Schmiede", "tex": "house_forge", "hgt": 168.0},
	{"pos": Vector2(8.2, 11.6), "w": 3.2, "kind": "home", "name": "Heim", "tex": "house_trunk", "hgt": 280.0, "ext": 320.0},
	{"pos": Vector2(12.9, 12.6), "w": 3.0, "kind": "esse", "name": "Köhlerei", "tex": "house_kiln", "hgt": 150.0},
	{"pos": Vector2(17.0, 11.3), "w": 2.8, "kind": "abschrecken", "name": "Härterei", "tex": "house_quench", "hgt": 158.0},
	{"pos": Vector2(20.0, 15.4), "w": 3.0, "kind": "grind", "name": "Schleiferei", "tex": "house_grind", "hgt": 165.0},
	{"pos": Vector2(2.6, 19.6), "w": 2.0, "kind": "gravur", "name": "Runenturm", "tex": "house_rune", "hgt": 190.0},
	{"pos": Vector2(2.9, 25.6), "w": 3.4, "kind": "sortieren", "name": "Erzhöhle", "tex": "house_cave", "hgt": 170.0},
	{"pos": Vector2(16.0, 18.9), "w": 2.8, "kind": "schloss", "name": "Schlosserei", "tex": "house_lock", "hgt": 155.0},
	{"pos": Vector2(20.0, 21.9), "w": 3.0, "kind": "braeu", "name": "Kräuterhütte", "tex": "house_herb", "hgt": 160.0},
	{"pos": Vector2(7.6, 29.2), "w": 3.0, "kind": "giessen", "name": "Gießerei", "tex": "house_foundry", "hgt": 172.0},
	{"pos": Vector2(18.4, 27.0), "w": 2.2, "kind": "angeln", "name": "Angelhütte", "tex": "house_fishhut", "hgt": 120.0},
]

## Trampelpfade: [Breite in Kacheln, Stützpunkte]. Werden als weiche Kurven gezeichnet.
const TRAILS := [
	[0.95, [Vector2(24.5, 20.4), Vector2(21.6, 19.6), Vector2(18.8, 17.7), Vector2(15.6, 16.6), Vector2(12.6, 16.9), Vector2(10.6, 17.6),
		Vector2(8.4, 16.2), Vector2(5.6, 15.0), Vector2(3.8, 13.35)]],
	[0.62, [Vector2(9.4, 16.6), Vector2(8.6, 14.0), Vector2(8.2, 12.05)]],
	[0.62, [Vector2(11.9, 16.7), Vector2(12.6, 14.6), Vector2(12.9, 13.05)]],
	[0.62, [Vector2(15.9, 16.6), Vector2(16.6, 14.0), Vector2(17.0, 11.75)]],
	[0.62, [Vector2(19.3, 18.0), Vector2(20.0, 15.85)]],
	[0.62, [Vector2(21.6, 19.6), Vector2(22.5, 21.0), Vector2(21.7, 22.5), Vector2(20.0, 22.35)]],
	[0.62, [Vector2(11.6, 18.0), Vector2(13.8, 19.9), Vector2(16.0, 19.35)]],
	[0.62, [Vector2(9.6, 18.2), Vector2(6.4, 19.3), Vector2(4.2, 20.5), Vector2(2.6, 20.05)]],
	[0.8, [Vector2(10.6, 17.6), Vector2(10.0, 21.5), Vector2(9.0, 24.6), Vector2(8.4, 26.6)]],
	[0.62, [Vector2(9.6, 22.4), Vector2(6.8, 24.0), Vector2(5.4, 26.4), Vector2(2.9, 26.05)]],
	[0.62, [Vector2(8.4, 26.6), Vector2(9.9, 28.3), Vector2(9.3, 29.9), Vector2(7.6, 29.65)]],
	[0.7, [Vector2(8.4, 26.6), Vector2(11.0, 27.6), Vector2(13.4, 27.3), Vector2(16.0, 27.9), Vector2(18.4, 27.45)]],
]
const PLAZA := Vector2(10.6, 17.4)
const PLAZA_R := 1.9
const POND := Vector2(13.4, 24.4)
const POND_R := Vector2(3.0, 1.9)
## Riesige alte Bäume: man sieht nur den Stamm, die Krone ist weit über dem Bild. [Bild, Fußpunkt, Breite px]
const GIANTS := [
	["trunk_giant_a", Vector2(6.0, 9.7), 200.0], ["trunk_giant_b", Vector2(14.9, 9.5), 190.0], ["trunk_giant_b", Vector2(0.7, 16.4), 180.0],
	["trunk_giant_a", Vector2(22.3, 12.0), 210.0], ["trunk_giant_a", Vector2(0.5, 27.4), 180.0], ["trunk_giant_b", Vector2(19.8, 8.9), 170.0],
	["trunk_giant_a", Vector2(1.6, 9.2), 170.0], ["trunk_giant_b", Vector2(10.9, 8.6), 150.0],
]
## Feste Deko; dazu kommt noch zufällig verteiltes Gebüsch (_scatter_village).
const DECO := [
	["deco_well", Vector2(10.6, 17.1), 70.0],
	["deco_bench", Vector2(9.0, 16.3), 34.0], ["deco_bench", Vector2(12.3, 16.5), 34.0],
	["deco_lantern", Vector2(5.2, 14.2), 64.0], ["deco_lantern", Vector2(14.0, 16.0), 64.0], ["deco_lantern", Vector2(19.0, 19.2), 64.0],
	["deco_lantern", Vector2(9.1, 21.2), 64.0], ["deco_lantern", Vector2(11.7, 26.9), 64.0], ["deco_lantern", Vector2(16.4, 27.4), 64.0],
	["deco_barrels", Vector2(5.8, 12.7), 40.0], ["deco_barrels", Vector2(10.0, 11.6), 38.0], ["deco_barrels", Vector2(21.8, 21.7), 38.0],
	["deco_cart", Vector2(14.9, 13.3), 44.0], ["deco_cart", Vector2(5.0, 26.0), 44.0],
	["deco_fence", Vector2(5.5, 29.9), 30.0], ["deco_fence", Vector2(5.2, 28.8), 30.0],
	["deco_mushrooms", Vector2(9.6, 29.5), 22.0], ["deco_mushrooms", Vector2(5.9, 30.6), 20.0],
	["deco_sign", Vector2(23.0, 19.3), 58.0],
	["deco_log", Vector2(12.2, 21.4), 44.0], ["deco_stump", Vector2(18.2, 24.0), 34.0],
]
const LILIES := [Vector2(-0.9, -0.2), Vector2(1.6, 0.4), Vector2(0.8, -0.9)]

const ZONE_NAMES := {"V": "Dorf Kieselgrund", "A": "Glimmerwald", "B": "Kristallhöhle", "Q": "Mottennest"}
const ZONE_TINT := {"V": Color(1.0, 0.98, 0.94), "A": Color(0.95, 1.0, 0.94), "B": Color(0.82, 0.88, 1.0), "Q": Color(0.72, 0.62, 0.86)}
const PARTY_ORDER := ["otter", "baer", "fleder", "eule"]

var active := true
var grid := PackedByteArray()
var player := {"pos": SPAWN, "face": 1, "moving": false, "trail": [], "lock": "", "t": 0.0}
var nodes: Array = []
var roamers: Array = []
var bosses: Array = []
var floats: Array = []

var _ground: Node2D
var _ysort: Node2D
var _overlay: Node2D
var _cam: Camera2D
var _modulate: CanvasModulate
var _ambient: CPUParticles2D
var _dust: CPUParticles2D
var _party_sprites: Array = []
var _pointer_down := false
var _zone := ""
var _step_t := 0.0
var _tink_t := 0.0
var _sway: ShaderMaterial
var _tex := {}

static func hashf(x: float, y: float, s: float = 0.0) -> float:
	var n := sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453
	return n - floor(n)

static func zone_of(x: int) -> String:
	if x < 22: return "V"
	if x < 52: return "A"
	if x < 74: return "B"
	return "Q"

func _ready() -> void:
	_tex = {"grass": load("res://assets/tex/grass.png"), "cave": load("res://assets/tex/cave.png"), "nest": load("res://assets/tex/nest.png")}
	if ResourceLoader.exists("res://assets/tex/cobble.png"):
		_tex.cobble = load("res://assets/tex/cobble.png")
	_sway = ShaderMaterial.new()
	_sway.shader = preload("res://shaders/sway.gdshader")
	_build_map()
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	_ground = Node2D.new()
	_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_ysort = Node2D.new()
	_ysort.y_sort_enabled = true
	add_child(_ysort)
	_overlay = Node2D.new()
	_overlay.z_index = 10
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_cam = Camera2D.new()
	_cam.zoom = Vector2(1.7, 1.7)
	_cam.limit_left = 0
	_cam.limit_right = int(MW * TS)
	_cam.limit_top = int((BAND0 - 2) * TS)
	_cam.limit_bottom = int((BAND1 + 3) * TS)
	_cam.position_smoothing_enabled = true
	_cam.position_smoothing_speed = 6.0
	add_child(_cam)
	_ambient = CPUParticles2D.new()
	_ambient.amount = 70
	_ambient.lifetime = 7.0
	_ambient.preprocess = 7.0
	_ambient.texture = UI.radial_tex()
	_ambient.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_ambient.emission_rect_extents = Vector2(620, 380)
	_ambient.gravity = Vector2(6, -6)
	_ambient.initial_velocity_min = 4.0
	_ambient.initial_velocity_max = 16.0
	_ambient.spread = 180.0
	_ambient.scale_amount_min = 0.02
	_ambient.scale_amount_max = 0.06
	_ambient.z_index = 9
	add_child(_ambient)
	_dust = CPUParticles2D.new()
	_dust.amount = 16
	_dust.lifetime = 0.6
	_dust.texture = UI.radial_tex()
	_dust.emitting = false
	_dust.direction = Vector2(0, -1)
	_dust.spread = 70.0
	_dust.gravity = Vector2(0, -20)
	_dust.initial_velocity_min = 10.0
	_dust.initial_velocity_max = 30.0
	_dust.scale_amount_min = 0.06
	_dust.scale_amount_max = 0.14
	var dg := Gradient.new()
	dg.set_color(0, Color(0.95, 0.9, 0.8, 0.5))
	dg.set_color(1, Color(0.95, 0.9, 0.8, 0))
	_dust.color_ramp = dg
	_dust.z_index = 1
	add_child(_dust)
	_place_obstacles()
	_place_entities()
	_make_party()
	_cam.position = player.pos * TS
	_cam.reset_smoothing()
	_update_zone(true)

# ------------------------------------------------------------- Karte
func _build_map() -> void:
	grid.resize(MW * MH)
	for y in MH:
		for x in MW:
			var o := 0
			if y < BAND0 or y > BAND1 or x == 0 or x == MW - 1:
				o = 1
			else:
				var thr: float = {"V": 0.97, "A": 0.80, "B": 0.78, "Q": 0.95}[zone_of(x)]
				if absi(y - 20) > 2 and hashf(x, y, 1) > thr:
					o = 1
			grid[y * MW + x] = o
	for y in range(BAND0, BAND1 + 1):
		grid[y * MW + GATEX] = 4 if (y >= 18 and y <= 22) else 1
	_sample_trails()
	# Lichtung: unregelmäßiger Rand; Häuser und Pfade halten sich den Platz frei.
	for y in range(BAND0, BAND1 + 1):
		for x in range(1, 25):
			var c := Vector2(x + 0.5, y + 0.5)
			var free := _trail_dist(c) < 0.9 or _near_house(c, 1.0)
			if x < 22:
				grid[y * MW + x] = 0 if (free or _in_clearing(c)) else 1
			elif free:
				grid[y * MW + x] = 0
	_clear(43, 14, 51, 26)
	_clear(75, 14, 86, 26)
	for y in range(BAND0, BAND1 + 1):
		for x in range(1, 22):
			if _in_pond(Vector2(x + 0.5, y + 0.5)):
				grid[y * MW + x] = 2
	grid[16 * MW + 10] = 3      # Brunnen
	for b in BUILDINGS:
		var w: float = b.w
		var p: Vector2 = b.pos
		for y in range(int(p.y - w * 0.6), int(ceil(p.y))):
			for x in range(int(p.x - w / 2.0), int(ceil(p.x + w / 2.0))):
				var c := Vector2(x + 0.5, y + 0.5)
				if absf(c.x - p.x) < w / 2.0 and c.y < p.y and c.y > p.y - w * 0.6:
					grid[y * MW + x] = 3
	for g in GIANTS:
		var gp: Vector2 = g[1]
		var cx := int(gp.x)
		var cy := int(gp.y - 0.4)
		if cy >= 0 and cy < MH:
			for dx in [-1, 0, 1]:
				if cx + dx > 0 and cx + dx < MW and absf(cx + dx + 0.5 - gp.x) < 1.1:
					grid[cy * MW + cx + dx] = 3

## Abgetastete Pfadpunkte (x, y, Radius) in Kacheln.
var _trail_pts: Array = []

func _sample_trails() -> void:
	_trail_pts.clear()
	for tr in TRAILS:
		var w: float = tr[0]
		var pts: Array = tr[1]
		for i in pts.size() - 1:
			var p0: Vector2 = pts[maxi(i - 1, 0)]
			var p1: Vector2 = pts[i]
			var p2: Vector2 = pts[i + 1]
			var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
			var n := maxi(4, int(p1.distance_to(p2) * 7.0))
			for k in n:
				var t := float(k) / n
				var q := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
				var r := w * 0.5 * (1.0 + 0.12 * sin(q.x * 1.7 + q.y * 0.9) + 0.07 * sin(q.y * 3.1 - q.x * 0.6))
				_trail_pts.append(Vector3(q.x, q.y, r))
		var last: Vector2 = pts[pts.size() - 1]
		_trail_pts.append(Vector3(last.x, last.y, w * 0.5))

## Abstand zum Pfadrand (negativ = auf dem Pfad).
func _trail_dist(p: Vector2) -> float:
	var best := 99.0
	for q in _trail_pts:
		best = minf(best, Vector2(q.x, q.y).distance_to(p) - q.z)
	best = minf(best, p.distance_to(PLAZA) - PLAZA_R)
	return best

func _in_clearing(p: Vector2) -> bool:
	var d := (p - Vector2(11.2, 20.4)) / Vector2(11.0, 11.6)
	var a := d.angle()
	var e := pow(pow(absf(d.x), 3.5) + pow(absf(d.y), 3.5), 1.0 / 3.5)
	return e < 1.0 + 0.07 * sin(a * 3.0 + 1.3) + 0.05 * sin(a * 7.0 + 0.4) - 0.06 * (hashf(int(p.x), int(p.y), 11) - 0.5)

func _near_house(p: Vector2, margin: float) -> bool:
	for b in BUILDINGS:
		var bp: Vector2 = b.pos
		var w: float = b.w
		if absf(p.x - bp.x) < w / 2.0 + margin and p.y < bp.y + margin and p.y > bp.y - w * 0.6 - margin:
			return true
	return false

static func door_of(b: Dictionary) -> Vector2:
	return b.pos + Vector2(0, 0.45)

## Weicher, unregelmäßiger Teich.
func _pond_r(a: float) -> float:
	return 1.0 + 0.1 * sin(a * 3.0 + 0.7) + 0.06 * sin(a * 5.0 + 2.1)

func _in_pond(p: Vector2) -> bool:
	var d := (p - POND) / POND_R
	return d.length() < _pond_r(d.angle()) * 0.95

func _pond_poly(scale: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48.0
		pts.append((POND + Vector2(cos(a), sin(a)) * POND_R * _pond_r(a) * scale) * TS)
	return pts

func _clear(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if grid[y * MW + x] == 1 and y >= BAND0 and y <= BAND1 and x > 0 and x < MW - 1 and x != GATEX:
				grid[y * MW + x] = 0

func _reachable(sx: int, sy: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(MW * MH)
	var stack := [Vector2i(sx, sy)]
	seen[sy * MW + sx] = 1
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + d
			if n.x < 0 or n.y < 0 or n.x >= MW or n.y >= MH:
				continue
			var i := n.y * MW + n.x
			if seen[i]:
				continue
			var t := grid[i]
			if t == 1 or t == 2 or t == 3:
				continue
			seen[i] = 1
			stack.append(n)
	return seen

func _place_entities() -> void:
	var seen := _reachable(int(SPAWN.x), int(SPAWN.y))
	var taken: Array = []
	var ok := func(x: int, y: int, d: float) -> bool:
		if grid[y * MW + x] != 0 or not seen[y * MW + x]:
			return false
		if Vector2(x, y).distance_to(SPAWN) < 7:
			return false
		for t in taken:
			if t.distance_to(Vector2(x, y)) < d:
				return false
		return true
	var pick := func(x0: int, x1: int, n: int, s: int, d: float) -> Array:
		var out := []
		for k in 4000:
			if out.size() >= n:
				break
			var x := x0 + int(hashf(k, s, 5) * (x1 - x0 + 1))
			var y := BAND0 + 1 + int(hashf(k, s, 9) * (BAND1 - BAND0 - 1))
			if ok.call(x, y, d):
				out.append(Vector2(x, y))
				taken.append(Vector2(x, y))
		return out
	var gi := 0
	var specs := [[23, 42, 6, 1, "eisen", "A"], [23, 42, 6, 2, "gem", "A"], [54, 72, 6, 3, "silber", "B"], [54, 72, 6, 4, "gem", "B"],
		[22, 27, 4, 7, "fichte", "A"], [23, 40, 5, 8, "eiche", "A"], [43, 50, 3, 9, "glut", "A"]]
	for sp in specs:
		for p in pick.call(sp[0], sp[1], sp[2], sp[3], 3.0):
			var n := {"pos": p + Vector2(0.5, 0.5), "kind": sp[4], "zone": sp[5], "cool": 0.0, "prog": 0.0}
			if Data.WOODS.has(n.kind):
				n.wood = n.kind
				n.kind = "tree"
				n.sprite = _sprite("tree_" + n.wood, n.pos, 120.0 if n.wood != "fichte" else 110.0, 52.0)
				n.col = Color.WHITE
				nodes.append(n)
				continue
			if n.kind == "gem":
				var types: Array = ["rubin", "topas", "smaragd"] if n.zone == "A" else ["saphir", "opal", "smaragd"]
				n.gt = types[gi % 3]
				gi += 1
			n.sprite = _sprite("prop_crystal" if n.kind == "gem" else "prop_ore", n.pos, 54.0, 46.0)
			if n.kind == "gem":
				n.col = Color.WHITE.lerp(Data.GEM_TYPES[n.gt].color, 0.65)
			elif n.kind == "silber":
				n.col = Color("#dfe9ff")
			else:
				n.col = Color.WHITE
			n.sprite.modulate = n.col
			nodes.append(n)
	var i := 0
	for p in pick.call(25, 42, 7, 5, 5.0):
		roamers.append(_make_roamer(p + Vector2(0.5, 0.5), "A", 3 + (i % 2)))
		i += 1
	i = 0
	for p in pick.call(55, 72, 7, 6, 5.0):
		roamers.append(_make_roamer(p + Vector2(0.5, 0.5), "B", 4 + (i % 2)))
		i += 1
	for b in [{"boss": "kaefer", "pos": Vector2(47.5, 20.5), "flag": "boss1", "tex": "enemy_beetle"},
			{"boss": "koenigin", "pos": Vector2(82.5, 20.5), "flag": "boss2", "tex": "enemy_moth_queen"}]:
		b.dead = Game.s.flags.get(b.flag, false)
		b.lock = false
		b.sprite = _sprite(b.tex, b.pos, 120.0, 110.0)
		b.sprite.flip_h = true
		b.sprite.visible = not b.dead
		bosses.append(b)

func _make_roamer(p: Vector2, zone: String, n: int) -> Dictionary:
	var r := {"pos": p, "home": p, "zone": zone, "n": n, "dead": false, "respawn": 0.0, "vel": Vector2.ZERO,
		"wt": 0.0, "chase": false, "sd": randf() * 9.0, "alert": 0.0}
	var holder := Node2D.new()
	holder.position = p * TS
	_ysort.add_child(holder)
	var sh := Sprite2D.new()
	sh.texture = UI.radial_tex()
	sh.modulate = Color(0, 0, 0, 0.25)
	sh.scale = Vector2(0.7, 0.25)
	holder.add_child(sh)
	r.node = holder
	r.wasps = []
	for k in n:
		var s := _sprite_raw("enemy_wasp", 30.0 if zone == "A" else 36.0)
		if zone == "B":
			s.modulate = Color(0.8, 0.75, 0.9)
		holder.add_child(s)
		r.wasps.append(s)
	return r

## Sprite am Fußpunkt (Kachel-Koordinaten) mit weichem Schatten.
func _sprite(tex_name: String, tile_pos: Vector2, height: float, shadow_w: float = 0.0) -> Sprite2D:
	var s := _sprite_raw(tex_name, height)
	s.position = tile_pos * TS
	if shadow_w > 0:
		_add_shadow(s, shadow_w)
	_ysort.add_child(s)
	return s

func _add_shadow(s: Sprite2D, w: float) -> void:
	var sh := Sprite2D.new()
	sh.texture = UI.radial_tex()
	sh.show_behind_parent = true
	sh.modulate = Color(0.1, 0.12, 0.05, 0.32)
	var ps := s.scale.x if s.scale.x != 0 else 1.0
	sh.scale = Vector2(w / 128.0, w * 0.32 / 128.0) / ps
	s.add_child(sh)

func _sprite_raw(tex_name: String, height: float) -> Sprite2D:
	var s := Sprite2D.new()
	var t := Data.tex(tex_name)
	s.texture = t
	s.centered = false
	if t:
		var sc := height / t.get_height()
		s.scale = Vector2(sc, sc)
		s.offset = Vector2(-t.get_width() / 2.0, -t.get_height())
	return s

func _place_obstacles() -> void:
	for y in range(BAND0 - 3, BAND1 + 4):
		for x in MW:
			if grid[y * MW + x] != 1:
				continue
			var z := zone_of(x)
			var v := hashf(x, y, 3)
			var base := Vector2(x + 0.5 + (v - 0.5) * 0.3, y + 0.95)
			match z:
				"V", "A":
					if z == "V":
						# Waldrand frei und unregelmäßig: verschoben, verschieden groß, manchmal ein dichter Busch
						base = Vector2(x + 0.5 + (hashf(x, y, 12) - 0.5) * 0.9, y + 0.6 + hashf(x, y, 13) * 0.6)
						if v < 0.18 and y >= BAND0 and Data.tex("deco_bush_c"):
							var bs := _sprite("deco_bush_c", base, 52.0 + v * 60.0, 44.0)
							bs.material = _sway
							if hashf(x, y, 14) < 0.5:
								bs.scale.x *= -1.0
							continue
					var s := _sprite("prop_tree", base, (64.0 + v * 56.0) if z == "V" else (74.0 + v * 26.0), 52.0)
					s.modulate = Color(1, 1, 1).lerp(Color("#b9dca8") if z == "A" else Color("#e8f4d8"), v * 0.7)
					s.material = _sway
					if hashf(x, y, 15) < 0.5:
						s.scale.x *= -1.0
				"B":
					_sprite("prop_rock", base, 42.0 + v * 14.0, 50.0)
				"Q":
					_sprite("prop_spike", base, 58.0 + v * 20.0, 40.0)
	for b in BUILDINGS:
		var t := Data.tex(b.tex)
		if b.has("ext") and t:
			_tall(t, b.pos + Vector2(0, 0.15), b.w * TS + 46.0, b.ext, b.w * TS + 30.0)
			continue
		var s := _sprite(b.tex, b.pos + Vector2(0, 0.15), b.get("hgt", 150.0))
		if t:
			var sc := minf(s.scale.x, (b.w * TS + 46.0) / t.get_width())
			s.scale = Vector2(sc, sc)
		_add_shadow(s, b.w * TS + 30.0)
	for g in GIANTS:
		var t := Data.tex(g[0])
		if t:
			_tall(t, g[1], g[2], 900.0, g[2] * 0.9)
	for d in DECO:
		if Data.tex(d[0]) == null:
			continue
		var s := _sprite(d[0], d[1], d[2], d[2] * 0.7)
		if d[0] in SWAYING:
			s.material = _sway
	_scatter_village()
	_place_foreground()

const SWAYING := ["deco_bush", "deco_bush_b", "deco_bush_c", "deco_fern", "deco_berry", "deco_grass", "deco_reeds", "deco_flowers"]

## Gebüsch, Farne, Gras und Pilze frei auf der Lichtung verteilt (nicht auf Pfaden, Häusern, Teich).
func _scatter_village() -> void:
	var kinds := [["deco_bush", 3.0, 34.0, 54.0], ["deco_bush_b", 3.0, 30.0, 46.0], ["deco_bush_c", 1.5, 44.0, 62.0],
		["deco_fern", 3.0, 30.0, 44.0], ["deco_berry", 1.0, 30.0, 40.0], ["deco_grass", 3.5, 22.0, 32.0],
		["deco_flowers", 2.0, 20.0, 28.0], ["deco_mushrooms", 0.8, 16.0, 22.0], ["deco_rockmoss", 0.8, 22.0, 30.0]]
	var avail := []
	var total := 0.0
	for k in kinds:
		if Data.tex(k[0]):
			avail.append(k)
			total += k[1]
	if avail.is_empty():
		return
	var placed := []
	for i in 420:
		var p := Vector2(0.6 + hashf(i, 1, 21) * 21.8, BAND0 + 0.6 + hashf(i, 2, 21) * (BAND1 - BAND0 - 0.4))
		var cell := grid[int(p.y) * MW + int(p.x)]
		var edge := cell == 1
		if cell == 2 or cell == 3 or _in_pond(p):
			continue
		if _trail_dist(p) < 0.35 or _near_house(p, 0.15) or p.distance_to(SPAWN) < 1.2:
			continue
		# am Waldrand dichter, mitten auf der Lichtung lockerer
		if not edge and hashf(i, 3, 21) < 0.55 and _trail_dist(p) > 1.5:
			continue
		var crowded := false
		for q in placed:
			if q.distance_to(p) < 0.75:
				crowded = true
				break
		if crowded:
			continue
		placed.append(p)
		var roll := hashf(i, 4, 21) * total
		var k: Array = avail[0]
		for kk in avail:
			roll -= kk[1]
			if roll <= 0.0:
				k = kk
				break
		var hgt: float = lerpf(k[2], k[3], hashf(i, 5, 21))
		var s := _sprite(k[0], p, hgt, hgt * 0.7)
		if hashf(i, 6, 21) < 0.5:
			s.scale.x *= -1.0
		var shade := 0.88 + hashf(i, 7, 21) * 0.14
		s.modulate = Color(shade, shade + 0.03, shade * 0.97)
		if k[0] in SWAYING:
			s.material = _sway
	# Schilf rund um den Teich
	if Data.tex("deco_reeds"):
		for a in [0.3, 1.1, 2.3, 2.9, 3.7, 4.4, 5.6]:
			var rp := POND + Vector2(cos(a), sin(a)) * POND_R * _pond_r(a) * 1.02
			var s := _sprite("deco_reeds", rp, 38.0 + hashf(int(a * 10), 1, 22) * 12.0, 24.0)
			s.material = _sway

## Hoher Stamm: unten das Bild, darüber wächst die oberste Bildzeile weiter nach oben und verblasst.
var _trunks: Array = []

func _tall(t: Texture2D, foot: Vector2, w: float, ext: float, shadow_w: float) -> void:
	var tr := TallTrunk.new()
	tr.tex = t
	tr.w = w
	tr.ext = ext
	tr.position = foot * TS
	var sh := Sprite2D.new()
	sh.texture = UI.radial_tex()
	sh.show_behind_parent = true
	sh.modulate = Color(0.1, 0.12, 0.05, 0.32)
	sh.scale = Vector2(shadow_w / 128.0, shadow_w * 0.32 / 128.0)
	tr.add_child(sh)
	_ysort.add_child(tr)
	_trunks.append(tr)

## Steht die Figur hinter einem hohen Stamm, wird er durchscheinend.
func _update_trunks(dt: float) -> void:
	var pp: Vector2 = player.pos * TS
	for tr in _trunks:
		var top: float = tr.position.y - tr.w * tr.tex.get_height() / tr.tex.get_width() - tr.ext * 0.5
		var behind: bool = absf(pp.x - tr.position.x) < tr.w * 0.42 and pp.y < tr.position.y - 8.0 and pp.y > top
		var target := 0.38 if behind else 1.0
		if absf(tr.fade - target) > 0.01:
			tr.fade = move_toward(tr.fade, target, dt * 3.0)
			tr.queue_redraw()

class TallTrunk extends Node2D:
	var tex: Texture2D
	var w := 100.0
	var ext := 0.0
	var fade := 1.0

	func _draw() -> void:
		var h := w * tex.get_height() / tex.get_width()
		var col := Color(1, 1, 1, fade)
		draw_texture_rect(tex, Rect2(-w / 2.0, -h, w, h), false, col)
		if ext <= 0.0:
			return
		var v1 := 4.0 / tex.get_height()
		var v0 := 1.0 / tex.get_height()
		var dark := Color(0.82, 0.86, 0.8, fade)
		var gone := Color(0.7, 0.76, 0.7, 0.0)
		var mid := -h - ext * 0.5
		# unterer Teil deckend (leicht dunkler: Schatten der Krone), oberer verblasst
		draw_polygon(PackedVector2Array([Vector2(-w / 2.0, mid), Vector2(w / 2.0, mid), Vector2(w / 2.0, -h + 1.0), Vector2(-w / 2.0, -h + 1.0)]),
			PackedColorArray([dark, dark, col, col]), PackedVector2Array([Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)]), tex)
		draw_polygon(PackedVector2Array([Vector2(-w / 2.0, -h - ext), Vector2(w / 2.0, -h - ext), Vector2(w / 2.0, mid), Vector2(-w / 2.0, mid)]),
			PackedColorArray([gone, gone, dark, dark]), PackedVector2Array([Vector2(0, v0), Vector2(1, v0), Vector2(1, v0), Vector2(0, v0)]), tex)

## Vordergrund: Hier und da hängt ein einzelnes riesiges Blatt von den Bildrändern herein, als wäre es
## direkt vor der Kamera. Leicht unscharf und groß, dadurch wirkt die Welt darunter winzig. Die Blätter
## gleiten schneller vorbei als der Boden (Parallax): oben/unten seitwärts, links/rechts auf und ab, und
## pendeln sacht am Stiel. Nur im Grünen (Dorf und Wald), in der Höhle blenden sie aus.
var _fg: Node2D
var _fg_items: Array = []
const FG_K := 1.5           # Blätter bewegen sich 1,5-mal so schnell wie der Boden
const FG_P := 520.0         # Abstand der Blattplätze entlang des Rands (Bildschirm-Pixel)
const FG_LEAVES := ["fg_leaf_oak", "fg_leaf_maple", "fg_leaf_beech", "fg_leaf_ivy", "fg_leaf_birch"]

func _place_foreground() -> void:
	_fg = Node2D.new()
	_fg.z_index = 30
	add_child(_fg)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fg_leaf.gdshader")
	var vs := get_viewport_rect().size
	var k := 0
	# Rand: 0 oben, 1 unten, 2 links, 3 rechts
	for edge in 4:
		var length := vs.x if edge < 2 else vs.y
		var n := int(ceil((length + 2.0 * FG_P) / FG_P)) + 1
		for i in n:
			k += 1
			if hashf(k, 9, 8) < 0.35:      # Lücken: nicht an jedem Platz ein Blatt
				continue
			var t := Data.tex(FG_LEAVES[int(hashf(k, 1, 8) * FG_LEAVES.size()) % FG_LEAVES.size()])
			if t == null:
				continue
			var s := Sprite2D.new()
			s.texture = t
			var h := 380.0 + hashf(k, 2, 8) * 220.0           # Blattlänge in Bildschirm-Pixeln (Basis 1280x720)
			var sc := h / t.get_height()
			var flip := -1.0 if hashf(k, 3, 8) < 0.5 else 1.0
			var shade := 0.72 + hashf(k, 5, 8) * 0.18
			s.modulate = Color(shade, shade, shade * 0.95)
			s.material = mat
			_fg.add_child(s)
			# Stiel liegt außerhalb des Bilds; das Blatt ragt reach Pixel herein
			var reach := 110.0 + hashf(k, 7, 8) * 110.0
			_fg_items.append({"node": s, "edge": edge, "slot": i * FG_P + hashf(k, 6, 8) * FG_P * 0.5,
				"span": n * FG_P, "depth": reach - h * 0.5, "sc": Vector2(sc * flip, sc),
				"rot": [0.0, PI, -PI * 0.5, PI * 0.5][edge] + (hashf(k, 4, 8) - 0.5) * 1.1, "ph": hashf(k, 8, 8) * TAU})

func _update_foreground() -> void:
	if _fg == null:
		return
	var vs := get_viewport_rect().size
	var zoom := _cam.zoom.x
	var center := _cam.get_screen_center_position()
	var scroll := center * zoom * FG_K
	var a := clampf((GATEX - 1.0 - player.pos.x) / 3.0, 0.0, 1.0) * clampf(player.t * 2.0 - 0.4, 0.0, 1.0)
	_fg.modulate.a = a
	_fg.visible = a > 0.0
	if not _fg.visible:
		return
	var t: float = player.t
	for it in _fg_items:
		var along: float = fposmod(it.slot - (scroll.x if it.edge < 2 else scroll.y), it.span) - FG_P
		# Das Blatt pendelt um seinen Stiel (außerhalb des Bilds)
		var rot: float = it.rot + sin(t * 0.6 + it.ph) * 0.05 + sin(t * 1.7 + it.ph * 2.0) * 0.015
		var stem: Vector2
		match it.edge:
			0: stem = Vector2(along, it.depth - it.sc.y * it.node.texture.get_height() * 0.5)
			1: stem = Vector2(along, vs.y - it.depth + it.sc.y * it.node.texture.get_height() * 0.5)
			2: stem = Vector2(it.depth - it.sc.y * it.node.texture.get_height() * 0.5, along)
			_: stem = Vector2(vs.x - it.depth + it.sc.y * it.node.texture.get_height() * 0.5, along)
		var half: float = it.sc.y * it.node.texture.get_height() * 0.5
		var sp := stem + Vector2(0, half).rotated(rot)
		it.node.rotation = rot
		it.node.position = center + (sp - vs / 2.0) / zoom
		it.node.scale = it.sc / zoom

## In der Welt läuft nur die Anführerin; die Gefährten stehen als Figuren im Dorf (npcs.gd).
func _make_party() -> void:
	for id in PARTY_ORDER.slice(0, 1):
		var def := Data.hero_def(id)
		var s := _sprite(def.tex, player.pos, 58.0 if id != "baer" else 64.0, 34.0)
		_party_sprites.append(s)

# ------------------------------------------------------------- Kollision
func _solid_at(x: float, y: float) -> bool:
	var tx := floori(x)
	var ty := floori(y)
	if tx < 0 or ty < 0 or tx >= MW or ty >= MH:
		return true
	var t := grid[ty * MW + tx]
	if t == 1 or t == 2 or t == 3:
		return true
	if t == 4:
		return not Game.s.flags.get("boss1", false)
	return false

func _blocked(x: float, y: float, r: float) -> bool:
	return _solid_at(x - r, y - r) or _solid_at(x + r, y - r) or _solid_at(x - r, y + r) or _solid_at(x + r, y + r)

func _node_blocked(x: float, y: float) -> bool:
	for n in nodes:
		if absf(n.pos.x - x) < 0.6 and absf(n.pos.y - y) < 0.6:
			return true
	return false

# ------------------------------------------------------------- Eingabe & Update
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_pointer_down = e.pressed and active

func release_pointer() -> void:
	_pointer_down = false

func screen_pos(world_px: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world_px

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	player.t += dt
	if active:
		_update(dt)
	else:
		player.moving = false
	_sync_sprites(dt)
	var look := Vector2(player.face * 40.0, 0) if player.moving else Vector2.ZERO
	_cam.position = player.pos * TS + look
	_ambient.position = _cam.get_screen_center_position()
	_update_foreground()
	_update_trunks(dt)
	_overlay.queue_redraw()
	_update_zone(false)
	# Summen naher Wespen
	var nearest := 99.0
	for r in roamers:
		if not r.dead:
			nearest = minf(nearest, player.pos.distance_to(r.pos))
	if active and nearest < 7.0:
		Sfx.loop("buzz_loop", lerpf(-12.0, -38.0, nearest / 7.0), 1.0)
	else:
		Sfx.stop_loop("buzz_loop")

func _update_zone(force: bool) -> void:
	var z := zone_of(floori(player.pos.x))
	if z == _zone and not force:
		return
	_zone = z
	var tw := create_tween()
	tw.tween_property(_modulate, "color", ZONE_TINT[z], 0.0 if force else 1.2)
	var g := Gradient.new()
	match z:
		"B":
			g.set_color(0, Color(0.8, 0.9, 1.0, 0.0))
			g.add_point(0.3, Color(0.85, 0.92, 1.0, 0.5))
			g.set_color(1, Color(0.8, 0.9, 1.0, 0.0))
		"Q":
			g.set_color(0, Color(0.7, 0.2, 1.0, 0.0))
			g.add_point(0.3, Color(0.8, 0.4, 1.0, 0.8))
			g.set_color(1, Color(0.7, 0.2, 1.0, 0.0))
		_:
			g.set_color(0, Color(1, 1, 0.8, 0.0))
			g.add_point(0.3, Color(1, 1, 0.85, 0.7))
			g.set_color(1, Color(1, 1, 0.8, 0.0))
	_ambient.color_ramp = g
	if not force:
		zone_entered.emit(ZONE_NAMES[z])

func _update(dt: float) -> void:
	_move_player(dt)
	var p: Vector2 = player.pos
	for b in BUILDINGS + SPOTS:
		var d := p.distance_to(door_of(b))
		if player.lock == b.kind:
			if d > 1.6:
				player.lock = ""
			continue
		if d < 0.7:
			player.lock = b.kind
			_pointer_down = false
			Sfx.play("whoosh", 1.2, -6.0)
			building_entered.emit(b.kind)
			return
	var near = null
	for n in nodes:
		n.cool = maxf(0.0, n.cool - dt)
		var c: Color = n.col
		n.sprite.modulate = Color(c, 0.4) if n.cool > 0 else c
		if p.distance_to(n.pos) < 1.2 and n.cool <= 0:
			near = n
		else:
			n.prog = 0.0
			n.sprite.rotation = 0.0
	if near != null:
		near.prog += dt
		near.sprite.rotation = sin(player.t * 50.0) * 0.04 * near.prog
		_tink_t -= dt
		if _tink_t <= 0:
			_tink_t = 0.22
			Sfx.play("tink", 0.9 + near.prog * 0.4, -6.0)
			_burst(near.pos * TS + Vector2(0, -20), near.col, 6, 120.0, 300.0)
		if near.prog >= 0.45:
			_enter_node(near)
	for r in roamers:
		_update_roamer(r, dt)
	for b in bosses:
		if b.dead:
			continue
		var d := p.distance_to(b.pos)
		if b.lock:
			if d > 3.5:
				b.lock = false
			continue
		if d < 2.4:
			b.lock = true
			_pointer_down = false
			boss_approached.emit(b)
			return
	for f in floats:
		f.age += dt
	floats = floats.filter(func(f): return f.age < 1.4)

func _move_player(dt: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): dir.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): dir.y += 1
	if dir == Vector2.ZERO and _pointer_down:
		var tp := get_global_mouse_position() / TS
		var d: float = tp.distance_to(player.pos)
		if d > 0.25:
			dir = (tp - player.pos) / d
	elif dir != Vector2.ZERO:
		dir = dir.normalized()
	var sp := 3.6
	var p: Vector2 = player.pos
	var nx := p.x + dir.x * sp * dt
	var ny := p.y + dir.y * sp * dt
	if not _blocked(nx, p.y, 0.3) and not _node_blocked(nx, p.y):
		p.x = nx
	if not _blocked(p.x, ny, 0.3) and not _node_blocked(p.x, ny):
		p.y = ny
	var moved: bool = p.distance_to(player.pos) > 0.001
	player.pos = p
	player.moving = moved
	if dir.x != 0:
		player.face = 1 if dir.x > 0 else -1
	if moved:
		_step_t -= dt
		if _step_t <= 0:
			_step_t = 0.28
			Sfx.play("step", 1.0, -10.0, 0.15)
	var trail: Array = player.trail
	if trail.is_empty() or trail[0].distance_to(p) > 0.04:
		trail.push_front(p)
		if trail.size() > 160:
			trail.pop_back()

func _update_roamer(r: Dictionary, dt: float) -> void:
	if r.dead:
		r.respawn -= dt
		if r.respawn <= 0:
			r.dead = false
			r.pos = r.home
		return
	r.alert = maxf(0.0, r.alert - dt)
	var d: float = player.pos.distance_to(r.pos)
	var dir := Vector2.ZERO
	var sp := 0.0
	if d < 3.4:
		if not r.chase:
			r.alert = 0.6
			Sfx.play("alert", 1.0, -4.0)
		r.chase = true
		dir = (player.pos - r.pos) / maxf(d, 0.001)
		sp = 1.7
	else:
		r.chase = false
		r.wt -= dt
		if r.wt <= 0:
			r.wt = 1.0 + randf() * 2.0
			var a := randf() * TAU
			r.vel = Vector2(cos(a), sin(a))
			if r.pos.distance_to(r.home) > 3.0:
				r.vel = (r.home - r.pos).normalized()
		dir = r.vel
		sp = 0.5
	var rp: Vector2 = r.pos
	var nx := rp.x + dir.x * sp * dt
	var ny := rp.y + dir.y * sp * dt
	if not _blocked(nx, rp.y, 0.25):
		rp.x = nx
	if not _blocked(rp.x, ny, 0.25):
		rp.y = ny
	r.pos = rp
	if d < 0.85:
		_pointer_down = false
		Sfx.stop_loop("buzz_loop")
		fight_requested.emit(Data.roam_encounter(r.zone, r.n), r)

func roamer_result(r: Dictionary, won: bool) -> void:
	if won:
		r.dead = true
		r.respawn = 100.0
	else:
		r.pos = r.home

func boss_defeated(b: Dictionary) -> void:
	b.dead = true
	Game.s.flags[b.flag] = true
	Game.save()
	_ground.queue_redraw()

func step_back_from(b: Dictionary) -> void:
	var p: Vector2 = player.pos
	p.x -= signf(b.pos.x - p.x) * 1.4
	player.pos = p

func respawn_player() -> void:
	player.pos = SPAWN
	player.trail.clear()
	_cam.position = player.pos * TS
	_cam.reset_smoothing()

## Stehen geblieben an Vorkommen oder Baum: Minispiel öffnen. Danach ruht der Ort eine Weile.
func _enter_node(n: Dictionary) -> void:
	n.cool = 60.0
	n.prog = 0.0
	n.sprite.rotation = 0.0
	_pointer_down = false
	node_entered.emit(n)

## Steinarten, die in einem Vorkommen stecken können.
static func node_types(n: Dictionary) -> Array:
	if n.kind == "gem":
		return [n.gt]
	return ["rubin", "topas", "smaragd"] if n.zone == "A" else ["saphir", "opal", "smaragd"]

func _collect(n: Dictionary) -> void:
	n.cool = 50.0
	n.prog = 0.0
	n.sprite.rotation = 0.0
	var wp: Vector2 = n.pos * TS + Vector2(0, -30)
	_burst(wp, n.col, 28, 260.0, 200.0)
	Sfx.play("collect")
	if n.kind == "gem":
		var grade := (1 + randi() % 2) if n.zone == "A" else (2 + randi() % 2)
		Game.add_stone(n.gt, grade)
		var nm: String = Data.GEM_TYPES[n.gt].name
		collected.emit("Roh-%s %s" % [nm, Data.stars(grade)], Data.GEM_TYPES[n.gt].color, wp)
	else:
		Game.s.mats[n.kind] += 2
		collected.emit("+2 " + Data.METALS[n.kind].name, Color("#c9d3de"), wp)
	Game.save()

func _burst(p: Vector2, col: Color, amount: int, speed: float, gravity: float) -> void:
	var cp := CPUParticles2D.new()
	cp.amount = amount
	cp.lifetime = 0.7
	cp.one_shot = true
	cp.explosiveness = 1.0
	cp.texture = UI.radial_tex()
	cp.scale_amount_min = 0.04
	cp.scale_amount_max = 0.12
	cp.direction = Vector2(0, -1)
	cp.spread = 80.0
	cp.initial_velocity_min = speed * 0.4
	cp.initial_velocity_max = speed
	cp.gravity = Vector2(0, gravity)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(col, 0))
	cp.color_ramp = g
	cp.position = p
	cp.z_index = 11
	add_child(cp)
	cp.emitting = true
	cp.finished.connect(cp.queue_free)

# ------------------------------------------------------------- Darstellung
## Punkt auf dem Pfad hinter dem Spieler, genau dist Kacheln entfernt (stufenlos interpoliert).
func _trail_point(dist: float) -> Vector2:
	var trail: Array = player.trail
	var prev: Vector2 = player.pos
	var left := dist
	for q in trail:
		var seg := prev.distance_to(q)
		if seg >= left and seg > 0.0:
			return prev.lerp(q, left / seg)
		left -= seg
		prev = q
	return prev

var _follow_pos: Array = []

func _sync_sprites(dt: float) -> void:
	if _follow_pos.size() != _party_sprites.size():
		_follow_pos.clear()
		for i in _party_sprites.size():
			_follow_pos.append(player.pos)
	for i in _party_sprites.size():
		var pt: Vector2 = player.pos
		if i > 0:
			# Fester Abstand entlang des Weges, dazu leichtes Nachgleiten gegen Restzittern.
			var target := _trail_point(i * 0.85)
			pt = _follow_pos[i].lerp(target, 1.0 - exp(-dt * 18.0))
			if pt.distance_to(target) > 3.0:
				pt = target
		_follow_pos[i] = pt
		var s: Sprite2D = _party_sprites[i]
		var ph: float = player.t * 11.0 + i * 1.3
		var hop := absf(sin(ph)) if player.moving else 0.0
		s.position = pt * TS + Vector2(0, 8)
		var base := (58.0 if i != 1 else 64.0) / s.texture.get_height()
		var sq := (0.06 * cos(ph * 2.0)) if player.moving else 0.02 * sin(player.t * 2.5 + i)
		s.scale = Vector2(base * (1.0 + sq), base * (1.0 - sq))
		s.offset.y = -s.texture.get_height() - hop * 7.0 / base
		s.rotation = (sin(ph) * 0.06) if player.moving else 0.0
		s.flip_h = player.face < 0
	_dust.position = player.pos * TS + Vector2(0, 8)
	_dust.emitting = player.moving
	for r in roamers:
		r.node.visible = not r.dead
		r.node.position = r.pos * TS
		var speed := 2.4 if r.chase else 0.8
		for k in r.wasps.size():
			var a: float = k / float(r.n) * TAU + player.t * speed + r.sd
			var w: Sprite2D = r.wasps[k]
			w.position = Vector2(cos(a) * 22.0, sin(a) * 12.0 + sin(player.t * 9.0 + k) * 3.0 - 18.0)
			w.flip_h = cos(a + 1.57) < 0
	for b in bosses:
		b.sprite.visible = not b.dead
		if not b.dead:
			var t: Texture2D = b.sprite.texture
			b.sprite.offset.y = -t.get_height() + sin(player.t * 2.0) * 10.0
			var br := 1.0 + 0.04 * sin(player.t * 1.6)
			var bs: float = 120.0 / t.get_height()
			b.sprite.scale = Vector2(bs * br, bs / br)

func _draw_ground() -> void:
	var c := _ground
	var y0 := (BAND0 - 3) * TS
	var y1 := (BAND1 + 4) * TS
	var zones := [[0, 52, "grass", Color(1, 1, 1)], [52, 74, "cave", Color(1, 1, 1)], [74, MW, "nest", Color(1, 1, 1)]]
	for z in zones:
		var r := Rect2(z[0] * TS, y0, (z[1] - z[0]) * TS, y1 - y0)
		c.draw_texture_rect_region(_tex[z[2]], r, r, z[3])
	# Wald etwas satter
	c.draw_rect(Rect2(22 * TS, y0, 30 * TS, y1 - y0), Color(0.3, 0.5, 0.2, 0.08))
	# weiche Zonenübergänge
	for bx in [52, 74]:
		for k in 12:
			var a := 0.5 * (1.0 - k / 12.0)
			c.draw_rect(Rect2(bx * TS - 6 * (k + 1), y0, 6, y1 - y0), Color(0.2, 0.2, 0.25, a * 0.35))
			c.draw_rect(Rect2(bx * TS + 6 * k, y0, 6, y1 - y0), Color(0.1, 0.1, 0.15, a * 0.35))
	_draw_village(c)
	for x in range(22, 86):
		var yy := 20.0 + sin(x * 0.35) * 0.9
		var col := Color(0.85, 0.78, 0.6, 0.35) if x < 52 else (Color(0.75, 0.8, 0.9, 0.3) if x < 74 else Color(0.5, 0.25, 0.6, 0.3))
		_soft_blob(c, Vector2(x + 0.5, yy + 0.5) * TS, 34.0, col)
	for i in 30:
		var p := Vector2(hashf(i, 1, 2), hashf(i, 2, 3)) * Vector2(MW * TS, (BAND1 - BAND0) * TS) + Vector2(0, BAND0 * TS)
		var zx := zone_of(int(p.x / TS))
		if zx == "V" or zx == "A":
			c.draw_circle(p, 3, Color(1, 1, 1, 0.5))
			c.draw_circle(p + Vector2(5, 2), 2.5, Color(1, 0.9, 0.5, 0.6))

## Dorfboden: Trampelpfade aus Erde, kleiner Platz am Brunnen, Lichtflecken und Kronenschatten, Teich mit Steg.
func _draw_village(c: CanvasItem) -> void:
	# Kronenschatten der Riesenbäume und Lichtflecken, die durchs Laub fallen
	for g in GIANTS:
		_soft_blob(c, (g[1] + Vector2(0, -0.5)) * TS, 150.0, Color(0.16, 0.26, 0.1, 0.16))
	for i in 26:
		var p := Vector2(1.0 + hashf(i, 1, 31) * 21.0, BAND0 + 1.0 + hashf(i, 2, 31) * 22.0)
		if hashf(i, 3, 31) < 0.5:
			_soft_blob(c, p * TS, 70.0 + hashf(i, 4, 31) * 90.0, Color(0.2, 0.3, 0.12, 0.08))
		else:
			_soft_blob(c, p * TS, 40.0 + hashf(i, 4, 31) * 50.0, Color(1.0, 0.95, 0.7, 0.12))
	# Pfade: ausgetretener Rand, Erde, heller Mittelstreifen
	var plaza_pts := []
	for i in 30:
		var a := TAU * i / 30.0
		var q := PLAZA + Vector2(cos(a), sin(a)) * PLAZA_R * 0.55 * (1.0 + 0.1 * sin(a * 3.0))
		plaza_pts.append(Vector3(q.x, q.y, PLAZA_R * 0.5))
	var all: Array = _trail_pts + plaza_pts
	for q in all:
		c.draw_circle(Vector2(q.x, q.y) * TS, q.z * TS + 5.0, Color("#cfcb98"))
	for q in all:
		c.draw_circle(Vector2(q.x, q.y) * TS, q.z * TS, Color("#ddd0a8"))
	for q in all:
		c.draw_circle(Vector2(q.x, q.y) * TS + Vector2(0, -1), q.z * TS * 0.45, Color("#e4d9b8"))
	# Kiesel
	for i in range(0, all.size(), 3):
		var q: Vector3 = all[i]
		var h := hashf(i, 1, 32)
		var ang := hashf(i, 2, 32) * TAU
		var pp := Vector2(q.x, q.y) * TS + Vector2(cos(ang), sin(ang)) * q.z * TS * (0.3 + h * 0.6)
		if h < 0.35:
			c.draw_circle(pp, 2.0 + h * 5.0, Color("#b9a47c"))
			c.draw_circle(pp + Vector2(-0.8, -0.8), 1.0 + h * 3.0, Color("#d8c8a4"))
	# Teich
	c.draw_colored_polygon(_pond_poly(1.12), Color(0.36, 0.5, 0.3, 0.55))
	c.draw_colored_polygon(_pond_poly(1.0), Color("#5f9db5"))
	c.draw_colored_polygon(_pond_poly(0.86), Color("#79b6c9"))
	c.draw_colored_polygon(_pond_poly(0.6), Color("#93c9d8"))
	# Steg
	var j := Rect2((POND.x - 0.45) * TS, (POND.y + 0.6) * TS, 0.9 * TS, 1.9 * TS)
	c.draw_rect(Rect2(j.position + Vector2(3, 5), j.size), Color(0.1, 0.15, 0.2, 0.3))
	c.draw_rect(j, Color("#a77b4f"))
	for k in 7:
		var yy := j.position.y + k * j.size.y / 7.0
		c.draw_line(Vector2(j.position.x, yy), Vector2(j.end.x, yy), Color("#6e4c2e"), 2.0)
	for pp in [j.position, Vector2(j.end.x - 6, j.position.y)]:
		c.draw_rect(Rect2(pp + Vector2(0, -8), Vector2(6, 10)), Color("#5a3d24"))
	var lily: Texture2D = Data.tex("deco_lily")
	if lily:
		for lp in LILIES:
			var w := 46.0
			var h := w * lily.get_height() / lily.get_width()
			c.draw_texture_rect(lily, Rect2((POND + lp) * TS - Vector2(w, h) / 2.0, Vector2(w, h)), false)

func _wobbly_rect(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := maxi(2, int(a.distance_to(b) / 22.0))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			var nrm := (b - a).orthogonal().normalized()
			p += nrm * (sin(p.x * 0.09 + p.y * 0.05) * 3.5 + sin(p.x * 0.031 - p.y * 0.07) * 2.5)
			pts.append(p)
	return pts

func _soft_blob(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	c.draw_texture_rect(UI.radial_tex(), Rect2(p - Vector2(r, r) * 1.3, Vector2(r, r) * 2.6), false, col)

func _draw_overlay() -> void:
	var c := _overlay
	var f := UI.font_head()
	var t: float = player.t
	# Teich-Wellen
	var pc := POND * TS
	for k in 3:
		var ph := fmod(t * 0.4 + k / 3.0, 1.0)
		c.draw_arc(pc + Vector2(sin(k * 2.0) * 40, cos(k * 3.0) * 30), 8 + ph * 40, 0, TAU, 32, Color(1, 1, 1, 0.4 * (1 - ph)), 2.0, true)
	# Tor (magische Barriere)
	if not Game.s.flags.get("boss1", false):
		for y in range(18, 23):
			var r := Rect2(GATEX * TS, y * TS, TS, TS)
			c.draw_rect(r, Color(0.85, 0.75, 1.0, 0.35 + 0.15 * sin(t * 3 + y)))
		for k in 6:
			var yy := 18 * TS + fmod(t * 40.0 + k * 40.0, 5 * TS)
			c.draw_line(Vector2(GATEX * TS + 4, yy), Vector2(GATEX * TS + TS - 4, yy), Color(1, 1, 1, 0.6), 2.0)
	# Gebäudenamen + Türhinweis
	for b in BUILDINGS:
		var door := door_of(b)
		var near_d: float = player.pos.distance_to(door)
		if near_d < 4.5:
			var p: Vector2 = b.pos * TS - Vector2(0, minf(b.get("hgt", 150.0), 190.0) + 6.0)
			var a := clampf((4.5 - near_d) / 1.5, 0.0, 1.0)
			_outlined_text(c, f, p, b.name, 18, Color(UI.INK, a), Color(1, 1, 1, 0.85 * a))
		if near_d < 3.0:
			var bob := sin(t * 5.0) * 4.0
			_outlined_text(c, f, door * TS + Vector2(0, -26 + bob), "▼", 22, UI.GOLD, Color(0.2, 0.15, 0.05, 0.8))
	for b in SPOTS:
		var door := door_of(b)
		if player.pos.distance_to(door) < 3.0:
			var bob := sin(t * 5.0) * 4.0
			_outlined_text(c, f, door * TS + Vector2(0, -50), b.name, 16, UI.INK, Color(1, 1, 1, 0.85))
			_outlined_text(c, f, door * TS + Vector2(0, -26 + bob), "▼", 22, UI.GOLD, Color(0.2, 0.15, 0.05, 0.8))
	# Abbau-Fortschritt
	for n in nodes:
		if n.prog > 0:
			var cp: Vector2 = n.pos * TS + Vector2(0, -74)
			c.draw_circle(cp, 15, Color(0, 0, 0, 0.35))
			c.draw_arc(cp, 12, -PI / 2, -PI / 2 + TAU * minf(1.0, n.prog / 0.9), 32, UI.GOLD, 5.0, true)
		elif n.cool <= 0 and player.pos.distance_to(n.pos) < 4.0:
			var sp: Vector2 = n.pos * TS + Vector2(8, -40)
			var tw := 0.5 + 0.5 * sin(t * 4.0 + n.pos.x)
			c.draw_texture_rect(UI.radial_tex(), Rect2(sp - Vector2(10, 10), Vector2(20, 20)), false, Color(1, 1, 1, tw * 0.8))
	for r in roamers:
		if not r.dead and r.chase:
			var s: float = 1.0 + r.alert * 1.2
			_outlined_text(c, f, r.pos * TS + Vector2(0, -60), "!", int(30 * s), UI.EVIL, Color(1, 1, 1, 0.95))
	for b in bosses:
		if not b.dead:
			var cp: Vector2 = b.pos * TS + Vector2(0, -50)
			var pulse := 0.5 + 0.5 * sin(t * 2.0)
			c.draw_texture_rect(UI.radial_tex(), Rect2(cp - Vector2(150, 110), Vector2(300, 220)), false, Color(0.69, 0.15, 1, 0.18 + 0.12 * pulse))
	for fl in floats:
		var a := clampf(1.0 - fl.age / 1.4, 0, 1)
		_outlined_text(c, f, fl.pos * TS + Vector2(0, -60 - fl.age * 28.0), fl.text, 17, Color(1, 1, 1, a), Color(0.12, 0.16, 0.2, 0.7 * a))

static func _outlined_text(c: CanvasItem, f: Font, center: Vector2, text: String, fs: int, col: Color, outline: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := center - Vector2(w / 2.0, 0)
	c.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, outline)
	c.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
