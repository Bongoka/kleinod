class_name World
extends Node2D
## Die Oberwelt: Dorf, Wald, Höhle, Nest. Party laufen lassen, Erz und Kristalle abbauen,
## Wespenschwärme und Bosse lösen Kämpfe aus. (Port aus map.js + Welt-Teil von main.js)

signal building_entered(kind: String)
signal fight_requested(enc: Dictionary, roamer: Dictionary)
signal boss_approached(boss: Dictionary)
signal toast(text: String)

const MW := 88
const MH := 40
const TS := 44.0
const BAND0 := 8
const BAND1 := 32
const GATEX := 52
const SPAWN := Vector2(9.5, 17.5)
const BUILDINGS := [
	{"x": 3, "y": 10, "w": 3, "h": 3, "kind": "forge", "name": "Schmiede", "tex": "bld_forge", "door": Vector2i(4, 13)},
	{"x": 8, "y": 10, "w": 3, "h": 3, "kind": "grind", "name": "Schleiferei", "tex": "bld_grind", "door": Vector2i(9, 13)},
	{"x": 13, "y": 10, "w": 3, "h": 3, "kind": "home", "name": "Heim", "tex": "bld_home", "door": Vector2i(14, 13)},
]
const GROUND := {"V": [Color("#bcd9a6"), Color("#b4d39e")], "A": [Color("#a9cf98"), Color("#a1c890")],
	"B": [Color("#a4aebb"), Color("#9ba6b4")], "Q": [Color("#2d2438"), Color("#281f33")]}
const PARTY_ORDER := ["otter", "baer", "fleder", "eule"]

var active := true          # false, solange ein Fenster offen ist
var grid := PackedByteArray()  # 0 frei, 1 Hindernis, 2 Wasser, 3 Gebäude, 4 Tor
var player := {"pos": SPAWN, "face": 1, "moving": false, "trail": [], "lock": "", "t": 0.0}
var nodes: Array = []
var roamers: Array = []
var bosses: Array = []
var floats: Array = []

var _ground: Node2D
var _ysort: Node2D
var _overlay: Node2D
var _cam: Camera2D
var _party_sprites: Array = []
var _pointer_down := false

static func hashf(x: float, y: float, s: float = 0.0) -> float:
	var n := sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453
	return n - floor(n)

static func zone_of(x: int) -> String:
	if x < 22: return "V"
	if x < 52: return "A"
	if x < 74: return "B"
	return "Q"

func _ready() -> void:
	_build_map()
	_ground = Node2D.new()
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
	_cam.limit_left = 0
	_cam.limit_right = int(MW * TS)
	_cam.limit_top = int((BAND0 - 2) * TS)
	_cam.limit_bottom = int((BAND1 + 3) * TS)
	_cam.position_smoothing_enabled = true
	_cam.position_smoothing_speed = 8.0
	add_child(_cam)
	_place_obstacles()
	_place_entities()
	_make_party()
	_cam.position = player.pos * TS
	_cam.reset_smoothing()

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
	_clear(1, 9, 20, 30)
	_clear(43, 14, 51, 26)
	_clear(75, 14, 86, 26)
	for y in range(22, 27):
		for x in range(15, 20):
			grid[y * MW + x] = 2
	for b in BUILDINGS:
		for y in range(b.y, b.y + b.h):
			for x in range(b.x, b.x + b.w):
				grid[y * MW + x] = 3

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
	var specs := [[23, 42, 6, 1, "eisen", "A"], [23, 42, 6, 2, "gem", "A"], [54, 72, 6, 3, "silber", "B"], [54, 72, 6, 4, "gem", "B"]]
	for sp in specs:
		for p in pick.call(sp[0], sp[1], sp[2], sp[3], 3.0):
			var n := {"pos": p + Vector2(0.5, 0.5), "kind": sp[4], "zone": sp[5], "cool": 0.0, "prog": 0.0}
			if n.kind == "gem":
				var types: Array = ["rubin", "topas", "smaragd"] if n.zone == "A" else ["saphir", "opal", "smaragd"]
				n.gt = types[gi % 3]
				gi += 1
			n.sprite = _sprite("prop_crystal" if n.kind == "gem" else "prop_ore", n.pos, 50.0)
			if n.kind == "gem":
				n.sprite.modulate = Color.WHITE.lerp(Data.GEM_TYPES[n.gt].color, 0.65)
			elif n.kind == "silber":
				n.sprite.modulate = Color("#dfe9ff")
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
		b.sprite = _sprite(b.tex, b.pos, 120.0)
		b.sprite.visible = not b.dead
		bosses.append(b)

