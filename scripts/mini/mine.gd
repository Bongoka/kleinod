class_name MineGame
extends MiniGame
## Erz abbauen.
## Rechts liegt der Querschnitt eines Vorkommens: Gestein, Erzadern und Edelsteine, die durch den Stein
## schimmern. Kiesel steht links mit der Spitzhacke. Halten = ausholen (je länger, desto wuchtiger),
## loslassen = zuschlagen, die Maushöhe bestimmt die Stelle.
## Ein wuchtiger Schlag räumt viel Gestein weg, die Erschütterung zerbricht aber Edelsteine in der Nähe.
## Leichte Schläge kommen kaum voran, holen aber Steine heil heraus. Beim Ausholen zeigt ein Kreis die
## Wucht, und jeder Stein im Kreis zittert: orange = bekommt einen Sprung, rot = zerspringt.
## Ein freigelegter Stein, ganz leicht angetippt, springt heil heraus.

signal mined(result: Dictionary)

const CELL := 26.0
const COLS := 18
const ROWS := 14
const LIGHT := 0.22              # bis zu dieser Wucht gilt ein Schlag als „sanft“
const CHARGE_TIME := 1.25

## Vorgaben aus der Welt: kind (eisen | silber | gem), zone (A | B), types (Steinarten), practice
var deposit := {"kind": "eisen", "zone": "A", "types": ["rubin", "topas", "smaragd"], "practice": true}

var cells: Array = []            # cells[r][c] = {t: 0 leer | 1 Stein | 2 Erz | 3 Edelstein | 4 Splitter, hp, g}
var gems: Array = []             # {type, cells:[Vector2i], tough, cracks, state: in|out|broken, size}
var origin := Vector2(700, 180)
var power := 0.0
var charging := false
var aim := Vector2(700, 360)
var _impact := Vector2i(-1, -1)
var _swing := 0.0                # >0: Hacke saust nach unten (Anzeige)
var _hero_x := 440.0
var ore := 0
var got: Array = []              # herausgeholte Rohsteine (Dicts)
var broken := 0
var _done := false
var _granted := false
var _parts: Array = []           # Staub, Splitter, fliegende Erzbrocken
var _rng := RandomNumberGenerator.new()
var _lbl_time: Label
var _lbl_ore: Label
var _pouch: HBoxContainer
var tex_rock: Texture2D
var tex_hero: Texture2D
var tex_pick: Texture2D
var tex_ore: Texture2D
var _risk_any := 0

func _init() -> void:
	super()
	game_id = "abbauen"
	title = "Erz abbauen"
	bg_path = "res://assets/bg/quarry.jpg"
	cozy = true

func metal() -> String:
	return "silber" if deposit.zone == "B" else "eisen"

func _build() -> void:
	if deposit.zone == "B":
		bg_path = "res://assets/bg/cavemine.jpg"
		var bg: TextureRect = get_child(0)
		if ResourceLoader.exists(bg_path):
			bg.texture = load(bg_path)
	tex_rock = load("res://assets/tex/rock.png") if ResourceLoader.exists("res://assets/tex/rock.png") else null
	tex_hero = Data.tex("maus_work")
	tex_pick = Data.tex("obj_pickaxe")
	tex_ore = Data.tex("ore_" + metal())
	hud_label(Vector2(24, 18), 26).text = title + ("  (Übung)" if deposit.practice else "")
	_lbl_time = hud_label(Vector2(24, 58), 18)
	var row := UI.hbox(6)
	row.position = Vector2(24, 88)
	hud.add_child(row)
	row.add_child(UI.tex_rect(tex_ore, Vector2(40, 34)))
	_lbl_ore = hud_label(Vector2.ZERO, 22)
	_lbl_ore.reparent(row)
	_pouch = UI.hbox(4)
	_pouch.position = Vector2(24, 132)
	hud.add_child(_pouch)
	var h := hud_label(Vector2(24, 676), 16)
	h.text = "Halten = ausholen · Loslassen = zuschlagen · Maus hoch/runter = zielen · Esc = gehen"

