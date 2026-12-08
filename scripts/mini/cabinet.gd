class_name CabinetGame
extends MiniGame
## Steine einsortieren (ruhiges Spiel).
## Nach einem Ausflug ist der Rucksack voller Rohsteine. Man zieht sie in Ruhe in den Schrank:
## eine Reihe je Steinart, eine Spalte je Größe (klein, mittel, groß). Keine Uhr, kein Verlieren.
## Eine volle Schublade schließt mit einem satten Klacken; der schönste Stein daraus wandert in die
## Schleiferei. Funkelnde Steine sind selten und kommen ins Fundbuch.

const TYPES := ["rubin", "smaragd", "saphir", "topas", "opal"]
const SIZES := ["klein", "mittel", "groß"]
const SIZE_ADJ := ["kleiner", "mittelgroßer", "großer"]
const SIZE_PX := [15.0, 24.0, 35.0]
const DRAWER_CAP := 8
const PACK := 14

var stones: Array = []         # je Stein: {type, size, sparkle, home, node}
var _drag: Dictionary = {}
var _drag_off := Vector2.ZERO
var _hover := Vector2i(-1, -1)
var _open := {}                # Schublade "r_c" -> wie weit offen (0..1, nur Anzeige)
var _flash := {}               # Schublade "r_c" -> Aufleuchten nach voll
var _rng := RandomNumberGenerator.new()
var _lbl_msg: Label
var _btn_pack: Button
var tex_pack: Texture2D

func _init() -> void:
	super()
	game_id = "einsortieren"
	title = "Steine einsortieren"
	bg_path = "res://assets/bg/study.jpg"
	cozy = true

func _build() -> void:
	tex_pack = Data.tex("obj_backpack")
	hud_label(Vector2(24, 18), 26).text = title
	var h := hud_label(Vector2(24, 58), 16)
	h.text = "Zieh die Steine aus dem Rucksack in die passende Schublade:\nReihe = Steinart, Spalte = Größe. Ganz in Ruhe."
	_lbl_msg = hud_label(Vector2(24, 670), 18)
	var book := GrindBench.plaque("Fundbuch", 18)
	book.position = Vector2(24, 112)
	book.pressed.connect(_show_book)
	hud.add_child(book)
	_btn_pack = GrindBench.plaque("Nächsten Rucksack auspacken", 20)
	_btn_pack.position = Vector2(90, 600)
	_btn_pack.visible = false
	_btn_pack.pressed.connect(_unpack)
	hud.add_child(_btn_pack)

func _begin() -> void:
	_rng.randomize()
	Sfx.loop("fire_loop", -20.0)
	_unpack()

func _on_stop() -> void:
	Sfx.stop_loop("fire_loop")

# ------------------------------------------------------------------ Schrank
func _drawer_rect(r: int, c: int) -> Rect2:
	return Rect2(Vector2(640 + c * 196, 150 + r * 104), Vector2(186, 94))

func _drawer_at(p: Vector2) -> Vector2i:
	for r in TYPES.size():
		for c in SIZES.size():
			if _drawer_rect(r, c).grow(4).has_point(p):
				return Vector2i(r, c)
	return Vector2i(-1, -1)

func _count(r: int, c: int) -> int:
	return int(Game.s.get("cabinet", {}).get("%s_%d" % [TYPES[r], c], 0))

# ------------------------------------------------------------------ Rucksack
func _unpack() -> void:
	_btn_pack.visible = false
	for st in stones:
		if is_instance_valid(st.node):
			st.node.queue_free()
	stones.clear()
	var homes := []
	for i in PACK:
		var pos := Vector2.ZERO
		for tries in 40:
			pos = Vector2(_rng.randf_range(70, 520), _rng.randf_range(548, 690))
			var ok := true
			for h in homes:
				if pos.distance_to(h) < 58.0:
					ok = false
			if ok:
				break
		homes.append(pos)
		var size := _rng.randi_range(0, 2)
		var g := Data.gen_rough(size + 1, _rng.randi())
		var node := GemRenderer.new()
		var mean := 0.0
		for v in g.R:
			mean += float(v)
		mean /= float(g.R.size())
		node.unit_scale = SIZE_PX[size] / mean
		node.rot_deg = _rng.randf() * 360.0
		node.tilt = Vector2(_rng.randf_range(-0.08, 0.08), -0.2)   # Fake-3D: Brocken mit sichtbarer Flanke
		var st := {"type": "", "size": size, "sparkle": _rng.randf() < 0.09, "home": pos, "node": node}
		st.type = TYPES[_rng.randi() % TYPES.size()]
		node.configure({"type": st.type})
		node.set_stone(g.R, Data.GEM_TYPES[st.type].color)
		node.modulate = Color(1.3, 1.3, 1.3)
		if st.sparkle:
			node.set_sparkle(1.0)
		# aus dem Rucksack herauspurzeln
		node.position = Vector2(260, 430)
		node.scale = Vector2(0.3, 0.3)
		stage.add_child(node)
		var tw := node.create_tween().set_parallel()
		tw.tween_property(node, "position", pos, 0.45).set_delay(i * 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "scale", Vector2.ONE, 0.35).set_delay(i * 0.06)
		stones.append(st)
	Sfx.play("whoosh", 0.8, -8.0)
	_lbl_msg.text = ""

