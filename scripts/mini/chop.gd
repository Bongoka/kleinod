class_name ChopGame
extends MiniGame
## Bäume fällen (zum Austoben, ohne Uhr).
## Klicken (oder Leertaste) = zuschlagen, so schnell man will. Schnelle Hiebe hintereinander bauen
## Schwung auf und hauen fester. Mit einer besseren Axt geht es viel schneller. Ist die Axt zu
## schwach für das Holz, prallt sie ab, und über dem Baum erscheint die nötige Axt.

signal felled(wood: String, logs: int)

## Vorgaben aus der Welt: wood (fichte | eiche | glut), practice
var tree := {"wood": "fichte", "practice": true}

const TRUNK_W := {"fichte": 22.0, "eiche": 64.0, "glut": 56.0}
const TREE_H := 560.0
const CHOP_UP := 74.0          # Höhe der Kerbe über dem Boden

var hp := 1.0
var hp_max := 1.0
var hits := 0
var combo := 0.0
var _last_hit := -9.0
var _swing := 0.0
var _shake_t := 0.0
var _fall := -1.0               # >= 0: Baum fällt (Sekunden seit Beginn)
var _fell_done := false
var _parts: Array = []
var _logs: Array = []
var _need_show := 0.0
var _rng := RandomNumberGenerator.new()
var _granted := false
var tex_tree: Texture2D
var tex_hero: Texture2D
var tex_axe: Texture2D
var tex_log: Texture2D
var _lbl_wood: Label
var _lbl_combo: Label

const BASE := Vector2(800, 640)

func _init() -> void:
	super()
	game_id = "faellen"
	title = "Bäume fällen"
	bg_path = "res://assets/bg/forest.jpg"
	cozy = true

func wood() -> String:
	return tree.wood

func axe() -> int:
	return int(Game.s.get("axe", 1))

func _build() -> void:
	tex_tree = Data.tex("tree_" + wood())
	tex_hero = Data.tex("maus_work")
	tex_axe = Data.tex(Data.AXES[axe()].tex)
	tex_log = Data.tex("log_" + wood())
	hud_label(Vector2(24, 18), 26).text = "%s fällen%s" % [Data.WOODS[wood()].tree, "  (Übung)" if tree.practice else ""]
	_lbl_wood = hud_label(Vector2(24, 58), 18)
	_lbl_combo = hud_label(Vector2(24, 86), 22)
	var h := hud_label(Vector2(24, 676), 16)
	h.text = "Klicken oder Leertaste = hacken · schnell hintereinander = mehr Schwung · Esc = gehen"

func _begin() -> void:
	_rng.randomize()
	hp_max = float(Data.WOODS[wood()].hp)
	hp = hp_max
	hits = 0
	combo = 0.0
	_fall = -1.0
	_fell_done = false
	_granted = false
	_logs.clear()
	_parts.clear()
	_lbl_wood.text = "%s · Axt: %s" % [Data.WOODS[wood()].name, Data.AXES[axe()].name]

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_chop()

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_SPACE, KEY_ENTER]:
		_chop()

func _notch_pos() -> Vector2:
	return BASE + Vector2(-TRUNK_W[wood()] * 0.5, -CHOP_UP)