func _make_roamer(p: Vector2, zone: String, n: int) -> Dictionary:
	var r := {"pos": p, "home": p, "zone": zone, "n": n, "dead": false, "respawn": 0.0, "vel": Vector2.ZERO,
		"wt": 0.0, "chase": false, "sd": randf() * 9.0, "lock": false}
	var holder := Node2D.new()
	holder.position = p * TS
	_ysort.add_child(holder)
	r.node = holder
	r.wasps = []
	for k in n:
		var s := _sprite_raw("enemy_wasp", 30.0 if zone == "A" else 36.0)
		if zone == "B":
			s.modulate = Color(0.8, 0.75, 0.9)
		holder.add_child(s)
		r.wasps.append(s)
	return r

## Sprite am Fußpunkt (Kachel-Koordinaten), height = gewünschte Höhe in Pixeln.
func _sprite(tex_name: String, tile_pos: Vector2, height: float) -> Sprite2D:
	var s := _sprite_raw(tex_name, height)
	s.position = tile_pos * TS
	_ysort.add_child(s)
	return s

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
					var s := _sprite("prop_tree", base, 70.0 + v * 22.0)
					s.modulate = Color(1, 1, 1).lerp(Color("#cfe8c0"), v * 0.6)
				"B":
					_sprite("prop_rock", base, 40.0 + v * 12.0)
				"Q":
					_sprite("prop_spike", base, 56.0 + v * 18.0)
	for b in BUILDINGS:
		var s := _sprite(b.tex, Vector2(b.x + b.w / 2.0, b.y + b.h), 150.0)
		var t := Data.tex(b.tex)
		if t:  # auf Gebäudebreite begrenzen
			var sc := minf(s.scale.x, (b.w * TS + 24.0) / t.get_width())
			s.scale = Vector2(sc, sc)

func _make_party() -> void:
	for id in PARTY_ORDER:
		var def := Data.hero_def(id)
		var s := _sprite(def.tex, player.pos, 58.0 if id != "baer" else 64.0)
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

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	player.t += dt
	if active:
		_update(dt)
	_sync_sprites()
	_cam.position = player.pos * TS
	_overlay.queue_redraw()

func _update(dt: float) -> void:
	_move_player(dt)
	var p: Vector2 = player.pos
	for b in BUILDINGS:
		var d := p.distance_to(Vector2(b.door) + Vector2(0.5, 0.5))
		if player.lock == b.kind:
			if d > 1.6:
				player.lock = ""
			continue
		if d < 0.7:
			player.lock = b.kind
			_pointer_down = false
			building_entered.emit(b.kind)
			return
	var near = null
	for n in nodes:
		n.cool = maxf(0.0, n.cool - dt)
		n.sprite.modulate.a = 0.45 if n.cool > 0 else 1.0
		if p.distance_to(n.pos) < 1.2 and n.cool <= 0:
			near = n
		else:
			n.prog = 0.0
	if near != null:
		near.prog += dt
		if near.prog >= 0.9:
			_collect(near)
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
		if d < 2.0:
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
	var sp := 3.4
	var p: Vector2 = player.pos
	var nx := p.x + dir.x * sp * dt
	var ny := p.y + dir.y * sp * dt
	if not _blocked(nx, p.y, 0.3) and not _node_blocked(nx, p.y):
		p.x = nx
	if not _blocked(p.x, ny, 0.3) and not _node_blocked(p.x, ny):
		p.y = ny
	player.pos = p
	player.moving = dir != Vector2.ZERO
	if dir.x != 0:
		player.face = 1 if dir.x > 0 else -1
	var trail: Array = player.trail
	if trail.is_empty() or trail[0].distance_to(p) > 0.3:
		trail.push_front(p)
		if trail.size() > 16:
			trail.pop_back()

func _update_roamer(r: Dictionary, dt: float) -> void:
	if r.dead:
		r.respawn -= dt
		if r.respawn <= 0:
			r.dead = false
			r.pos = r.home
		return
	var d: float = player.pos.distance_to(r.pos)
	var dir := Vector2.ZERO
	var sp := 0.0
	if d < 3.4:
		r.chase = true
		dir = (player.pos - r.pos) / maxf(d, 0.001)
		sp = 1.5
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
		fight_requested.emit(Data.roam_encounter(r.zone, r.n), r)

## Nach dem Kampf: Schwarm besiegt -> respawnt später; sonst zurück nach Hause.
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
	p.x -= signf(b.pos.x - p.x) * 1.2
	player.pos = p

func respawn_player() -> void:
	player.pos = SPAWN
	player.trail.clear()

func _collect(n: Dictionary) -> void:
	n.cool = 50.0
	n.prog = 0.0
	if n.kind == "gem":
		var grade := (1 + randi() % 2) if n.zone == "A" else (2 + randi() % 2)
		Game.add_stone(n.gt, grade)
		var nm: String = Data.GEM_TYPES[n.gt].name
		_float(n.pos, "+ Roh-" + nm)
		toast.emit("Roh-%s %s gefunden" % [nm, Data.stars(grade)])
	else:
		Game.s.mats[n.kind] += 2
		var nm: String = Data.METALS[n.kind].name
		_float(n.pos, "+2 " + nm)
		toast.emit("+2 " + nm)
	Game.save()

