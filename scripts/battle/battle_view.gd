class_name BattleView
extends Control
## Kampfbildschirm: Arena zeichnen, Ziehen-Steuerung, Heldenkarten und Fähigkeiten.
## Ziehen von Held auf Gegner = angreifen, auf Boden = laufen, Heilerin auf Held = heilen.

signal ended(result: String)

const ARENA_BG := {"roamA": Color("#a9cf98"), "roamB": Color("#a4aebb"), "kaefer": Color("#a5b8a8"), "koenigin": Color("#2d2438")}
const UNIT_H := {"wasp": 36.0, "spitter": 36.0, "beetle": 96.0, "moth": 110.0, "mothling": 32.0}

var b: BattleEngine
var sel := 0
var paused := false
var drag = null   # {"hi": int or -1, "start": Vector2, "pos": Vector2}
var floats: Array = []
var rings: Array = []
var shots: Array = []
var _finished := false

var _arena: Control
var _cards: Array = []
var _ab_row: HBoxContainer
var _ab_btns: Array = []
var _tip: Label
var _pause_btn: Button

func setup(enc: Dictionary) -> void:
	var party := []
	for d in Data.HERO_DEFS:
		party.append({"def": d, "stats": Game.stats_for(d)})
	b = BattleEngine.new(enc, party)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.PAPER
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 8)
	add_child(m)
	var v := UI.vbox(6)
	m.add_child(v)
	var head := UI.hbox()
	var title := UI.label(b.enc.name, 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_pause_btn = UI.button("Pause", _toggle_pause, "alt", 16)
	head.add_child(_pause_btn)
	head.add_child(UI.button("Rückzug", func(): _end("flee"), "alt", 16))
	v.add_child(head)

	_arena = Control.new()
	_arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena.custom_minimum_size = Vector2(300, 360)
	_arena.clip_contents = true
	_arena.draw.connect(_draw_arena)
	_arena.gui_input.connect(_arena_input)
	v.add_child(_arena)
	v.add_child(UI.label("Ziehe von einem Helden: auf Gegner = angreifen · auf Boden = laufen · Heilerin auf Held = heilen. Tippe einen Helden für Fähigkeiten.", 13, UI.SOFT, true))

	var cards := UI.hbox(6)
	for h in b.heroes:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var cv := UI.vbox(2)
		card.add_child(cv)
		var tr := UI.tex_rect(Data.tex(h.def.tex), Vector2(40, 40))
		cv.add_child(tr)
		var nl := UI.label(h.def.name, 13)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nl)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 8
		bar.max_value = 1.0
		bar.step = 0.001
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UI.box(Color(0.47, 0.47, 0.55, 0.35), 6, Color(), 0, 0))
		bar.add_theme_stylebox_override("fill", UI.box(UI.GOOD, 6, Color(), 0, 0))
		cv.add_child(bar)
		card.gui_input.connect(_card_input.bind(h.i))
		cards.add_child(card)
		_cards.append({"card": card, "bar": bar})
	v.add_child(cards)
	_ab_row = UI.hbox(8)
	v.add_child(_ab_row)
	_tip = UI.label("", 13, UI.SOFT, true)
	v.add_child(_tip)
	_sel_changed()

func _toggle_pause() -> void:
	paused = not paused
	_pause_btn.text = "Weiter" if paused else "Pause"