# ------------------------------------------------------------------ Vorkommen erzeugen
func _begin() -> void:
	_rng.randomize()
	cells.clear()
	gems.clear()
	_inside_cache.clear()
	got.clear()
	ore = 0
	broken = 0
	_done = false
	_granted = false
	var cx := (COLS - 1) / 2.0
	var cy := (ROWS - 1) / 2.0
	var ph := _rng.randf() * TAU
	for r in ROWS:
		var line := []
		for c in COLS:
			var dx := (c - cx) / (COLS / 2.0)
			var dy := (r - cy) / (ROWS / 2.0)
			var ang := atan2(dy, dx)
			var edge := 1.0 + 0.12 * sin(ang * 3.0 + ph) + 0.07 * sin(ang * 5.0 - ph * 2.0)
			var inside := dx * dx + dy * dy < edge * edge * 0.92
			var hard := _rng.randf() < 0.3
			_inside_cache[Vector2i(c, r)] = inside
			line.append({"t": 1 if inside else 0, "hp": (2.0 if hard else 1.0) if inside else 0.0, "g": -1, "hard": hard})
		cells.append(line)
	# Erzadern: kleine Zufallswege
	var veins := 4 if deposit.kind != "gem" else 2
	for v in veins:
		var p := Vector2i(_rng.randi_range(3, COLS - 2), _rng.randi_range(2, ROWS - 3))
		for k in _rng.randi_range(5, 9):
			if _solid(p) and cells[p.y][p.x].t == 1:
				cells[p.y][p.x].t = 2
				cells[p.y][p.x].hp = 2.0
			p += [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)][_rng.randi() % 5]
	# Edelsteine: Klumpen aus 2–6 Zellen, nicht direkt am linken Rand
	var n_gems := 5 if deposit.kind == "gem" else 3
	var tries := 0
	while gems.size() < n_gems and tries < 300:
		tries += 1
		var seed := Vector2i(_rng.randi_range(4, COLS - 3), _rng.randi_range(2, ROWS - 3))
		if not _solid(seed) or cells[seed.y][seed.x].t == 3 or _near_gem(seed, 2):
			continue
		var size := _rng.randi_range(2, 6) if deposit.kind != "gem" else _rng.randi_range(3, 6)
		var gcells := [seed]
		var guard := 0
		while gcells.size() < size and guard < 40:
			guard += 1
			var base: Vector2i = gcells[_rng.randi() % gcells.size()]
			var q: Vector2i = base + [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][_rng.randi() % 4]
			if _solid(q) and cells[q.y][q.x].t != 3 and not q in gcells and q.x >= 3:
				gcells.append(q)
		var gi := gems.size()
		for q in gcells:
			cells[q.y][q.x].t = 3
			cells[q.y][q.x].g = gi
		var types: Array = deposit.types
		gems.append({"type": types[_rng.randi() % types.size()], "cells": gcells, "tough": _rng.randf_range(0.4, 0.62),
			"cracks": 0, "state": "in", "size": gcells.size(), "seed": _rng.randi()})
	_hero_x = 440.0
	power = 0.0
	charging = false
	_update_hud()

func _near_gem(p: Vector2i, d: int) -> bool:
	for g in gems:
		for q in g.cells:
			if absi(q.x - p.x) <= d and absi(q.y - p.y) <= d:
				return true
	return false

func _in(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < COLS and p.y < ROWS

func _solid(p: Vector2i) -> bool:
	return _in(p) and int(cells[p.y][p.x].t) != 0

func _cell_center(p: Vector2i) -> Vector2:
	return origin + (Vector2(p) + Vector2(0.5, 0.5)) * CELL

## Freigelegt = grenzt an die gegrabene Höhlung oder liegt vorn an der Abbaukante (links offen).
## Der äußere Rand oben/unten/rechts zählt nicht: dort schaut der Stein nur durch die Kruste.
func _exposed(g: Dictionary) -> bool:
	for q in g.cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = q + d
			if _solid(n):
				continue
			if _orig_inside(n) or d == Vector2i(-1, 0):
				return true
	return false

## Liegt der Stein ganz frei (kein Gestein mehr drumherum), fällt er von allein heraus.
func _free(g: Dictionary) -> bool:
	for q in g.cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = q + d
			if _solid(n) and int(cells[n.y][n.x].g) != gems.find(g):
				return false
	return true

# ------------------------------------------------------------------ Zielen
## Erste feste Zelle in der Zeile unter der Maus (von links aus gesehen), sonst die nächste Zeile.
func _find_impact() -> Vector2i:
	var row := clampi(int((aim.y - origin.y) / CELL), 0, ROWS - 1)
	for off in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8, -8, 9, -9, 10, -10, 11, -11, 12, -12, 13, -13]:
		var r: int = row + off
		if r < 0 or r >= ROWS:
			continue
		for c in COLS:
			if _solid(Vector2i(c, r)):
				return Vector2i(c, r)
	return Vector2i(-1, -1)