# ------------------------------------------------------------------ Hieb
func _chop() -> void:
	if _fall >= 0.0:
		return
	_swing = 0.16
	var np := _notch_pos()
	var need := int(Data.WOODS[wood()].need)
	if axe() < need:
		# zu hartes Holz: Axt prallt ab
		Sfx.play("clank", _rng.randf_range(0.95, 1.1), -4.0)
		_need_show = 2.5
		shake(0.12)
		for k in 8:
			_parts.append({"p": np, "v": Vector2(_rng.randf_range(-220, -40), _rng.randf_range(-220, 40)), "t": 0.0, "life": 0.35, "c": Color("#ffe08a"), "s": 2.0, "spark": true})
		return
	if play_t - _last_hit < 0.42:
		combo = minf(10.0, combo + 1.0)
	else:
		combo = maxf(0.0, combo - 2.0)
	_last_hit = play_t
	var dmg := float(Data.AXES[axe()].dmg) * (1.0 + combo * 0.08)
	hp -= dmg
	hits += 1
	_shake_t = 0.25
	Sfx.play("chop", _rng.randf_range(0.92, 1.08) + combo * 0.02, -3.0)
	shake(0.04 + combo * 0.008)
	var inner := Color("#e9d2a4") if wood() != "glut" else Color("#ffb05a")
	for k in 5 + int(combo):
		_parts.append({"p": np + Vector2(0, _rng.randf_range(-8, 8)), "v": Vector2(_rng.randf_range(-320, -80), _rng.randf_range(-300, -40)),
			"t": 0.0, "life": _rng.randf_range(0.5, 0.9), "c": inner.lerp(Color("#8a5a34"), _rng.randf() * 0.5), "s": _rng.randf_range(3.0, 6.0), "chip": true, "rot": _rng.randf() * TAU})
	if _rng.randf() < 0.5:
		_leaf()
	if hp <= 0.0:
		hp = 0.0
		_fall = 0.0
		Sfx.play("creak", 1.0, -2.0)

func _leaf() -> void:
	var col := Color("#7fb35a") if wood() != "glut" else Color("#ff8a3a")
	if wood() == "fichte":
		col = Color("#4f7f55")
	_parts.append({"p": BASE + Vector2(_rng.randf_range(-160, 160), -TREE_H * _rng.randf_range(0.5, 0.9)), "v": Vector2(_rng.randf_range(-30, 30), 40),
		"t": 0.0, "life": 2.2, "c": col, "s": 5.0, "leaf": true, "rot": _rng.randf() * TAU})

# ------------------------------------------------------------------ jedes Frame
func _tick(dt: float) -> void:
	_swing = maxf(0.0, _swing - dt)
	_shake_t = maxf(0.0, _shake_t - dt)
	_need_show = maxf(0.0, _need_show - dt)
	if play_t - _last_hit > 0.6:
		combo = maxf(0.0, combo - dt * 4.0)
	_lbl_combo.text = ("Schwung ×%.1f" % (1.0 + combo * 0.08)) if combo >= 1.0 else ""
	if _fall >= 0.0 and not _fell_done:
		_fall += dt
		if _fall >= 1.3:
			_fell_done = true
			Sfx.play("tree_fall", 1.0, 0.0)
			shake(0.6)
			for k in 30:
				_leaf()
			for k in 26:
				_parts.append({"p": BASE + Vector2(_rng.randf_range(80, 460), -10), "v": Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-200, -60)),
					"t": 0.0, "life": 0.9, "c": Color("#c9b48a"), "s": _rng.randf_range(4.0, 9.0)})
			_drop_logs()
	for p in _parts:
		p.t += dt
		if p.get("leaf", false):
			p.v.x = sin(p.t * 3.0 + p.rot) * 40.0
			p.p += p.v * dt
			p.rot += dt * 2.0
		else:
			p.v.y += 900.0 * dt
			p.p += p.v * dt
			if p.has("rot"):
				p.rot += dt * 9.0
	_parts = _parts.filter(func(p): return p.t < p.life)
	for l in _logs:
		l.t += dt
		if l.t > 1.2:
			l.p = l.p.lerp(Vector2(60, 70), minf(1.0, dt * 5.0))
		else:
			l.v.y += 900.0 * dt
			l.p += l.v * dt
			if l.p.y > BASE.y - 10.0:
				l.p.y = BASE.y - 10.0
				l.v.y *= -0.35
				l.v.x *= 0.6

func _drop_logs() -> void:
	var n := int(Data.WOODS[wood()].logs)
	for k in n:
		_logs.append({"p": BASE + Vector2(160 + k * 90, -40), "v": Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-420, -260)), "t": -k * 0.15})
	Sfx.play("collect", 1.0, -4.0)
	var tw := create_tween()
	tw.tween_interval(1.9)
	tw.tween_callback(_finish_tree)

