class_name BattleView
extends Control
## Kampfbildschirm (Querformat).
## Maus: Held anklicken oder 1–4 = auswählen. Vom Helden ziehen ODER Rechtsklick:
##   auf Gegner = angreifen, auf Boden = laufen, Heilerin auf Held = heilen.
## Fähigkeiten: Q / E oder Knöpfe unten. Leertaste = Pause.

signal ended(result: String)

const ARENA_TOP := 64.0
const ARENA_BOTTOM := 586.0
const UNIT_H := {"wasp": 40.0, "spitter": 38.0, "beetle": 104.0, "moth": 118.0, "mothling": 34.0}
const ZOOM := 1.45                 # näher ran: Ausschnitt der Arena, Kamera folgt dem Kampf
const FLASH_SHADER := preload("res://shaders/flash.gdshader")

var b: BattleEngine
var _focus := Vector2(320, 180)
var sel := 0
var paused := false
var drag = null
var hover_pos := Vector2(-999, -999)
var rings: Array = []
var shots: Array = []
var _finished := false
var _vis := {}           # instance_id -> Darstellung einer Einheit
var _shake := Juice.Shake.new()
var _snd_t := {}
var _end_t := -1.0
var _ready_flags := {}

var _arena: Control
var _units: Node2D
var _over: Node2D
var _cards: Array = []
var _ab_row: HBoxContainer
var _ab_btns: Array = []
var _tip: Label
var _pause_btn: Button
var _boss_bar: ProgressBar
var _boss: BattleEngine.Unit
var _bg_tex: Texture2D
var _bg_tint := Color.WHITE

func setup(enc: Dictionary) -> void:
	var party := []
	for d in Data.HERO_DEFS:
		party.append({"def": d, "stats": Game.stats_for(d)})
	b = BattleEngine.new(enc, party)
	_focus = _fight_center()
	match enc.id:
		"roamB":
			_bg_tex = load("res://assets/tex/cave.png")
		"koenigin":
			_bg_tex = load("res://assets/tex/nest.png")
		_:
			_bg_tex = load("res://assets/tex/grass.png")
	if enc.id == "kaefer":
		_bg_tint = Color(0.82, 0.88, 0.84)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.NIGHT
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_arena = Control.new()
	_arena.position = Vector2(0, ARENA_TOP)
	_arena.size = Vector2(1280, ARENA_BOTTOM - ARENA_TOP)
	_arena.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_arena.clip_contents = true
	_arena.draw.connect(_draw_arena)
	_arena.gui_input.connect(_arena_input)
	_arena.mouse_exited.connect(_on_arena_exit)
	add_child(_arena)
	_units = Node2D.new()
	_units.y_sort_enabled = true
	_units.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_arena.add_child(_units)
	_over = Node2D.new()
	_over.draw.connect(_draw_over)
	_arena.add_child(_over)
	_layout_arena()

	# Kopfzeile
	var head := UI.hbox(12)
	head.position = Vector2(16, 10)
	head.size = Vector2(1248, 46)
	add_child(head)
	head.add_child(UI.label(b.enc.name, 28, Color.WHITE, false, true))
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(mid)
	for e in b.enemies:
		if e.boss:
			_boss = e
	if _boss:
		_boss_bar = ProgressBar.new()
		_boss_bar.show_percentage = false
		_boss_bar.max_value = 1.0
		_boss_bar.step = 0.001
		_boss_bar.value = 1.0
		_boss_bar.position = Vector2(360, 20)
		_boss_bar.size = Vector2(560, 22)
		_boss_bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.5), 11, Color(UI.EVIL, 0.6), 2, 0))
		_boss_bar.add_theme_stylebox_override("fill", UI.box(UI.EVIL, 11, Color(), 0, 0))
		add_child(_boss_bar)
	_pause_btn = UI.button("Pause", _toggle_pause, "dark", 16)
	head.add_child(_pause_btn)
	head.add_child(UI.button("Rückzug", _retreat, "dark", 16))

	# Untere Leiste: Helden + Fähigkeiten
	var bar := UI.hbox(10)
	bar.position = Vector2(16, ARENA_BOTTOM + 8)
	bar.size = Vector2(1248, 118)
	add_child(bar)
	for h in b.heroes:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(150, 112)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var cv := UI.vbox(2)
		card.add_child(cv)
		var top := UI.hbox(4)
		top.add_child(UI.tex_rect(Data.tex(h.def.tex), Vector2(52, 52)))
		var nv := UI.vbox(0)
		nv.add_child(UI.label(h.def.name, 17, UI.INK, false, true))
		nv.add_child(UI.label("%d  ·  %s" % [h.i + 1, h.def.role], 12, UI.SOFT))
		top.add_child(nv)
		cv.add_child(top)
		var hp := ProgressBar.new()
		hp.show_percentage = false
		hp.custom_minimum_size.y = 12
		hp.max_value = 1.0
		hp.step = 0.001
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp.add_theme_stylebox_override("background", UI.box(Color(UI.INK, 0.15), 2, Color(UI.INK, 0.4), 1, 0))
		hp.add_theme_stylebox_override("fill", UI.box(UI.GOOD, 6, Color(), 0, 0))
		cv.add_child(hp)
		var hl := UI.label("", 12, UI.SOFT)
		cv.add_child(hl)
		card.gui_input.connect(_card_input.bind(h.i))
		bar.add_child(card)
		_cards.append({"card": card, "bar": hp, "lbl": hl, "shown": 1.0, "sel": null})
	var sep := Control.new()
	sep.custom_minimum_size.x = 8
	bar.add_child(sep)
	var right := UI.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ab_row = UI.hbox(10)
	right.add_child(_ab_row)
	_tip = UI.label("", 13, Color(1, 1, 1, 0.65), true)
	right.add_child(_tip)
	bar.add_child(right)
	_sel_changed()

	for u in b.heroes:
		_make_vis(u)
	Sfx.music("music_battle")
	_banner(b.enc.name if _boss else "Kampf!", Color.WHITE, 46)