func _radius(p: float) -> float:
	return 0.7 + p * 3.3

## Was ein Schlag mit Wucht p an jedem Stein anrichten würde: 0 nichts, 1 Sprung, 2 zerspringt, 3 springt heil heraus.
func _gem_risk(g: Dictionary, p: float, at: Vector2i) -> int:
	if g.state != "in" or at.x < 0:
		return 0
	var r := _radius(p)
	var dmin := 99.0
	var direct := false
	for q in g.cells:
		dmin = minf(dmin, Vector2(q).distance_to(Vector2(at)))
		if q == at:
			direct = true
	var stress := p * clampf(1.25 - dmin / (r + 1.0), 0.0, 1.25)
	if direct:
		if p < LIGHT and _exposed(g):
			return 3
		stress = maxf(stress, p * 1.5 + 0.1)
	if stress >= g.tough or (stress >= g.tough * 0.5 and g.cracks >= 2):
		return 2
	if stress >= g.tough * 0.5:
		return 1
	return 0

# ------------------------------------------------------------------ Eingabe
func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		aim = ev.position
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		aim = ev.position
		_hold(ev.pressed)

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo and ev.keycode == KEY_SPACE:
		_hold(ev.pressed)

func _hold(down: bool) -> void:
	if _done:
		return
	if down and not charging and _swing <= 0.0:
		charging = true
		power = 0.0
	elif not down and charging:
		charging = false
		_strike(power)

# ------------------------------------------------------------------ Schlag
func _strike(p: float) -> void:
	var at := _find_impact()
	if at.x < 0:
		return
	_swing = 0.12
	var center := Vector2(at)
	var r := _radius(p)
	var dmg_c := 1.4 + p * 4.0
	# zuerst die Edelsteine (mit dem Zustand vor dem Schlag)
	for g in gems:
		match _gem_risk(g, p, at):
			3: _extract(g)
			2: _shatter(g)
			1:
				g.cracks += 1
				Sfx.play("gem_crack", _rng.randf_range(0.9, 1.2), -2.0)
				for q in g.cells:
					_spark(_cell_center(q), Data.GEM_TYPES[g.type].color, 3)
	# dann Gestein und Erz
	var removed := 0
	for rr in range(maxi(0, at.y - 5), mini(ROWS, at.y + 6)):
		for cc in range(maxi(0, at.x - 5), mini(COLS, at.x + 6)):
			var cell: Dictionary = cells[rr][cc]
			var t := int(cell.t)
			if t == 0 or t == 3:
				continue
			var d := Vector2(cc, rr).distance_to(center)
			if d > r + 0.5:
				continue
			cell.hp = float(cell.hp) - dmg_c * (1.0 - d / (r + 0.8))
			if float(cell.hp) <= 0.0:
				_remove(Vector2i(cc, rr))
				removed += 1
	# Rückmeldung
	var hit_pos := _cell_center(at) - Vector2(CELL * 0.5, 0)
	if p < LIGHT:
		Sfx.play("pick_light", _rng.randf_range(0.95, 1.15), -4.0)
	else:
		Sfx.play("pick_heavy", 1.25 - p * 0.4, -10.0 + p * 10.0)
		if p > 0.7:
			Juice.hitstop(get_tree(), 0.05)
	shake(0.05 + p * p * 0.55)
	for k in 4 + int(p * 20):
		_parts.append({"p": hit_pos, "v": Vector2(_rng.randf_range(-260, -40), _rng.randf_range(-260, 60)) * (0.5 + p),
			"t": 0.0, "life": _rng.randf_range(0.4, 0.9), "c": Color("#8a7a68").lerp(Color("#d8cbb6"), _rng.randf()), "s": _rng.randf_range(2.0, 4.5)})
	# frei liegende Steine fallen von selbst heraus
	for g in gems:
		if g.state == "in" and _free(g):
			_extract(g)
	_check_done()
	_update_hud()

func _remove(p: Vector2i) -> void:
	var cell: Dictionary = cells[p.y][p.x]
	if int(cell.t) == 2:
		ore += 1
		var col: Color = Data.METALS[metal()].color
		_parts.append({"p": _cell_center(p), "v": Vector2.ZERO, "t": 0.0, "life": 0.7, "c": col, "s": 7.0, "fly": Vector2(44, 105)})
	cell.t = 0
	cell.hp = 0.0