func _finish_tree() -> void:
	_grant()
	var n := int(Data.WOODS[wood()].logs)
	var v := _sheet(520)
	v.add_child(GrindBench.ink_label("%s gefällt!" % Data.WOODS[wood()].tree, 30, INK, true))
	var row := UI.hbox(8)
	row.add_child(UI.tex_rect(tex_log, Vector2(64, 48)))
	row.add_child(UI.label("+%d %s" % [n, Data.WOODS[wood()].name], 22, INK))
	v.add_child(row)
	v.add_child(UI.label("%d Hiebe mit der %s · %d:%02d" % [hits, Data.AXES[axe()].name, int(play_t) / 60, int(play_t) % 60], 16, INK, true))
	if axe() < 3:
		var nx: Dictionary = Data.AXES[axe() + 1]
		var cost := []
		for k in nx.cost:
			cost.append("%d %s" % [nx.cost[k], Data.METALS[k].name if Data.METALS.has(k) else Data.WOODS[k].name])
		v.add_child(UI.label("Mit einer %s ginge es viel schneller (Schmiede: %s)." % [nx.name, ", ".join(cost)], 14, UI.SOFT, true))
	if tree.practice:
		v.add_child(UI.label("Übung: Holz gibt es nur draußen an echten Bäumen.", 13, UI.SOFT, true))
	v.add_child(UI.button("Weiter", _on_back, "good", 20))
	if tree.practice:
		v.add_child(UI.button("Noch einen Baum", func(): _clear_overlay(); start(), "alt", 16))

func _grant() -> void:
	if _granted or not _fell_done:
		return
	_granted = true
	var n := int(Data.WOODS[wood()].logs)
	if not tree.practice:
		Game.s.mats[wood()] = int(Game.s.mats.get(wood(), 0)) + n
		Game.save()
	felled.emit(wood(), n)