func _stone_at(p: Vector2) -> Dictionary:
	for i in range(stones.size() - 1, -1, -1):
		var st: Dictionary = stones[i]
		if st.node.position.distance_to(p) < SIZE_PX[st.size] + 12.0:
			return st
	return {}

# ------------------------------------------------------------------ Eingabe
func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var st := _stone_at(ev.position)
			if not st.is_empty():
				_drag = st
				_drag_off = st.node.position - ev.position
				stage.move_child(st.node, stage.get_child_count() - 1)
				st.node.create_tween().tween_property(st.node, "scale", Vector2(1.15, 1.15), 0.1)
				Sfx.play("tick", 0.8, -10.0)
		elif not _drag.is_empty():
			_drop(_drag, ev.position)
			_drag = {}
	elif ev is InputEventMouseMotion:
		if not _drag.is_empty():
			_drag.node.position = ev.position + _drag_off
		var d := _drawer_at(ev.position)
		if d != _hover and d.x >= 0 and not _drag.is_empty():
			Sfx.play("tick", 1.4, -18.0)
		_hover = d

func _drop(st: Dictionary, p: Vector2) -> void:
	var d := _drawer_at(p)
	var node: GemRenderer = st.node
	if d.x < 0:
		_back_home(st)
		return
	var want := Vector2i(TYPES.find(st.type), st.size)
	if d != want:
		_back_home(st)
		_lbl_msg.text = "Das ist ein %s %s." % [SIZE_ADJ[st.size], Data.GEM_TYPES[st.type].name]
		Sfx.play("thud", 1.3, -10.0)
		return
	stones.erase(st)
	var rect := _drawer_rect(d.x, d.y)
	var tw := node.create_tween().set_parallel()
	tw.tween_property(node, "position", rect.get_center() + Vector2(0, -6), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2(0.2, 0.2), 0.22).set_delay(0.06)
	tw.tween_property(node, "modulate:a", 0.0, 0.12).set_delay(0.16)
	tw.chain().tween_callback(node.queue_free)
	Sfx.play("drawer", _rng.randf_range(0.9, 1.1), -4.0)
	var key := "%s_%d" % [st.type, st.size]
	var cab: Dictionary = Game.s.get("cabinet", {})
	cab[key] = int(cab.get(key, 0)) + 1
	Game.s.cabinet = cab
	_lbl_msg.text = ""
	_note_find(key, st)
	if int(cab[key]) >= DRAWER_CAP:
		_drawer_full(d, key)
	if stones.is_empty():
		_btn_pack.visible = true
		_lbl_msg.text = "Der Rucksack ist leer. Schön aufgeräumt!"
		Sfx.play("good", 0.9, -8.0)
	Game.save()

func _back_home(st: Dictionary) -> void:
	var node: GemRenderer = st.node
	var tw := node.create_tween().set_parallel()
	tw.tween_property(node, "position", st.home, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, 0.2)

func _note_find(key: String, st: Dictionary) -> void:
	var finds: Dictionary = Game.s.get("finds", {})
	var name := "%s %s" % [SIZE_ADJ[st.size].capitalize(), Data.GEM_TYPES[st.type].name]
	if st.sparkle:
		key += "_f"
		name = "Funkelnder " + name.to_lower().replace(Data.GEM_TYPES[st.type].name.to_lower(), Data.GEM_TYPES[st.type].name)
	if not finds.get(key, false):
		finds[key] = true
		Game.s.finds = finds
		popup("Neu im Fundbuch: " + name, Vector2(560, 610), Color("#ffe7a8"), 22)
		if st.sparkle:
			Sfx.play("perfect", 1.1, -6.0)