func _shatter(g: Dictionary) -> void:
	g.state = "broken"
	broken += 1
	var col: Color = Data.GEM_TYPES[g.type].color
	for q in g.cells:
		cells[q.y][q.x].t = 4      # graue Splitter bleiben im Gestein
		cells[q.y][q.x].hp = 0.5
		cells[q.y][q.x].g = -1
		for k in 7:
			_parts.append({"p": _cell_center(q), "v": Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(80, 300),
				"t": 0.0, "life": _rng.randf_range(0.5, 1.0), "c": col.lightened(0.3), "s": _rng.randf_range(2.0, 5.0), "shard": true})
	Sfx.play("gem_shatter", _rng.randf_range(0.95, 1.1), 0.0)
	shake(0.3)

func _extract(g: Dictionary) -> void:
	g.state = "out"
	var center := Vector2.ZERO
	for q in g.cells:
		center += _cell_center(q)
		cells[q.y][q.x].t = 0
		cells[q.y][q.x].g = -1
	center /= float(g.cells.size())
	var st := _make_stone(g)
	got.append(st)
	var icon := GemIcon.make(st, 40.0 + g.size * 4.0)
	_pouch.add_child(icon)
	icon.pivot_offset = icon.custom_minimum_size / 2.0
	icon.scale = Vector2(0.2, 0.2)
	icon.create_tween().tween_property(icon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spark(center, Color(1, 1, 0.9), 16)
	Sfx.play("gem_pop", 1.0 + (6 - g.size) * 0.05, -2.0)
	popup(("✦" if g.cracks == 0 else "✧"), center + Vector2(-12, -40), Data.GEM_TYPES[g.type].color.lightened(0.4), 34)

## Rohstein aus dem Klumpen: größer = mehr Karat, jeder Sprung kerbt den Stein ein.
func _make_stone(g: Dictionary) -> Dictionary:
	var lo := 1 if deposit.zone == "A" else 2
	var grade := lo + (1 if g.size >= 5 else 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(g.seed)
	var rough := Data.gen_rough(grade, rng.randi())
	var radii: Array = rough.R
	var k := 0.82 + 0.06 * float(g.size)
	for i in radii.size():
		radii[i] = float(radii[i]) * k
	for c in int(g.cracks):
		var at := rng.randi_range(0, 359)
		for d in range(-24, 25):
			var i := posmod(at + d, 360)
			radii[i] = float(radii[i]) * (1.0 - 0.2 * cos(d / 24.0 * PI * 0.5))
	var st := {"type": g.type, "grade": grade, "shape": Data.TIER_SHAPES[clampi(grade, 1, 3)].pick_random(), "R": radii, "cracks": int(g.cracks)}
	return st

func _spark(p: Vector2, col: Color, n: int) -> void:
	for k in n:
		_parts.append({"p": p, "v": Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(40, 200), "t": 0.0,
			"life": _rng.randf_range(0.3, 0.7), "c": col, "s": _rng.randf_range(1.5, 3.5), "star": true})

func _check_done() -> void:
	for r in ROWS:
		for c in COLS:
			var t := int(cells[r][c].t)
			if t == 1 or t == 2 or t == 4:
				return
	for g in gems:
		if g.state == "in":
			_extract(g)
	_done = true
	Sfx.play("good", 1.0, -4.0)
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(_show_summary)

# ------------------------------------------------------------------ Ausbeute
func metal_gain() -> int:
	return ceili(ore / 3.0)

func _grant() -> void:
	if _granted:
		return
	_granted = true
	var res := {"metal": metal(), "amount": metal_gain(), "stones": got.duplicate(), "broken": broken, "time": play_t}
	if not deposit.practice:
		Game.s.mats[metal()] = int(Game.s.mats[metal()]) + metal_gain()
		for st in got:
			var real := Game.add_stone(st.type, st.grade)
			real.R = st.R
			real.shape = st.shape
			if st.cracks > 0:
				real.cracks = st.cracks
		Game.save()
	mined.emit(res)

func _show_summary() -> void:
	var v := _sheet(560)
	v.add_child(GrindBench.ink_label("Vorkommen abgebaut", 30, INK, true))
	var row := UI.hbox(8)
	row.add_child(UI.tex_rect(tex_ore, Vector2(48, 40)))
	row.add_child(UI.label("+%d %s" % [metal_gain(), Data.METALS[metal()].name], 22, INK))
	v.add_child(row)
	var gr := UI.hbox(6)
	for st in got:
		gr.add_child(GemIcon.make(st, 48.0))
	if got.is_empty():
		gr.add_child(UI.label("Keine Edelsteine heil herausbekommen.", 16, UI.SOFT, true))
	v.add_child(gr)
	if broken > 0:
		v.add_child(UI.label("%d Edelstein%s zersprungen." % [broken, "" if broken == 1 else "e"], 16, Color("#9a3b2a"), true))
	v.add_child(UI.label("Zeit: %s" % _fmt_time(play_t), 16, INK, true))
	if deposit.practice:
		v.add_child(UI.label("Übung: Die Ausbeute gibt es nur draußen an echten Vorkommen.", 13, UI.SOFT, true))
	var b := UI.button("Weiter", _on_back, "good", 20)
	v.add_child(b)
	if deposit.practice:
		var again := UI.button("Neues Übungsvorkommen", func(): _clear_overlay(); start(), "alt", 16)
		v.add_child(again)

func _fmt_time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

func _on_back() -> void:
	_grant()
	super()

func _on_stop() -> void:
	Sfx.stop_loop("hum_loop")

func _update_hud() -> void:
	_lbl_ore.text = "%d" % ore

# ------------------------------------------------------------------ jedes Frame
func _tick(dt: float) -> void:
	if not _done:
		_lbl_time.text = _fmt_time(play_t)
	if charging:
		power = minf(1.0, power + dt / CHARGE_TIME)
	_swing = maxf(0.0, _swing - dt)
	_impact = _find_impact()
	# Warnton, wenn ein Stein in Gefahr ist
	_risk_any = 0
	if charging:
		for g in gems:
			var rk := _gem_risk(g, power, _impact)
			if rk == 1 or rk == 2:
				_risk_any = maxi(_risk_any, rk)
	if _risk_any > 0:
		Sfx.loop("hum_loop", -14.0 + _risk_any * 3.0, 0.8 + _risk_any * 0.35)
	else:
		Sfx.stop_loop("hum_loop")
	# Kiesel rückt mit der Abbaukante vor
	if _impact.x >= 0:
		var face := _cell_center(_impact).x - CELL * 0.5
		_hero_x = lerpf(_hero_x, clampf(face - 235.0, 360.0, origin.x - 175.0), minf(1.0, dt * 3.0))
	for p in _parts:
		p.t += dt
		if p.has("fly"):
			p.p = p.p.lerp(p.fly, minf(1.0, dt * 6.0))
		else:
			p.v.y += 600.0 * dt
			p.p += p.v * dt
	_parts = _parts.filter(func(p): return p.t < p.life)

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var c := stage
	_draw_cells()
	_draw_preview()
	_draw_hero()
	for p in _parts:
		var a: float = 1.0 - p.t / p.life
		if p.get("star", false):
			var s: float = p.s * 2.0 * a
			c.draw_line(p.p - Vector2(s, 0), p.p + Vector2(s, 0), Color(p.c, a), 2.0)
			c.draw_line(p.p - Vector2(0, s), p.p + Vector2(0, s), Color(p.c, a), 2.0)
		elif p.get("shard", false):
			var s2: float = p.s
			c.draw_colored_polygon(PackedVector2Array([p.p + Vector2(0, -s2), p.p + Vector2(s2 * 0.6, 0), p.p + Vector2(0, s2), p.p + Vector2(-s2 * 0.6, 0)]), Color(p.c, a))
		else:
			c.draw_circle(p.p, p.s, Color(p.c, a))

func _draw_cells() -> void:
	var c := stage
	var t := play_t
	var hollow := Color(0.1, 0.075, 0.06, 0.82)
	for r in ROWS:
		for cc in COLS:
			var cell: Dictionary = cells[r][cc]
			var p := Vector2i(cc, r)
			var rect := Rect2(origin + Vector2(p) * CELL, Vector2(CELL, CELL))
			var tt := int(cell.t)
			if tt == 0:
				if _orig_inside(p):
					c.draw_rect(rect, hollow)
				continue
			# Gestein mit durchgehender Schichtung
			if tex_rock:
				var src := Rect2((Vector2(p) * CELL).posmod(512.0), Vector2(CELL, CELL))
				var mod := Color(0.85, 0.82, 0.78) if cell.hard else Color(1.05, 1.0, 0.95)
				if tt == 4:
					mod = Color(0.75, 0.75, 0.78)
				c.draw_texture_rect_region(tex_rock, rect, src, mod)
			else:
				c.draw_rect(rect, Color("#8c7a66") if not cell.hard else Color("#6e5f50"))
			if float(cell.hp) < (2.0 if cell.hard or tt == 2 else 1.0) and tt != 4:
				c.draw_line(rect.position + Vector2(5, 6), rect.get_center(), Color(0, 0, 0, 0.35), 1.5)
				c.draw_line(rect.get_center(), rect.end - Vector2(6, 8), Color(0, 0, 0, 0.35), 1.5)
			if tt == 2:
				var mc: Color = Data.METALS[metal()].color
				for k in 3:
					var o := Vector2(6 + k * 7, 8 + (k % 2) * 9)
					c.draw_circle(rect.position + o, 4.0, mc.darkened(0.25))
					c.draw_circle(rect.position + o + Vector2(-1, -1), 1.6, Color(1, 1, 1, 0.8))
			elif tt == 4:
				for k in 3:
					c.draw_circle(rect.position + Vector2(6 + k * 7, 10 + (k % 2) * 7), 2.0, Color(0.85, 0.85, 0.9, 0.7))
			# Kante zum Hohlraum dunkler -> Tiefe
			for d in [[Vector2i(-1, 0), Rect2(rect.position, Vector2(3, CELL))], [Vector2i(0, -1), Rect2(rect.position, Vector2(CELL, 3))]]:
				if not _solid(p + d[0]):
					c.draw_rect(d[1], Color(1, 1, 1, 0.12))
			for d in [[Vector2i(1, 0), Rect2(rect.position + Vector2(CELL - 3, 0), Vector2(3, CELL))], [Vector2i(0, 1), Rect2(rect.position + Vector2(0, CELL - 3), Vector2(CELL, 3))]]:
				if not _solid(p + d[0]):
					c.draw_rect(d[1], Color(0, 0, 0, 0.3))
	# Edelsteine
	for gi in gems.size():
		var g: Dictionary = gems[gi]
		if g.state != "in":
			continue
		var col: Color = Data.GEM_TYPES[g.type].color
		var risk := _gem_risk(g, power, _impact) if charging else 0
		var shake_amt: float = [0.0, 1.5, 3.5, 0.0][risk]
		var jitter: Vector2 = Vector2(sin(t * 47.0 + gi), cos(t * 53.0 + gi)) * shake_amt
		var visible := _exposed(g)
		for q in g.cells:
			var rect := Rect2(origin + Vector2(q) * CELL + jitter, Vector2(CELL, CELL))
			if visible:
				c.draw_rect(rect, col.darkened(0.15))
				c.draw_colored_polygon(PackedVector2Array([rect.position + Vector2(CELL * 0.5, 2), rect.position + Vector2(CELL - 2, CELL * 0.5),
					rect.position + Vector2(CELL * 0.5, CELL - 2), rect.position + Vector2(2, CELL * 0.5)]), col.lightened(0.25))
				c.draw_circle(rect.position + Vector2(CELL * 0.35, CELL * 0.35), 3.0, Color(1, 1, 1, 0.8))
			else:
				# Schimmer durch das Gestein
				var a := 0.28 + 0.14 * sin(t * 2.5 + q.x * 1.3 + q.y)
				c.draw_rect(rect.grow(-3), Color(col.lightened(0.2), a))
				if fmod(t * 0.7 + q.x * 0.37 + q.y * 0.61, 1.0) < 0.12:
					var sp := rect.get_center() + Vector2(sin(q.x * 9.1) * 6, cos(q.y * 7.3) * 6)
					c.draw_line(sp - Vector2(5, 0), sp + Vector2(5, 0), Color(1, 1, 1, 0.8), 1.5)
					c.draw_line(sp - Vector2(0, 5), sp + Vector2(0, 5), Color(1, 1, 1, 0.8), 1.5)
		# Warnfarbe beim Ausholen
		if risk > 0:
			var wc: Color = [Color.WHITE, Color("#ffb347"), Color("#ff4b3a"), Color("#c8ffb0")][risk]
			var pulse := 0.55 + 0.45 * sin(t * (10.0 if risk == 2 else 6.0))
			for q in g.cells:
				var rr := Rect2(origin + Vector2(q) * CELL + jitter, Vector2(CELL, CELL))
				c.draw_rect(rr, Color(wc, 0.35 * pulse))
				c.draw_rect(rr, Color(wc, 0.9 * pulse), false, 2.0)
		# Sprünge
		for k in int(g.cracks):
			var q0: Vector2i = g.cells[(k * 2) % g.cells.size()]
			var a0: Vector2 = origin + Vector2(q0) * CELL + jitter
			c.draw_polyline(PackedVector2Array([a0 + Vector2(3, 4 + k * 5), a0 + Vector2(10, 12), a0 + Vector2(15, 8 + k * 3), a0 + Vector2(CELL - 2, CELL - 5)]), Color(1, 1, 1, 0.85), 1.5)

var _inside_cache := {}
func _orig_inside(p: Vector2i) -> bool:
	return _inside_cache.get(p, false)

func _draw_preview() -> void:
	if _impact.x < 0 or _done:
		return
	var c := stage
	var hp := _cell_center(_impact) - Vector2(CELL * 0.5, 0)
	if charging:
		var r := _radius(power) * CELL
		var col := Color(1, 1, 1, 0.75).lerp(Color("#ffcf6a"), power)
		c.draw_arc(hp, r, 0, TAU, 48, col, 2.0, true)
		c.draw_circle(hp, r, Color(col, 0.08))
	else:
		c.draw_arc(hp, 6.0, 0, TAU, 16, Color(1, 1, 1, 0.6), 2.0, true)

func _draw_hero() -> void:
	var c := stage
	var base := Vector2(_hero_x, 600)
	# Maus-Arbeitspose (314x400): Faeuste bei 89 % / 49 % des Bildes -> liegen genau auf "hands"
	draw_tex(tex_hero, base + Vector2(8, -103), 180.0)
	var hands := base + Vector2(78, -104)
	var target := _cell_center(_impact) - Vector2(CELL * 0.5, 0) if _impact.x >= 0 else hands + Vector2(200, 0)
	var strike_rot := (target - hands).angle() + PI / 2.0         # Kopf zeigt zur Kante
	var rot := strike_rot - 0.6
	if charging:
		rot = strike_rot - 0.9 - power * 2.0                       # weit über die Schulter
	elif _swing > 0.0:
		rot = strike_rot - 0.2 * (_swing / 0.12)
	if tex_pick:
		var s := 170.0 / float(tex_pick.get_height())
		c.draw_set_transform(hands, rot, Vector2(s, s))
		c.draw_texture(tex_pick, Vector2(-tex_pick.get_width() / 2.0, -tex_pick.get_height() * 0.92))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if charging and power > 0.05:
		var col := Color("#9fdc7a").lerp(Color("#ffcf6a"), power).lerp(Color("#ff6a4a"), maxf(0.0, power - 0.6) * 2.0)
		c.draw_arc(base + Vector2(0, 20), 46, PI, PI + PI * power, 32, col, 7.0, true)

# ------------------------------------------------------------------ Test-Bot (geduldiger Bergmann)
var _bot_hold := -1.0
## Sucht die Zeile, in der der stärkste Schlag möglich ist, ohne einen Stein zu beschädigen.
func bot(_dt: float) -> void:
	if _done or charging and _bot_hold < 0.0:
		return
	if _bot_hold < 0.0:
		var best_p := -1.0
		var best_at := Vector2i(-1, -1)
		for r in ROWS:
			aim = origin + Vector2(0, (r + 0.5) * CELL)
			var at := _find_impact()
			if at.x < 0 or at.y != r:
				continue
			var safe := 0.0
			for i in range(1, 11):
				var p := i / 10.0
				var ok := true
				for g in gems:
					var rk := _gem_risk(g, p, at)
					if rk == 1 or rk == 2:
						ok = false
				if ok:
					safe = p
			# freigelegte Steine zuerst sanft herausholen
			for g in gems:
				if _gem_risk(g, 0.0, at) == 3:
					safe = 2.0
			if safe > best_p:
				best_p = safe
				best_at = at
		if best_at.x < 0:
			return
		aim = _cell_center(best_at)
		_bot_hold = 0.0 if best_p >= 2.0 else best_p
		_hold(true)
	elif power >= _bot_hold - 0.001:
		_hold(false)
		_bot_hold = -1.0