func _on_back() -> void:
	_grant()
	super()

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var c := stage
	var w: float = TRUNK_W[wood()]
	var prog := 1.0 - hp / maxf(1.0, hp_max)
	# Stumpf (bleibt stehen)
	var stump := Rect2(BASE + Vector2(-w * 0.55, -CHOP_UP), Vector2(w * 1.1, CHOP_UP))
	# Baum
	var rot := 0.0
	if _fall >= 0.0:
		var k := minf(1.0, _fall / 1.3)
		rot = k * k * deg_to_rad(86.0)
	elif _shake_t > 0.0:
		rot = sin(_shake_t * 60.0) * 0.012 * (_shake_t / 0.25) * (1.0 + prog)
	var pivot := BASE + Vector2(w * 0.5, -CHOP_UP)
	if tex_tree:
		# Bild an der Kerbe teilen: unten bleibt der Stumpf stehen, oben kippt der Baum um den Kerbpunkt
		var s := TREE_H / float(tex_tree.get_height())
		var tw := float(tex_tree.get_width())
		var th := float(tex_tree.get_height())
		var cut := th - CHOP_UP / s
		var low_src := Rect2(0, cut, tw, th - cut)
		c.draw_texture_rect_region(tex_tree, Rect2(BASE + Vector2(-tw * s / 2.0, -CHOP_UP), Vector2(tw, th - cut) * s), low_src)
		c.draw_set_transform(pivot, rot, Vector2(s, s))
		var off := (BASE + Vector2(-tw * s / 2.0, -TREE_H) - pivot) / s
		c.draw_texture_rect_region(tex_tree, Rect2(off, Vector2(tw, cut)), Rect2(0, 0, tw, cut))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _fall >= 0.0:
		# frische Schnittfläche am Stumpf
		c.draw_set_transform(stump.position + Vector2(stump.size.x / 2.0, 0), 0.0, Vector2(1.0, 0.3))
		c.draw_circle(Vector2.ZERO, stump.size.x / 2.0, Color("#e9d2a4") if wood() != "glut" else Color("#ffb05a"))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		# Kerbe wächst mit dem Fortschritt
		var np := _notch_pos()
		var depth := w * 0.95 * prog
		var hh := 6.0 + depth * 0.45
		if depth > 1.0:
			var inner := Color("#e9d2a4") if wood() != "glut" else Color("#ffb05a")
			c.draw_colored_polygon(PackedVector2Array([np + Vector2(-2, -hh), np + Vector2(depth, 0), np + Vector2(-2, hh)]), inner)
			c.draw_colored_polygon(PackedVector2Array([np + Vector2(-2, -hh * 0.5), np + Vector2(depth * 0.8, 0), np + Vector2(-2, hh * 0.5)]), Color(0.25, 0.15, 0.08, 0.6))
	# fliegende Holzstücke
	for l in _logs:
		if l.t >= 0.0:
			draw_tex(tex_log, l.p, 70.0)
	_draw_hero()
	for p in _parts:
		var a: float = 1.0 - p.t / p.life
		if p.get("chip", false) or p.get("leaf", false):
			c.draw_set_transform(p.p, p.rot, Vector2.ONE)
			if p.get("leaf", false):
				c.draw_set_transform(p.p, p.rot, Vector2(1.0, 0.5))
				c.draw_circle(Vector2.ZERO, p.s, Color(p.c, minf(1.0, a * 2.0)))
			else:
				c.draw_rect(Rect2(-p.s, -p.s * 0.4, p.s * 2.0, p.s * 0.8), Color(p.c, a))
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif p.get("spark", false):
			c.draw_line(p.p, p.p - p.v * 0.03, Color(p.c, a), 2.0)
		else:
			c.draw_circle(p.p, p.s, Color(p.c, a * 0.6))
	# nötige Axt über dem Baum
	if _need_show > 0.0:
		var need := int(Data.WOODS[wood()].need)
		var ip := BASE + Vector2(0, -TREE_H * 0.62 + sin(play_t * 4.0) * 6.0)
		c.draw_circle(ip, 56, Color(0.12, 0.08, 0.05, 0.75 * minf(1.0, _need_show)))
		draw_tex(Data.tex(Data.AXES[need].tex), ip, 40.0, 0.5, Color(1, 1, 1, minf(1.0, _need_show)))
		c.draw_arc(ip, 56, 0, TAU, 40, Color(1, 0.4, 0.3, minf(1.0, _need_show)), 4.0, true)
		c.draw_string(UI.font_head(), ip + Vector2(-80, 84), Data.AXES[need].name + " nötig", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Color(1, 0.95, 0.85, minf(1.0, _need_show)))

func _draw_hero() -> void:
	var c := stage
	var base := Vector2(_notch_pos().x - 218.0, 640)
	# Maus-Arbeitspose (314x400): Faeuste bei 89 % / 49 % des Bildes -> liegen genau auf "hands"
	draw_tex(tex_hero, base + Vector2(8, -103), 180.0)
	var hands := base + Vector2(78, -104)
	var target := _notch_pos()
	var strike := (target - hands).angle() + PI / 2.0
	var rot := strike - 1.5
	if _swing > 0.0:
		var k := _swing / 0.16
		rot = strike - (0.0 if k > 0.6 else (1.0 - k / 0.6) * 1.5)
	if tex_axe:
		var s := 150.0 / float(tex_axe.get_height())
		c.draw_set_transform(hands, rot, Vector2(s, s))
		c.draw_texture(tex_axe, Vector2(-tex_axe.get_width() * 0.35, -tex_axe.get_height() * 0.92))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if combo >= 1.0:
		glow(hands + Vector2(0, -60), 30.0 + combo * 6.0, Color(1, 0.8, 0.4, 0.06 * combo))

# ------------------------------------------------------------------ Test-Bot (haut so schnell es geht)
var _bot_t := 0.0
func bot(dt: float) -> void:
	_bot_t += dt
	if _bot_t >= 0.12:
		_bot_t = 0.0
		_chop()