func _on_arena_exit() -> void:
	hover_pos = Vector2(-999, -999)

func _layout_arena() -> void:
	_units.position = _origin()
	var sc := _scale()
	_units.scale = Vector2(sc, sc)

func _scale() -> float:
	return minf(_arena.size.x / BattleEngine.AW, _arena.size.y / BattleEngine.AH) * ZOOM

## Kamera: zeigt einen Ausschnitt um den Kampf-Schwerpunkt, nie über den Arenarand hinaus.
func _origin() -> Vector2:
	var sc := _scale()
	var full := Vector2(BattleEngine.AW, BattleEngine.AH) * sc
	var o := _arena.size / 2.0 - _focus * sc
	for k in 2:
		if full[k] <= _arena.size[k]:
			o[k] = (_arena.size[k] - full[k]) / 2.0
		else:
			o[k] = clampf(o[k], _arena.size[k] - full[k], 0.0)
	return o

## Schwerpunkt aller lebenden Einheiten (Helden zählen doppelt, damit die eigene Gruppe im Bild bleibt).
func _fight_center() -> Vector2:
	var sum := Vector2.ZERO
	var w := 0.0
	for u in b.heroes + b.enemies:
		if u.dead:
			continue
		var k := 2.0 if u.team == "h" else 1.0
		sum += u.pos * k
		w += k
	return sum / w if w > 0.0 else Vector2(BattleEngine.AW, BattleEngine.AH) / 2.0

func _to_arena(p: Vector2) -> Vector2:
	return (p - _origin()) / _scale()

func _to_screen(p: Vector2) -> Vector2:
	return _arena.position + _origin() + p * _scale()

# ------------------------------------------------------------- Darstellung der Einheiten
func _make_vis(u: BattleEngine.Unit) -> Dictionary:
	var tex_name: String = u.def.tex if u.team == "h" else Data.ENEMY_TEX.get(u.kind, "enemy_wasp")
	var t := Data.tex(tex_name)
	var hgt: float = 52.0 if u.team == "h" else UNIT_H.get(u.kind, 40.0)
	var holder := Node2D.new()
	var shadow := Sprite2D.new()
	shadow.texture = UI.radial_tex()
	shadow.modulate = Color(0, 0, 0, 0.35)
	shadow.scale = Vector2(u.r * 2.6 / 128.0, u.r * 1.0 / 128.0)
	holder.add_child(shadow)
	var s := Sprite2D.new()
	s.texture = t
	s.centered = false
	var base_scale := 1.0
	if t:
		base_scale = hgt / t.get_height()
		s.offset = Vector2(-t.get_width() / 2.0, -t.get_height())
	s.scale = Vector2(base_scale, base_scale)
	var m := ShaderMaterial.new()
	m.shader = FLASH_SHADER
	s.material = m
	holder.add_child(s)
	_units.add_child(holder)
	var v := {"node": holder, "spr": s, "mat": m, "base": base_scale, "flash": 0.0, "lunge": Vector2.ZERO,
		"squash": 0.0, "born": 0.0, "dead_t": 0.0, "hgt": hgt, "fly": u.kind in ["wasp", "mothling", "moth"]}
	_vis[u.get_instance_id()] = v
	return v