func _float(p: Vector2, text: String) -> void:
	floats.append({"pos": p, "text": text, "age": 0.0})

# ------------------------------------------------------------- Darstellung
func _sync_sprites() -> void:
	var trail: Array = player.trail
	for i in _party_sprites.size():
		var pt: Vector2 = player.pos
		if i > 0 and not trail.is_empty():
			pt = trail[mini(trail.size() - 1, i * 3)]
		var s: Sprite2D = _party_sprites[i]
		var bob := absf(sin(player.t * 10.0 + i)) * 3.0 if player.moving else 0.0
		s.position = pt * TS + Vector2(0, 8)
		s.offset.y = -s.texture.get_height() - bob / s.scale.y if s.texture else 0.0
		s.flip_h = player.face < 0
	for r in roamers:
		r.node.visible = not r.dead
		r.node.position = r.pos * TS
		for k in r.wasps.size():
			var a: float = k / float(r.n) * TAU + player.t * 0.8 + r.sd
			var w: Sprite2D = r.wasps[k]
			w.position = Vector2(cos(a) * 22.0, sin(a) * 12.0 + sin(player.t * 5.0 + k) * 3.0 - 8.0)
			w.flip_h = cos(a + 1.57) < 0
	for b in bosses:
		b.sprite.visible = not b.dead
		if not b.dead:
			b.sprite.offset.y = -b.sprite.texture.get_height() + sin(player.t * 2.0) * 8.0

func _draw_ground() -> void:
	var c := _ground
	for y in range(BAND0 - 3, BAND1 + 4):
		for x in MW:
			var z := zone_of(x)
			var col: Color = GROUND[z][(x + y) & 1]
			if z == "V" and (y == 14 or y == 15 or ((x == 4 or x == 9 or x == 14) and y <= 16 and y >= 13)):
				col = Color("#e8dcb8")
			var rect := Rect2(x * TS, y * TS, TS + 1, TS + 1)
			c.draw_rect(rect, col)
			var g := grid[y * MW + x]
			if g == 2:
				c.draw_rect(rect, Color("#9fc9e0"))
				c.draw_arc(rect.get_center(), 7, 0, PI, 8, Color(1, 1, 1, 0.5), 1.5)
			elif hashf(x, y, 8) > 0.86:
				var dc := Color(0.69, 0.15, 1, 0.35) if z == "Q" else Color(1, 1, 1, 0.2)
				c.draw_rect(Rect2(x * TS + hashf(x, y, 2) * 34, y * TS + hashf(x, y, 4) * 34, 4, 2), dc)
			if z == "Q" and hashf(x, y, 11) > 0.93:
				c.draw_polyline(PackedVector2Array([Vector2(x * TS, y * TS + 10), Vector2(x * TS + 20, y * TS + 22),
					Vector2(x * TS + 44, y * TS + 16)]), Color(0.69, 0.15, 1, 0.5), 2.0)
			if g == 4 and not Game.s.flags.get("boss1", false):
				c.draw_rect(rect, Color(0.94, 0.94, 0.97, 0.9))
				c.draw_line(rect.position, rect.end, Color(0.47, 0.47, 0.55, 0.6), 1.5)
				c.draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), Color(0.47, 0.47, 0.55, 0.6), 1.5)

func _draw_overlay() -> void:
	var c := _overlay
	var f := ThemeDB.fallback_font
	for b in BUILDINGS:
		var p := Vector2((b.x + b.w / 2.0) * TS, b.y * TS - 32)
		_outlined_text(c, f, p, b.name, 16, UI.INK, Color(1, 1, 1, 0.8))
	for n in nodes:
		if n.prog > 0:
			var cp: Vector2 = n.pos * TS + Vector2(0, -62)
			c.draw_arc(cp, 10, -PI / 2, -PI / 2 + TAU * minf(1.0, n.prog / 0.9), 24, Color("#ffd978"), 4.0)
	for r in roamers:
		if not r.dead and r.chase:
			_outlined_text(c, f, r.pos * TS + Vector2(0, -52), "!", 26, UI.EVIL, Color(1, 1, 1, 0.9))
	for b in bosses:
		if not b.dead:
			var cp: Vector2 = b.pos * TS + Vector2(0, -50)
			for k in 4:
				c.draw_circle(cp, 90.0 - k * 18.0, Color(0.69, 0.15, 1, 0.05))
	for fl in floats:
		var a := clampf(1.0 - fl.age / 1.4, 0, 1)
		_outlined_text(c, f, fl.pos * TS + Vector2(0, -60 - fl.age * 28.0), fl.text, 17, Color(1, 1, 1, a), Color(0.12, 0.16, 0.2, 0.7 * a))

static func _outlined_text(c: CanvasItem, f: Font, center: Vector2, text: String, fs: int, col: Color, outline: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := center - Vector2(w / 2.0, 0)
	c.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, outline)
	c.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