func _card_input(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		sel = i
		_sel_changed()

func _sel_changed() -> void:
	for c in _ab_row.get_children():
		c.queue_free()
	_ab_btns.clear()
	var h: BattleEngine.Unit = b.heroes[sel]
	var tips := []
	for a in h.def.ab:
		var btn := UI.button(a.name, _cast.bind(a.id), "good", 17)
		btn.add_theme_stylebox_override("normal", UI.box(UI.SKY))
		btn.add_theme_stylebox_override("hover", UI.box(UI.SKY.lightened(0.1)))
		btn.add_theme_stylebox_override("pressed", UI.box(UI.SKY.darkened(0.1)))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			btn.add_theme_color_override(k, Color("#12283a"))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = 56
		btn.clip_contents = true
		var cdv := ColorRect.new()
		cdv.color = Color(0.08, 0.12, 0.16, 0.45)
		cdv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(cdv)
		_ab_row.add_child(btn)
		_ab_btns.append({"btn": btn, "cdv": cdv, "id": a.id, "cd": a.cd})
		tips.append("%s – %s" % [a.name, a.tip])
	_tip.text = "%s: %s" % [h.def.name, " · ".join(tips)]

func _cast(id: String) -> void:
	b.cast_ability(sel, id)

# ------------------------------------------------------------- Koordinaten
func _scale() -> float:
	return minf(_arena.size.x / BattleEngine.AW, _arena.size.y / BattleEngine.AH)

func _origin() -> Vector2:
	var sc := _scale()
	return Vector2((_arena.size.x - BattleEngine.AW * sc) / 2.0, (_arena.size.y - BattleEngine.AH * sc) / 2.0)

func _to_arena(p: Vector2) -> Vector2:
	return (p - _origin()) / _scale()

func _hit_enemy(p: Vector2) -> BattleEngine.Unit:
	for e in b.alive_enemies():
		if p.distance_to(e.pos - Vector2(0, e.r * 0.6)) <= e.r + 14.0:
			return e
	return null

func _hit_ally(p: Vector2, except: int) -> BattleEngine.Unit:
	for h in b.alive_heroes():
		if h.i != except and p.distance_to(h.pos - Vector2(0, 18)) < 26.0:
			return h
	return null

func _arena_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var p := _to_arena(e.position)
		if e.pressed:
			var hit: BattleEngine.Unit = null
			var bd := 30.0
			for h in b.alive_heroes():
				var d := h.pos.distance_to(p + Vector2(0, 18))
				if d < bd:
					bd = d
					hit = h
			if hit:
				sel = hit.i
				_sel_changed()
			drag = {"hi": hit.i if hit else -1, "start": p, "pos": p}
		elif drag != null:
			var d: Dictionary = drag
			drag = null
			if d.hi >= 0 and p.distance_to(d.start) < 14.0:
				return
			var hi: int = d.hi if d.hi >= 0 else sel
			if b.heroes[hi].dead:
				return
			var en := _hit_enemy(p)
			var al := _hit_ally(p, hi)
			if en:
				b.cmd_attack(hi, en)
				rings.append({"pos": en.pos, "r": en.r + 8, "age": 0.0, "col": UI.EVIL})
			elif al:
				b.cmd_support(hi, al)
				rings.append({"pos": al.pos, "r": 20.0, "age": 0.0, "col": UI.GOOD})
			else:
				b.cmd_move(hi, p)
				rings.append({"pos": p, "r": 14.0, "age": 0.0, "col": UI.SKY})
	elif e is InputEventMouseMotion and drag != null:
		drag.pos = _to_arena(e.position)

# ------------------------------------------------------------- Ablauf
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if not paused and b.done == "":
		b.tick(dt)
	_consume_events()
	for x in floats:
		x.age += dt
	for x in rings:
		x.age += dt
	for x in shots:
		x.age += dt
	floats = floats.filter(func(x): return x.age < 0.9)
	rings = rings.filter(func(x): return x.age < 0.4)
	shots = shots.filter(func(x): return x.age < 0.15)
	for h in b.heroes:
		var c: Dictionary = _cards[h.i]
		c.bar.value = h.hp / h.max_hp
		c.card.modulate.a = 0.4 if h.dead else 1.0
		var sb := UI.box(UI.CARD, 14, UI.SKY if h.i == sel else UI.LINE, 3 if h.i == sel else 2, 4)
		c.card.add_theme_stylebox_override("panel", sb)
	var sh: BattleEngine.Unit = b.heroes[sel]
	for a in _ab_btns:
		var cdv := maxf(0.0, sh.cd.get(a.id, 0.0))
		var btn: Button = a.btn
		a.cdv.size = Vector2(btn.size.x * cdv / a.cd, btn.size.y)
		btn.modulate = Color(0.75, 0.75, 0.75) if (cdv > 0 or sh.dead) else Color.WHITE
		btn.text = ("⏳ " if sh.queued == a.id else "") + _ab_name(sh, a.id)
	_arena.queue_redraw()
	if b.done != "" and not _finished:
		_end(b.done)

func _ab_name(h: BattleEngine.Unit, id: String) -> String:
	for a in h.def.ab:
		if a.id == id:
			return a.name
	return id

func _end(res: String) -> void:
	if _finished:
		return
	_finished = true
	ended.emit(res)

func _consume_events() -> void:
	for x in b.events:
		match x.k:
			"dmg": floats.append({"pos": x.pos, "s": "-%d" % x.v, "col": Color("#f6e6ff"), "age": 0.0})
			"hdmg": floats.append({"pos": x.pos, "s": "-%d" % x.v, "col": Color("#ff8a8a"), "age": 0.0})
			"dot": floats.append({"pos": x.pos, "s": "-%d" % x.v, "col": Color("#d8a0ff"), "age": 0.0})
			"heal": floats.append({"pos": x.pos, "s": "+%d" % x.v, "col": Color("#8af0b6"), "age": 0.0})
			"txt": floats.append({"pos": x.pos, "s": x.s, "col": Color("#d8a0ff") if x.s == "Gift!" else Color("#ffe08a"), "age": 0.0})
			"ring": rings.append({"pos": x.pos, "r": float(x.v), "age": 0.0, "col": UI.GOOD if x.get("heal", false) else Color("#f0b36a"), "grow": true})
			"boom": rings.append({"pos": x.pos, "r": float(x.v), "age": 0.0, "col": UI.EVIL, "grow": true, "fill": true})
			"shot": shots.append({"pos": x.pos, "to": x.to, "age": 0.0, "e": x.get("e", false)})
	b.events.clear()

# ------------------------------------------------------------- Zeichnen
func _draw_arena() -> void:
	var c := _arena
	var sc := _scale()
	var o := _origin()
	var f := ThemeDB.fallback_font
	var tf := func(p: Vector2) -> Vector2: return o + p * sc
	var W := BattleEngine.AW
	var H := BattleEngine.AH
	c.draw_rect(Rect2(Vector2.ZERO, c.size), UI.PAPER)
	c.draw_rect(Rect2(o, Vector2(W, H) * sc), ARENA_BG.get(b.enc.id, Color("#a5b8a8")))
	for k in 8:  # dunkler Verlauf oben
		c.draw_rect(Rect2(o + Vector2(0, k * 30) * sc, Vector2(W, 30) * sc), Color(0.08, 0.06, 0.11, 0.06 * (8 - k) / 8.0 * 3.0))
	for k in 60:
		c.draw_rect(Rect2(tf.call(Vector2(World.hashf(k, 1, 2) * W, World.hashf(k, 2, 3) * H)), Vector2(4, 2) * sc), Color(1, 1, 1, 0.14))
	# Telegraphen
	for tl in b.teles:
		var p: float = 1.0 - tl.t / tl.max
		var cp: Vector2 = tf.call(tl.pos)
		c.draw_circle(cp, tl.r * sc, Color(0.69, 0.15, 1, 0.16))
		var blink := 0.25 * sin(b.t * 14.0) if p > 0.7 else 0.0
		c.draw_circle(cp, tl.r * p * sc, Color(0.69, 0.15, 1, 0.25 + blink))
		_dashed_circle(c, cp, tl.r * sc, UI.EVIL, 2.5)
		World._outlined_text(c, f, cp - Vector2(0, (tl.r + 6) * sc), tl.name + "!", 15, Color("#f0d4ff"), Color(0.08, 0.04, 0.12, 0.8))
	# Befehlslinien
	for h in b.heroes:
		if h.dead:
			continue
		var cm: Dictionary = h.cmd
		var hp: Vector2 = tf.call(h.pos)
		if cm.t == "attack" and not cm.target.dead:
			c.draw_dashed_line(hp, tf.call(cm.target.pos), Color(0.69, 0.15, 1, 0.7), 1.5, 5.0)
		elif cm.t == "support" and not cm.target.dead:
			c.draw_dashed_line(hp, tf.call(cm.target.pos), Color(0.35, 0.65, 0.55, 0.9), 1.5, 5.0)
		elif cm.t == "move":
			c.draw_dashed_line(hp, tf.call(cm.p), Color(0.24, 0.39, 0.55, 0.55), 1.5, 5.0)
			c.draw_circle(tf.call(cm.p), 4, Color(0.24, 0.39, 0.55, 0.7))
	# Einheiten nach y sortiert
	var units: Array = []
	units.append_array(b.heroes)
	units.append_array(b.alive_enemies())
	units.sort_custom(func(a, bb): return a.pos.y < bb.pos.y)
	var sel_h: BattleEngine.Unit = b.heroes[sel]
	for u in units:
		var up: Vector2 = tf.call(u.pos)
		c.draw_set_transform(up, 0, Vector2(sc, sc * 0.45))
		c.draw_circle(Vector2.ZERO, u.r, Color(0.12, 0.08, 0.16, 0.3))
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
		if u.team == "h":
			if u.i == sel and not u.dead:
				c.draw_set_transform(up, 0, Vector2(sc, sc * 0.45))
				c.draw_arc(Vector2.ZERO, u.r + 9, 0, TAU, 32, Color(UI.SKY, 0.7 + 0.3 * sin(b.t * 6.0)), 3.0 / sc)
				c.draw_set_transform_matrix(Transform2D.IDENTITY)
			var bob := absf(sin(b.t * 10.0 + u.i)) * 2.0 if u.moving else 0.0
			_draw_sprite(c, Data.tex(u.def.tex), up - Vector2(0, bob * sc), 48.0 * sc, u.face < 0, 0.3 if u.dead else 1.0)
			if not u.dead:
				var w := 36.0 * sc
				var y0 := up.y - 58.0 * sc
				c.draw_rect(Rect2(up.x - w / 2, y0, w, 5), Color(0.12, 0.16, 0.2, 0.5))
				c.draw_rect(Rect2(up.x - w / 2, y0, w * u.hp / u.max_hp, 5), UI.GOOD if u.hp / u.max_hp > 0.35 else UI.ROSE)
				var ic := ""
				if u.taunt > 0: ic += "Spott "
				if not u.dots.is_empty(): ic += "Gift "
				if u.queued != "": ic += "⏳"
				if ic != "":
					World._outlined_text(c, f, Vector2(up.x, y0 - 3), ic.strip_edges(), 11, Color.WHITE, Color(0, 0, 0, 0.6))
		else:
			var hgt: float = UNIT_H.get(u.kind, 36.0)
			var wob := sin(b.t * 5.0 + u.id) * 3.0 if u.kind != "beetle" else 0.0
			var lift := 14.0 if u.kind in ["wasp", "mothling", "moth"] else 0.0
			var tex_name: String = Data.ENEMY_TEX.get(u.kind, "enemy_wasp")
			_draw_sprite(c, Data.tex(tex_name), up - Vector2(0, (lift + wob) * sc), hgt * sc, u.face < 0, 1.0)
			var w := (70.0 if u.boss else 32.0) * sc
			var top := up.y - (hgt + lift + 8.0) * sc
			c.draw_rect(Rect2(up.x - w / 2, top, w, 5), Color(0.08, 0.04, 0.12, 0.6))
			c.draw_rect(Rect2(up.x - w / 2, top, w * maxf(0, u.hp / u.max_hp), 5), UI.EVIL)
			if sel_h.cmd.t == "attack" and sel_h.cmd.target == u:
				c.draw_set_transform(up, 0, Vector2(sc, sc * 0.45))
				c.draw_arc(Vector2.ZERO, u.r + 6, 0, TAU, 32, UI.EVIL, 2.0 / sc)
				c.draw_set_transform_matrix(Transform2D.IDENTITY)
	# Schüsse, Ringe, Zahlen
	for s in shots:
		var col := Color(0.69, 0.15, 1) if s.e else Color(1, 0.94, 0.78)
		col.a = 1.0 - s.age / 0.15
		c.draw_line(tf.call(s.pos), tf.call(s.to), col, 2.0)
	for r in rings:
		var p: float = r.age / 0.4
		var rr: float = r.r * (0.5 + 0.5 * p) if r.get("grow", false) else r.r * (1.0 + p * 0.5)
		var col: Color = r.col
		if r.get("fill", false):
			c.draw_circle(tf.call(r.pos), r.r * sc, Color(col, maxf(0, 0.4 * (1 - p))))
		c.draw_arc(tf.call(r.pos), rr * sc, 0, TAU, 40, Color(col, maxf(0, 1 - p)), 3.0)
	for fl in floats:
		var a := maxf(0.0, 1.0 - fl.age / 0.9)
		World._outlined_text(c, f, tf.call(fl.pos) - Vector2(0, fl.age * 34.0 * sc), fl.s, 16, Color(fl.col, a), Color(0.08, 0.08, 0.12, 0.7 * a))
	# Ziehlinie
	if drag != null and drag.hi >= 0:
		var h: BattleEngine.Unit = b.heroes[drag.hi]
		var en := _hit_enemy(drag.pos)
		var al := _hit_ally(drag.pos, h.i)
		var col := UI.EVIL if en else (UI.GOOD if al else Color("#3c648c"))
		c.draw_dashed_line(tf.call(h.pos), tf.call(drag.pos), col, 3.0, 6.0)
		c.draw_circle(tf.call(drag.pos), 6, col)
	if paused:
		c.draw_rect(Rect2(o, Vector2(W, H) * sc), Color(0, 0, 0, 0.35))
		World._outlined_text(c, f, o + Vector2(W / 2, H / 2) * sc, "Pause", 32, Color.WHITE, Color(0, 0, 0, 0.5))

## Sprite mit Fußpunkt bei foot, Höhe hgt (Pixel).
func _draw_sprite(c: CanvasItem, t: Texture2D, foot: Vector2, hgt: float, flip: bool, alpha: float) -> void:
	if t == null:
		c.draw_circle(foot - Vector2(0, hgt / 2), hgt / 3, Color(0.3, 0.3, 0.3, alpha))
		return
	var wdt := hgt * t.get_width() / t.get_height()
	var rect := Rect2(foot.x - wdt / 2, foot.y - hgt, wdt, hgt)
	if flip:
		rect.position.x += wdt
		rect.size.x = -wdt
	c.draw_texture_rect(t, rect, false, Color(1, 1, 1, alpha))

func _dashed_circle(c: CanvasItem, center: Vector2, r: float, col: Color, width: float) -> void:
	var n := 28
	for k in n:
		if k % 2 == 0:
			c.draw_arc(center, r, k * TAU / n, (k + 1) * TAU / n, 4, col, width)