func _vis_of(u: BattleEngine.Unit) -> Dictionary:
	var id := u.get_instance_id()
	if not _vis.has(id):
		return _make_vis(u)
	return _vis[id]

func _sync_units(dt: float) -> void:
	var all: Array = []
	all.append_array(b.heroes)
	all.append_array(b.enemies)
	for u in all:
		var v := _vis_of(u)
		var node: Node2D = v.node
		var s: Sprite2D = v.spr
		v.born += dt
		v.flash = maxf(0.0, v.flash - dt * 6.0)
		v.squash = lerpf(v.squash, 0.0, 1.0 - exp(-dt * 12.0))
		v.lunge = v.lunge.lerp(Vector2.ZERO, 1.0 - exp(-dt * 10.0))
		var p: Vector2 = u.pos
		if u.team == "e" and v.born < 0.7:
			p = u.spawn_from.lerp(u.pos, ease(v.born / 0.7, 0.3))
		node.position = p + v.lunge
		var bob := 0.0
		if v.fly:
			bob = -14.0 + sin(b.t * 6.0 + u.id) * 4.0
		elif u.moving:
			bob = -absf(sin(b.t * 12.0 + u.i)) * 4.0
		s.position = Vector2(0, bob)
		var sq: float = v.squash
		var st: float = v.base
		s.scale = Vector2(st * (1.0 + sq), st * (1.0 - sq))
		s.flip_h = u.face < 0
		(v.mat as ShaderMaterial).set_shader_parameter("flash", v.flash)
		if u.dead:
			v.dead_t += dt
			if u.team == "e":
				var k := clampf(v.dead_t / 0.45, 0, 1)
				node.modulate.a = 1.0 - k
				s.scale *= 1.0 - k * 0.6
				node.visible = k < 1.0
			else:
				s.rotation = lerpf(s.rotation, -PI / 2.0 * u.face, 1.0 - exp(-dt * 10.0))
				node.modulate = Color(0.7, 0.7, 0.8, 0.5)
		else:
			node.modulate = Color(1, 1, 1, minf(1.0, v.born * 8.0))

# ------------------------------------------------------------- Eingabe
func _toggle_pause() -> void:
	paused = not paused
	_pause_btn.text = "Weiter" if paused else "Pause"

func _retreat() -> void:
	_end("flee")