func _drawer_full(d: Vector2i, key: String) -> void:
	var cab: Dictionary = Game.s.cabinet
	cab[key] = 0
	Game.s.cabinet_full = int(Game.s.get("cabinet_full", 0)) + 1
	var fulls: Dictionary = Game.s.get("cabinet_fulls", {})
	fulls[key] = int(fulls.get(key, 0)) + 1
	Game.s.cabinet_fulls = fulls
	_flash[key] = 1.0
	Sfx.play("drawer_full", 1.0, -2.0)
	shake(0.25)
	var rect := _drawer_rect(d.x, d.y)
	var txt := "Schublade voll!"
	if Game.s.stones.size() < 12:
		Game.add_stone(TYPES[d.x], clampi(d.y + 1, 1, Game.tier()))
		txt += "  Der schönste Stein liegt jetzt in der Schleiferei."
	popup(txt, rect.get_center() + Vector2(-120, -40), Color("#ffe7a8"), 20)

# ------------------------------------------------------------------ Fundbuch
func _show_book() -> void:
	var v := _sheet(640)
	v.add_child(GrindBench.ink_label("Fundbuch", 30, INK, true))
	var finds: Dictionary = Game.s.get("finds", {})
	var total := 0
	for t in TYPES:
		var row := UI.hbox(6)
		var have := 0
		var cells := UI.hbox(4)
		for f in ["", "_f"]:
			for c in SIZES.size():
				var key := "%s_%d%s" % [t, c, f]
				var box := CenterContainer.new()
				box.custom_minimum_size = Vector2(52, 52)
				if finds.get(key, false):
					have += 1
					var g := Data.gen_rough(c + 1, hash(key))
					var st := {"type": t, "R": g.R, "sparkle": 1.0 if f != "" else 0.0}
					var gi := GemIcon.make(st, 22.0 + c * 12.0)
					gi.glow = f != ""
					box.add_child(gi)
				else:
					box.add_child(UI.label("?", 20, Color(INK, 0.25)))
				cells.add_child(box)
		total += have
		var name := UI.label("%s\n%d von 6" % [Data.GEM_TYPES[t].name, have], 16, INK.lerp(Data.GEM_TYPES[t].color, 0.5))
		name.custom_minimum_size.x = 110
		row.add_child(name)
		row.add_child(cells)
		v.add_child(row)
	v.add_child(UI.label("Links: klein · mittel · groß    Rechts: funkelnd (selten)", 13, UI.SOFT, true))
	v.add_child(UI.label("Gefunden: %d von 30 · Volle Schubladen: %d" % [total, int(Game.s.get("cabinet_full", 0))], 15, INK, true))
	v.add_child(UI.button("Zurück zum Schrank", _clear_overlay, "good", 18))

# ------------------------------------------------------------------ Zeichnen
func _tick(dt: float) -> void:
	for k in _open.keys():
		var target := 1.0 if _hover.x >= 0 and k == "%d_%d" % [_hover.x, _hover.y] and not _drag.is_empty() else 0.0
		_open[k] = move_toward(_open[k], target, dt * 6.0)
	if _hover.x >= 0:
		var hk := "%d_%d" % [_hover.x, _hover.y]
		if not _open.has(hk):
			_open[hk] = 0.0
	for k in _flash.keys():
		_flash[k] = maxf(0.0, _flash[k] - dt * 0.8)
	for st in stones:
		if st.sparkle:
			st.node.set_sparkle(0.7 + 0.3 * sin(play_t * 3.0 + st.home.x))
	if not _drag.is_empty():
		_drag.node.rot_deg += dt * 20.0
		_drag.node.refresh()