func _card_input(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_select(i)

func _select(i: int) -> void:
	if sel == i:
		return
	sel = i
	Sfx.play("click", 1.2, -6.0)
	_sel_changed()
	var c: PanelContainer = _cards[i].card
	Juice.pulse(c, 1.06)

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	match e.physical_keycode:
		KEY_1: _select(0)
		KEY_2: _select(1)
		KEY_3: _select(2)
		KEY_4: _select(3)
		KEY_Q: _cast_idx(0)
		KEY_E: _cast_idx(1)
		KEY_SPACE: _toggle_pause()

func _cast_idx(i: int) -> void:
	if i < _ab_btns.size():
		_cast(_ab_btns[i].id)
		Juice.pulse(_ab_btns[i].btn, 0.9)

func _sel_changed() -> void:
	for c in _ab_row.get_children():
		c.queue_free()
	_ab_btns.clear()
	var h: BattleEngine.Unit = b.heroes[sel]
	var tips := []
	var keys := ["Q", "E"]
	for idx in h.def.ab.size():
		var a: Dictionary = h.def.ab[idx]
		var btn := UI.button("%s   [%s]" % [a.name, keys[idx]], _cast.bind(a.id), "good", 19)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(200, 62)
		btn.clip_contents = true
		var cdv := ColorRect.new()
		cdv.color = Color(0.05, 0.05, 0.1, 0.5)
		cdv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(cdv)
		_ab_row.add_child(btn)
		_ab_btns.append({"btn": btn, "cdv": cdv, "id": a.id, "cd": a.cd, "name": a.name, "key": keys[idx]})
		tips.append("%s – %s" % [a.name, a.tip])
	var extra := " / heilen" if h.def.role == "Heilerin" else ""
	_tip.text = "%s: %s.   Ziehen oder Rechtsklick: angreifen / laufen%s." % [h.def.name, " · ".join(tips), extra]

func _cast(id: String) -> void:
	var h: BattleEngine.Unit = b.heroes[sel]
	var was_queued := h.queued
	if b.cast_ability(sel, id):
		Sfx.play("swing", 0.8, -2.0)
	elif h.queued == id and was_queued != id:
		Sfx.play("click", 0.8, -4.0)
		Juice.popup(self, "vorgemerkt", _to_screen(h.pos) + Vector2(0, -90), UI.WARM, 18, 30.0)

func _hit_enemy(p: Vector2) -> BattleEngine.Unit:
	for e in b.alive_enemies():
		var hgt: float = UNIT_H.get(e.kind, 40.0)
		var c := e.pos - Vector2(0, hgt * 0.45 + (14.0 if e.kind in ["wasp", "mothling", "moth"] else 0.0))
		if p.distance_to(c) <= maxf(e.r + 12.0, hgt * 0.5):
			return e
	return null

func _hit_ally(p: Vector2, except: int) -> BattleEngine.Unit:
	for h in b.alive_heroes():
		if h.i != except and p.distance_to(h.pos - Vector2(0, 22)) < 28.0:
			return h
	return null

func _hit_hero(p: Vector2) -> BattleEngine.Unit:
	var hit: BattleEngine.Unit = null
	var bd := 32.0
	for h in b.alive_heroes():
		var d := h.pos.distance_to(p + Vector2(0, 22))
		if d < bd:
			bd = d
			hit = h
	return hit

func _command(hi: int, p: Vector2) -> void:
	if b.heroes[hi].dead:
		return
	var en := _hit_enemy(p)
	var al := _hit_ally(p, hi)
	if en:
		b.cmd_attack(hi, en)
		rings.append({"pos": en.pos, "r": en.r + 10.0, "age": 0.0, "col": UI.EVIL})
		Sfx.play("click", 0.9, -4.0)
	elif al:
		b.cmd_support(hi, al)
		rings.append({"pos": al.pos, "r": 22.0, "age": 0.0, "col": UI.GOOD})
		Sfx.play("click", 1.1, -4.0)
	else:
		b.cmd_move(hi, p)
		rings.append({"pos": p, "r": 14.0, "age": 0.0, "col": UI.SKY})
		Sfx.play("click", 1.0, -6.0)

func _arena_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hover_pos = _to_arena(e.position)
		if drag != null:
			drag.pos = hover_pos
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		_command(sel, _to_arena(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var p := _to_arena(e.position)
		if e.pressed:
			var hit := _hit_hero(p)
			if hit:
				_select(hit.i)
			drag = {"hi": hit.i if hit else -1, "start": p, "pos": p}
		elif drag != null:
			var d: Dictionary = drag
			drag = null
			if d.hi >= 0 and p.distance_to(d.start) < 14.0:
				return
			if d.hi < 0 and p.distance_to(d.start) < 6.0:
				if _hit_enemy(p):  # Klick auf Gegner = ausgewählter Held greift an
					_command(sel, p)
				return
			_command(d.hi if d.hi >= 0 else sel, p)

# ------------------------------------------------------------- Ablauf
func _process(dt: float) -> void:
	var rdt := minf(dt, 0.05)
	if not paused and b.done == "":
		b.tick(rdt)
	_consume_events()
	_sync_units(rdt)
	for x in rings:
		x.age += rdt
	for x in shots:
		x.age += rdt
	rings = rings.filter(func(x): return x.age < 0.45)
	shots = shots.filter(func(x): return x.age < x.dur)
	_arena.position = Vector2(0, ARENA_TOP) + _shake.update(rdt)
	_focus = _focus.lerp(_fight_center(), 1.0 - exp(-rdt * 2.5))
	_layout_arena()
	for h in b.heroes:
		var c: Dictionary = _cards[h.i]
		var frac := h.hp / h.max_hp
		c.shown = lerpf(c.shown, frac, 1.0 - exp(-rdt * 8.0))
		c.bar.value = c.shown
		var fill: StyleBoxFlat = c.bar.get_theme_stylebox("fill")
		fill.bg_color = UI.GOOD if frac > 0.35 else UI.ROSE
		var status := []
		if h.dead:
			status.append("besiegt")
		if h.taunt > 0:
			status.append("Spott")
		if not h.dots.is_empty():
			status.append("vergiftet")
		if h.queued != "":
			status.append("⏳")
		c.lbl.text = "%d / %d  %s" % [roundi(h.hp), roundi(h.max_hp), " · ".join(status)]
		c.card.modulate.a = 0.45 if h.dead else 1.0
		var selected := h.i == sel
		if c.get("sel", null) != selected:
			c.sel = selected
			c.card.add_theme_stylebox_override("panel", UI.paper_box(8, Color("#9a6b00") if selected else Color(UI.INK, 0.3), 3 if selected else 1))
	var sh: BattleEngine.Unit = b.heroes[sel]
	for a in _ab_btns:
		var cdv := maxf(0.0, sh.cd.get(a.id, 0.0))
		var btn: Button = a.btn
		a.cdv.size = Vector2(btn.size.x * cdv / a.cd, btn.size.y)
		btn.modulate = Color(0.7, 0.7, 0.75) if (cdv > 0 or sh.dead) else Color.WHITE
		btn.text = ("⏳ " if sh.queued == a.id else "") + "%s   [%s]" % [a.name, a.key]
		var key: String = str(sel) + a.id
		var ready := cdv <= 0.0
		if ready and not _ready_flags.get(key, true):
			Juice.pulse(btn, 1.08)
			Sfx.play("tick", 1.6, -8.0)
		_ready_flags[key] = ready
	if _boss_bar and _boss:
		_boss_bar.value = lerpf(_boss_bar.value, _boss.hp / _boss.max_hp, 1.0 - exp(-rdt * 6.0))
	_arena.queue_redraw()
	_over.queue_redraw()
	if b.done != "" and _end_t < 0:
		_end_t = 0.0
		_on_done(b.done)

func _on_done(res: String) -> void:
	if res == "win":
		Sfx.play("win", 1.0, 0.0, 0.0)
		_banner("Sieg!", UI.GOLD, 72)
		Engine.time_scale = 0.35
		await get_tree().create_timer(0.7, true, false, true).timeout
		Engine.time_scale = 1.0
	else:
		Sfx.play("lose", 1.0, 0.0, 0.0)
		_banner("Niederlage", UI.ROSE, 64)
	await get_tree().create_timer(1.1, true, false, true).timeout
	_end(res)

func _end(res: String) -> void:
	if _finished:
		return
	_finished = true
	Engine.time_scale = 1.0
	ended.emit(res)

func _banner(text: String, col: Color, size: int) -> void:
	var l := UI.label(text, size, col, false, true)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.1, 0.95))
	l.add_theme_constant_override("outline_size", 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1280, size * 1.5)
	l.position = Vector2(0, 250)
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2(2.2, 2.2)
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var tw := l.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 0.15)
	tw.tween_interval(0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)

func _snd(name: String, pitch: float = 1.0, vol: float = 0.0, gap: float = 0.05) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _snd_t.get(name, -1.0) < gap:
		return
	_snd_t[name] = now
	Sfx.play(name, pitch, vol, 0.12)

func _consume_events() -> void:
	for x in b.events:
		var sp := _to_screen(x.pos)
		match x.k:
			"swing":
				var u: BattleEngine.Unit = x.u
				var t: BattleEngine.Unit = x.t
				var v := _vis_of(u)
				var dir := (t.pos - u.pos).normalized()
				var melee: bool = (u.team == "h" and u.def.range < 50) or (u.team == "e" and u.reach_range < 50)
				v.lunge = dir * (14.0 if melee else 4.0)
				v.squash = -0.12
				if melee:
					_snd("swing", 1.0, -10.0, 0.08)
			"dmg":
				var v := _vis_of(x.u)
				v.flash = 1.0
				v.squash = 0.18
				var big: bool = x.get("big", false)
				Juice.popup(self, str(x.v), sp + Vector2(randf_range(-12, 12), -10), Color("#fff1c9") if big else Color("#f2e6ff"), 30 if big else 22, 50.0, 0.75)
				if big:
					_snd("hit_heavy", 1.0, -2.0, 0.03)
					_shake.add(0.3)
					Juice.hitstop(get_tree(), 0.05, 0.1)
				else:
					_snd("hit", 1.0, -8.0)
			"hdmg":
				var v := _vis_of(x.u)
				v.flash = 0.8
				v.squash = 0.15
				var big: bool = x.get("big", false)
				Juice.popup(self, "-%d" % x.v, sp, Color("#ff8a8a"), 30 if big else 20, 45.0, 0.75)
				_snd("hit", 0.75, -6.0)
				if big:
					_shake.add(0.5)
			"dot":
				Juice.popup(self, "-%d" % x.v, sp, Color("#d8a0ff"), 18, 40.0, 0.7)
			"heal":
				Juice.popup(self, "+%d" % x.v, sp + Vector2(randf_range(-10, 10), 0), Color("#8af0b6"), 22, 50.0, 0.8)
				_snd("heal", 1.0, -12.0, 0.25)
				var hu: BattleEngine.Unit = x.u
				_puff(hu.pos - Vector2(0, 20), Color("#8af0b6"), 10, 60.0, -80.0)
			"txt":
				Juice.popup(self, x.s, sp, Color("#d8a0ff") if x.s == "Gift!" else UI.GOLD, 26, 60.0, 1.1)
			"ring":
				rings.append({"pos": x.pos, "r": float(x.v), "age": 0.0, "col": UI.GOOD if x.get("heal", false) else Color("#f0b36a"), "grow": true})
				_snd("hit_heavy", 1.3, -6.0)
				_shake.add(0.2)
			"boom":
				rings.append({"pos": x.pos, "r": float(x.v), "age": 0.0, "col": UI.EVIL, "grow": true, "fill": true})
				Sfx.play("boom")
				_shake.add(0.85)
				Juice.hitstop(get_tree(), 0.09, 0.05)
				_puff(x.pos, Color(0.6, 0.2, 0.9), 30, 220.0, 0.0)
			"warn":
				Sfx.play("warn", 1.0, -4.0)
			"shot":
				shots.append({"pos": x.pos, "to": x.to, "age": 0.0, "dur": 0.16, "e": x.get("e", false)})
			"die":
				var u: BattleEngine.Unit = x.u
				if u.team == "e":
					Sfx.play("death", 1.0 if u.boss else 1.4, -2.0)
					_puff(u.pos - Vector2(0, 20), Color(0.45, 0.1, 0.7), 60 if u.boss else 24, 160.0, -40.0)
					_shake.add(0.9 if u.boss else 0.15)
				else:
					Sfx.play("lose", 1.6, -8.0)
	b.events.clear()