func _draw_stage() -> void:
	var c := stage
	# Rucksack
	draw_tex(tex_pack, Vector2(260, 400), 300.0)
	# farbiger Schein unter jedem Stein, damit man die Art gut erkennt
	for st in stones:
		var col: Color = Data.GEM_TYPES[st.type].color
		glow(st.node.position, SIZE_PX[st.size] * 1.7, Color(col.lightened(0.25), 0.6))
	# Schrank-Korpus
	var body := Rect2(560, 92, 690, 590)
	c.draw_rect(body.grow(10), Color("#3a2414"))
	c.draw_rect(body, Color("#6b4426"))
	c.draw_rect(Rect2(body.position, Vector2(body.size.x, 8)), Color("#8a5a32"))
	var f := UI.font_head()
	for col in SIZES.size():
		var r0 := _drawer_rect(0, col)
		c.draw_string(f, Vector2(r0.position.x, 132), SIZES[col], HORIZONTAL_ALIGNMENT_CENTER, r0.size.x, 20, Color("#f3e3c3"))
	for r in TYPES.size():
		var t: String = TYPES[r]
		var tc: Color = Data.GEM_TYPES[t].color
		var ly := _drawer_rect(r, 0).get_center().y
		c.draw_circle(Vector2(584, ly - 12), 9, tc)
		c.draw_circle(Vector2(584, ly - 12), 9, tc.darkened(0.4), false, 2.0)
		c.draw_string(f, Vector2(564, ly + 16), Data.GEM_TYPES[t].name, HORIZONTAL_ALIGNMENT_LEFT, 80, 14, Color("#f3e3c3"))
		for col in SIZES.size():
			_draw_drawer(r, col, tc)

func _draw_drawer(r: int, col: int, tc: Color) -> void:
	var c := stage
	var key := "%d_%d" % [r, col]
	var ckey := "%s_%d" % [TYPES[r], col]
	var o: float = _open.get(key, 0.0)
	var rect := _drawer_rect(r, col)
	c.draw_rect(rect, Color("#24150b"))                       # Öffnung
	var front := rect
	if o > 0.0:
		# herausgezogen: Innenraum sichtbar, Front etwas tiefer und größer
		var inner := Rect2(rect.position + Vector2(8, 4), Vector2(rect.size.x - 16, 18.0 * o))
		c.draw_rect(inner, Color("#4a2e18"))
		var n := _count(r, col)
		for i in n:
			c.draw_circle(inner.position + Vector2(14 + i * 20, inner.size.y * 0.6), 6.0 * o, tc.darkened(0.15))
		front = Rect2(rect.position + Vector2(-4 * o, 16 * o), rect.size + Vector2(8 * o, 4 * o))
	var fl: float = _flash.get(ckey, 0.0)
	var wood := Color("#9a6a3c").lerp(Color("#b07a46"), 0.3 * o).lerp(Color("#ffe7a8"), fl * 0.6)
	c.draw_rect(front, wood)
	c.draw_rect(front.grow(-6), Color(wood.darkened(0.12), 1.0), false, 2.0)
	# Messingknauf
	var knob := front.position + Vector2(front.size.x / 2.0, 30)
	c.draw_circle(knob + Vector2(0, 2), 9, Color(0, 0, 0, 0.3))
	c.draw_circle(knob, 9, Color("#c9a24a"))
	c.draw_circle(knob + Vector2(-2, -3), 3.5, Color("#f1dc96"))
	# Füllstand
	var n2 := _count(r, col)
	for i in DRAWER_CAP:
		var p := front.position + Vector2(front.size.x / 2.0 - (DRAWER_CAP - 1) * 9.0 + i * 18.0, front.size.y - 20)
		if i < n2:
			c.draw_circle(p, 6, tc)
			c.draw_circle(p + Vector2(-2, -2), 2, Color(1, 1, 1, 0.6))
		else:
			c.draw_circle(p, 5, Color(0, 0, 0, 0.22))
	# Sternchen je voller Schublade
	var fulls := int(Game.s.get("cabinet_fulls", {}).get(ckey, 0))
	if fulls > 0:
		c.draw_string(UI.font_head(), front.position + Vector2(front.size.x - 54, 22), "★%d" % fulls, HORIZONTAL_ALIGNMENT_RIGHT, 46, 15, Color("#f6d77a"))
	if fl > 0.0:
		glow(front.get_center(), 120.0 * fl + 40.0, Color(1, 0.9, 0.5, fl * 0.5))

# ------------------------------------------------------------------ Test-Bot
var _bot_t := 0.0
func bot(dt: float) -> void:
	_bot_t += dt
	if _bot_t < 0.25 or stones.is_empty():
		if stones.is_empty() and _btn_pack.visible and _bot_t > 1.0:
			_unpack()
		return
	_bot_t = 0.0
	var st: Dictionary = stones[0]
	var d := _drawer_rect(TYPES.find(st.type), st.size)
	if _rng.randf() < 0.15:
		d = _drawer_rect((TYPES.find(st.type) + 1) % 5, st.size)
	_drop(st, d.get_center())