func _puff(p: Vector2, col: Color, amount: int, speed: float, gravity: float) -> void:
	var cp := CPUParticles2D.new()
	cp.amount = amount
	cp.lifetime = 0.8
	cp.one_shot = true
	cp.explosiveness = 0.9
	cp.texture = UI.radial_tex()
	cp.scale_amount_min = 0.05
	cp.scale_amount_max = 0.18
	cp.spread = 180.0
	cp.initial_velocity_min = speed * 0.3
	cp.initial_velocity_max = speed
	cp.damping_min = speed * 0.5
	cp.damping_max = speed
	cp.gravity = Vector2(0, gravity)
	var g := Gradient.new()
	g.set_color(0, Color(col.lightened(0.4), 0.9))
	g.set_color(1, Color(col, 0))
	cp.color_ramp = g
	cp.position = p
	cp.z_index = 5
	_units.add_child(cp)
	cp.emitting = true
	cp.finished.connect(cp.queue_free)

# ------------------------------------------------------------- Zeichnen
func _draw_arena() -> void:
	var c := _arena
	var sc := _scale()
	var o := _origin()
	var rect := Rect2(o, Vector2(BattleEngine.AW, BattleEngine.AH) * sc)
	if _bg_tex:
		c.draw_texture_rect_region(_bg_tex, rect, Rect2(Vector2.ZERO, rect.size * 0.8), _bg_tint)
	else:
		c.draw_rect(rect, Color("#a5b8a8"))
	c.draw_texture_rect(UI.radial_tex(), rect.grow(rect.size.x * 0.3), false, Color(1, 0.95, 0.8, 0.12))
	for k in 10:  # dunkle Ränder
		var a := 0.12 * (10 - k) / 10.0
		var edge := Color(0.05, 0.03, 0.08, a)
		c.draw_rect(Rect2(rect.position + Vector2(0, k * 6), Vector2(rect.size.x, 6)), edge)
		c.draw_rect(Rect2(rect.position + Vector2(k * 6, 0), Vector2(6, rect.size.y)), edge)
		c.draw_rect(Rect2(Vector2(rect.end.x - k * 6 - 6, rect.position.y), Vector2(6, rect.size.y)), edge)
		c.draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - k * 6 - 6), Vector2(rect.size.x, 6)), edge)
	# Telegraphen
	for tl in b.teles:
		var p: float = 1.0 - tl.t / tl.max
		var cp: Vector2 = o + tl.pos * sc
		var blink := 0.25 * sin(b.t * 18.0) if p > 0.7 else 0.0
		c.draw_circle(cp, tl.r * sc, Color(0.69, 0.15, 1, 0.14 + p * 0.1))
		c.draw_circle(cp, tl.r * p * sc, Color(0.69, 0.15, 1, 0.22 + blink))
		_dashed_circle(c, cp, tl.r * sc, Color(0.85, 0.5, 1.0), 3.0, b.t * 0.8)
		var lbl: String = tl.name + "!"
		var f := UI.font_head()
		var w := f.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var lp := cp - Vector2(w / 2, (tl.r + 8) * sc)
		c.draw_string_outline(f, lp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0.1, 0.02, 0.15))
		c.draw_string(f, lp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#f0d4ff"))
	# Auswahl und Befehle am Boden
	for h in b.heroes:
		if h.dead:
			continue
		var hp: Vector2 = o + h.pos * sc
		if h.i == sel:
			c.draw_set_transform(hp, 0, Vector2(1, 0.42))
			c.draw_arc(Vector2.ZERO, (h.r + 12) * sc, 0, TAU, 40, Color(UI.GOLD, 0.75 + 0.25 * sin(b.t * 6.0)), 4.0, true)
			c.draw_set_transform_matrix(Transform2D.IDENTITY)
		var cm: Dictionary = h.cmd
		var lc := Color(0, 0, 0, 0)
		var to := hp
		if cm.t == "attack" and not cm.target.dead:
			lc = Color(0.75, 0.35, 1, 0.55)
			to = o + cm.target.pos * sc
		elif cm.t == "support" and not cm.target.dead:
			lc = Color(0.45, 0.85, 0.65, 0.7)
			to = o + cm.target.pos * sc
		elif cm.t == "move":
			lc = Color(0.6, 0.8, 1.0, 0.6)
			to = o + cm.p * sc
			c.draw_circle(to, 5, lc)
		if lc.a > 0 and (h.i == sel or cm.t == "move"):
			c.draw_dashed_line(hp, to, lc, 2.0, 8.0, true, true)
	var sel_h: BattleEngine.Unit = b.heroes[sel]
	if sel_h.cmd.t == "attack" and not sel_h.cmd.target.dead:
		var tu: BattleEngine.Unit = sel_h.cmd.target
		c.draw_set_transform(o + tu.pos * sc, b.t * 1.5, Vector2(1, 0.45))
		for k in 4:
			var a0 := k * TAU / 4.0
			c.draw_arc(Vector2.ZERO, (tu.r + 10) * sc, a0, a0 + 0.9, 10, UI.EVIL, 4.0, true)
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
	var he := _hit_enemy(hover_pos)
	if he:
		c.draw_set_transform(o + he.pos * sc, 0, Vector2(1, 0.45))
		c.draw_arc(Vector2.ZERO, (he.r + 8) * sc, 0, TAU, 32, Color(1, 1, 1, 0.5), 2.0, true)
		c.draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_over() -> void:
	var c := _over
	var sc := _scale()
	var o := _origin()
	for u in b.alive_enemies():
		if u.boss:
			continue
		var v := _vis_of(u)
		var top: Vector2 = o + u.pos * sc - Vector2(0, (float(v.hgt) + (18.0 if v.fly else 4.0)) * sc)
		var w := 36.0 * sc
		c.draw_rect(Rect2(top.x - w / 2 - 1, top.y - 1, w + 2, 7), Color(0.05, 0.02, 0.08, 0.7))
		c.draw_rect(Rect2(top.x - w / 2, top.y, w * u.hp / u.max_hp, 5), UI.EVIL.lightened(0.2))
	for h in b.alive_heroes():
		var top: Vector2 = o + h.pos * sc - Vector2(0, 62.0 * sc)
		var w := 40.0 * sc
		c.draw_rect(Rect2(top.x - w / 2 - 1, top.y - 1, w + 2, 7), Color(0.05, 0.05, 0.08, 0.6))
		c.draw_rect(Rect2(top.x - w / 2, top.y, w * h.hp / h.max_hp, 5), UI.GOOD if h.hp / h.max_hp > 0.35 else UI.ROSE)
		if h.taunt > 0:
			c.draw_arc(o + h.pos * sc - Vector2(0, 26 * sc), 30 * sc, 0, TAU, 32, Color(UI.GOLD, 0.35 + 0.2 * sin(b.t * 8)), 3.0, true)
		if not h.dots.is_empty():
			c.draw_circle(top + Vector2(w / 2 + 8, 2), 5, Color(0.7, 0.3, 1.0, 0.8 + 0.2 * sin(b.t * 10)))
	for s in shots:
		var k: float = s.age / s.dur
		var a: Vector2 = o + s.pos * sc
		var bpos: Vector2 = o + s.to * sc
		var p := a.lerp(bpos, k)
		var col := Color(0.8, 0.4, 1.0) if s.e else Color(1, 0.95, 0.75)
		c.draw_line(a.lerp(bpos, maxf(0.0, k - 0.3)), p, Color(col, 0.5), 3.0, true)
		c.draw_circle(p, 5.0, col)
	for r in rings:
		var p: float = r.age / 0.45
		var rr: float = r.r * (0.4 + 0.6 * ease(p, 0.3)) if r.get("grow", false) else r.r * (1.0 + p * 0.6)
		var col: Color = r.col
		if r.get("fill", false):
			c.draw_circle(o + r.pos * sc, r.r * sc, Color(col, maxf(0, 0.45 * (1 - p))))
		c.draw_arc(o + r.pos * sc, rr * sc, 0, TAU, 48, Color(col, maxf(0, 1 - p)), 4.0, true)
	if drag != null and drag.hi >= 0:
		var h: BattleEngine.Unit = b.heroes[drag.hi]
		var en := _hit_enemy(drag.pos)
		var al := _hit_ally(drag.pos, h.i)
		var col := UI.EVIL if en else (UI.GOOD if al else Color("#9cc8f0"))
		var a: Vector2 = o + (h.pos - Vector2(0, 20)) * sc
		var e: Vector2 = o + drag.pos * sc
		if a.distance_to(e) > 12.0:
			c.draw_dashed_line(a, e, col, 4.0, 10.0, true, true)
			var dir := (e - a).normalized()
			c.draw_colored_polygon(PackedVector2Array([e + dir * 10, e - dir * 8 + dir.orthogonal() * 9, e - dir * 8 - dir.orthogonal() * 9]), col)
	if paused:
		var rect := Rect2(o, Vector2(BattleEngine.AW, BattleEngine.AH) * sc)
		c.draw_rect(rect, Color(0, 0, 0, 0.4))
		var f := UI.font_head()
		var w := f.get_string_size("Pause", HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x
		c.draw_string(f, rect.get_center() - Vector2(w / 2, -18), "Pause", HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color.WHITE)

func _dashed_circle(c: CanvasItem, center: Vector2, r: float, col: Color, width: float, rot: float = 0.0) -> void:
	var n := 32
	for k in n:
		if k % 2 == 0:
			c.draw_arc(center, r, rot + k * TAU / n, rot + (k + 1) * TAU / n, 4, col, width, true)
