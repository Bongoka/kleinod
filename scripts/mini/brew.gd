class_name BrewGame
extends MiniGame
## Tränke brauen.
## Ein Rezept (Zutaten und Rühr-Richtungen) wird kurz gezeigt und verschwindet dann. Aus dem Kopf
## nachbrauen, so schnell wie möglich. Ein falscher Schritt zischt (Fehler), nach drei Fehlern ist der
## Trank verdorben. Wer das Rezept früher wegklickt (Leertaste), spart Zeit.

const INGS := [
	{"id": "kraut", "name": "Kraut", "col": Color("#6fbf5a")},
	{"id": "pilz", "name": "Pilz", "col": Color("#e0574a")},
	{"id": "beere", "name": "Beere", "col": Color("#4a6fd8")},
	{"id": "feder", "name": "Feder", "col": Color("#f0a53a")},
	{"id": "kristall", "name": "Kristall", "col": Color("#a46ee0")},
]
const LENGTHS := [[], [3, 3, 4, 4, 5], [4, 5, 5, 6, 7], [6, 7, 7, 8, 9]]
const PREVIEW_PER_STEP := [0.0, 0.75, 0.55, 0.4]

var recipes: Array = []      # je Trank: Array von Schritten {"k": "ing"/"stir", "v": index oder -1/+1}
var cur := 0
var step := 0
var errors := 0
var phase := "show"          # show | brew | wait
var _show_t := 0.0
var _show_max := 0.0
var _potion_t := 0.0
var _scores: Array = []
var _err_total := 0
var _ruined := 0
var _liquid := Color(0.75, 0.85, 0.7)
var _stir := 0.0             # Winkel der Kelle
var _stir_v := 0.0
var _wait := 0.0
var _fizz := 0.0
var _rng := RandomNumberGenerator.new()
var _bubbles: CPUParticles2D
var _lbl_info: Label
var _lbl_phase: Label
var _tex := []
var tex_cauldron: Texture2D

func _init() -> void:
	super()
	game_id = "braeu"
	title = "Tränke brauen"
	bg_path = "res://assets/bg/workshop.jpg"

func info() -> Array:
	return ["Präge dir das Rezept ein – es verschwindet nach kurzer Zeit. Dann brau es aus dem Kopf nach: Zutaten in der richtigen Reihenfolge, dazwischen in die richtige Richtung rühren. Schnell sein lohnt sich; mit der Leertaste kannst du das Rezept früher wegklicken. Drei Fehler verderben den Trank.",
		"Tasten 1–5 (oder auf die Zutat klicken) = Zutat hinein. ← / → (oder A / D) = gegen / mit dem Uhrzeigersinn rühren.",
		"Gedächtnis, Reihenfolgen merken, flinke Finger."]

func tier_note(t: int) -> String:
	return ["", "5 Tränke mit 3–5 Zutaten, nur Zutaten.", "5 Tränke mit 4–7 Schritten, auch Rühren, kürzer zu sehen.", "5 Tränke mit 6–9 Schritten, sehr kurz zu sehen."][t]

func _build() -> void:
	tex_cauldron = Data.tex("obj_cauldron")
	for ing in INGS:
		_tex.append(Data.tex("ing_" + ing.id))
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)
	_lbl_phase = hud_label(Vector2(24, 88), 20)
	_bubbles = CPUParticles2D.new()
	_bubbles.amount = 24
	_bubbles.lifetime = 0.9
	_bubbles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_bubbles.emission_rect_extents = Vector2(110, 4)
	_bubbles.direction = Vector2(0, -1)
	_bubbles.spread = 15.0
	_bubbles.initial_velocity_min = 20.0
	_bubbles.initial_velocity_max = 60.0
	_bubbles.gravity = Vector2(0, -20)
	_bubbles.scale_amount_min = 3.0
	_bubbles.scale_amount_max = 7.0
	stage.add_child(_bubbles)

func _cauldron_rect() -> Rect2:
	var w := minf(stage.size.x * 0.3, 360.0)
	var h := w * (float(tex_cauldron.get_height()) / tex_cauldron.get_width() if tex_cauldron else 0.93)
	return Rect2(stage.size.x * 0.5 - w / 2.0, stage.size.y * 0.62 - h / 2.0, w, h)

func _surface() -> Vector2:
	var r := _cauldron_rect()
	return Vector2(r.get_center().x, r.position.y + r.size.y * 0.185)

func _shelf_pos(i: int) -> Vector2:
	return Vector2(stage.size.x * 0.5 + (i - 2) * 150.0, stage.size.y - 70.0)

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	recipes.clear()
	for n in LENGTHS[tier]:
		var r := []
		var last_stir := true
		for i in n:
			if tier >= 2 and not last_stir and i > 0 and _rng.randf() < 0.4:
				r.append({"k": "stir", "v": -1 if _rng.randf() < 0.5 else 1})
				last_stir = true
			else:
				r.append({"k": "ing", "v": _rng.randi() % INGS.size()})
				last_stir = false
		recipes.append(r)
	cur = 0
	_scores.clear()
	_err_total = 0
	_ruined = 0
	_start_potion()

func _start_potion() -> void:
	step = 0
	errors = 0
	phase = "show"
	_show_max = 0.8 + recipes[cur].size() * PREVIEW_PER_STEP[tier]
	_show_t = _show_max
	_potion_t = 0.0
	_liquid = Color(0.75, 0.85, 0.7)
	_update_hud()

func _update_hud() -> void:
	_lbl_info.text = "Trank %d von %d" % [mini(cur + 1, recipes.size()), recipes.size()]
	_lbl_phase.text = {"show": "Einprägen! (Leertaste = los)", "brew": "Brauen! Fehler: %d / 3" % errors, "wait": ""}[phase]

func _on_stop() -> void:
	Sfx.stop_loop("bubble_loop")

func _key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var k: int = ev.keycode
	if k >= KEY_1 and k <= KEY_5:
		get_viewport().set_input_as_handled()
		_input_step({"k": "ing", "v": k - KEY_1})
	elif k in [KEY_LEFT, KEY_A]:
		get_viewport().set_input_as_handled()
		_input_step({"k": "stir", "v": -1})
	elif k in [KEY_RIGHT, KEY_D]:
		get_viewport().set_input_as_handled()
		_input_step({"k": "stir", "v": 1})
	elif k == KEY_SPACE and phase == "show":
		get_viewport().set_input_as_handled()
		_begin_brew()

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in INGS.size():
			if ev.position.distance_to(_shelf_pos(i)) < 60.0:
				_input_step({"k": "ing", "v": i})
				return
		var c := _cauldron_rect().get_center()
		if ev.position.distance_to(c) < 200.0:
			_input_step({"k": "stir", "v": -1 if ev.position.x < c.x else 1})

func _begin_brew() -> void:
	phase = "brew"
	_update_hud()

func _input_step(s: Dictionary) -> void:
	if phase == "show":
		_begin_brew()
	if phase != "brew":
		return
	var want: Dictionary = recipes[cur][step]
	if s.k == "stir":
		_stir_v = 9.0 * s.v
		Sfx.play("whoosh", 1.5, -10.0)
	if s.k == want.k and int(s.v) == int(want.v):
		step += 1
		if s.k == "ing":
			_liquid = _liquid.lerp(INGS[s.v].col, 0.45)
			Sfx.play("plop", 0.9 + s.v * 0.1, -4.0)
		if step >= recipes[cur].size():
			_potion_done()
	else:
		errors += 1
		_err_total += 1
		_fizz = 1.0
		shake(0.2)
		Sfx.play("sizzle", 1.4, -4.0)
		var hint := "Zutat" if want.k == "ing" else "Rühren"
		popup("Falsch! (%s erwartet)" % hint if tier == 1 else "Falsch!", _surface() + Vector2(0, -60), Color("#e0605f"), 22)
		if errors >= 3:
			_ruined += 1
			_scores.append(0.0)
			popup("Verdorben!", _surface() + Vector2(0, -110), Color("#e0605f"), 34)
			_liquid = Color(0.3, 0.28, 0.25)
			phase = "wait"
			_wait = 1.0
	_update_hud()

func _potion_done() -> void:
	var n: int = recipes[cur].size()
	var par := _show_max * 0.5 + n * 0.55
	var tf := clampf(par / maxf(0.01, _potion_t), 0.0, 1.0)
	var acc := maxf(0.0, 1.0 - errors * 0.34)
	var sc := acc * (0.65 + 0.35 * tf)
	_scores.append(sc)
	var col := Color("#ffd65a") if sc >= 0.85 else (Color("#8fe08a") if sc >= 0.5 else Color("#f3e3c3"))
	popup("%d%%" % roundi(sc * 100.0), _surface() + Vector2(0, -110), col, 36)
	Sfx.play("perfect" if sc >= 0.85 else "good", 1.0, -6.0)
	phase = "wait"
	_wait = 0.8

func _tick(dt: float) -> void:
	Sfx.loop("bubble_loop", -16.0, 1.0)
	_potion_t += dt
	_stir += _stir_v * dt
	_stir_v = move_toward(_stir_v, 0.0, dt * 12.0)
	_fizz = maxf(0.0, _fizz - dt * 2.0)
	_bubbles.position = _surface()
	_bubbles.color = _liquid.lightened(0.3)
	match phase:
		"show":
			_show_t -= dt
			if _show_t <= 0.0:
				_begin_brew()
		"wait":
			_wait -= dt
			if _wait <= 0.0:
				cur += 1
				if cur >= recipes.size():
					_end()
					return
				_start_potion()

func _end() -> void:
	var t := 0.0
	for s in _scores:
		t += s
	finish(t / maxf(1.0, _scores.size()), ["Fehler gesamt: %d · verdorben: %d" % [_err_total, _ruined]])

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var r := _cauldron_rect()
	var surf := _surface()
	var f := GrindBench.serif(true)
	# Trank-Glühen und Oberfläche
	glow(surf + Vector2(0, 10), r.size.x * 0.7, Color(_liquid, 0.35 + 0.2 * _fizz))
	if tex_cauldron:
		stage.draw_texture_rect(tex_cauldron, r, false)
	var lw := r.size.x * 0.39
	var pts := PackedVector2Array()
	for i in 33:
		var a := TAU * i / 32.0
		pts.append(surf + Vector2(cos(a) * lw, sin(a) * lw * 0.2))
	stage.draw_colored_polygon(pts, _liquid if _fizz <= 0.0 else _liquid.lerp(Color(0.2, 0.2, 0.2), _fizz))
	# Kelle
	var lp := surf + Vector2(cos(_stir) * lw * 0.6, sin(_stir) * lw * 0.11)
	stage.draw_line(lp, lp + Vector2(30, -170), Color(0.35, 0.22, 0.12), 10.0, true)
	stage.draw_line(lp, lp + Vector2(30, -170), Color(0.6, 0.42, 0.25), 6.0, true)
	# Zutaten-Regal
	for i in INGS.size():
		var p := _shelf_pos(i)
		stage.draw_circle(p, 52.0, Color(0.15, 0.1, 0.06, 0.6))
		draw_tex(_tex[i], p, 80.0)
		var lab := "%d %s" % [i + 1, INGS[i].name]
		stage.draw_string_outline(f, p + Vector2(-50, 66), lab, HORIZONTAL_ALIGNMENT_CENTER, 100, 16, 5, Color(0.1, 0.05, 0.02, 0.9))
		stage.draw_string(f, p + Vector2(-50, 66), lab, HORIZONTAL_ALIGNMENT_CENTER, 100, 16, CREAM)
	stage.draw_string_outline(f, r.get_center() + Vector2(-r.size.x * 0.5 - 90, 0), "← A", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color(0.1, 0.05, 0.02, 0.9))
	stage.draw_string(f, r.get_center() + Vector2(-r.size.x * 0.5 - 90, 0), "← A", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CREAM)
	stage.draw_string_outline(f, r.get_center() + Vector2(r.size.x * 0.5 + 30, 0), "D →", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color(0.1, 0.05, 0.02, 0.9))
	stage.draw_string(f, r.get_center() + Vector2(r.size.x * 0.5 + 30, 0), "D →", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CREAM)
	if state != "play" or cur >= recipes.size():
		return
	_draw_recipe(f)

func _draw_recipe(f: Font) -> void:
	var rec: Array = recipes[cur]
	var n := rec.size()
	var cw := 76.0
	var x0 := stage.size.x * 0.5 - n * cw / 2.0
	var y := 120.0
	stage.draw_rect(Rect2(x0 - 16, y - 14, n * cw + 32, 100), Color(0.94, 0.88, 0.74, 0.95))
	stage.draw_rect(Rect2(x0 - 16, y - 14, n * cw + 32, 100), Color(0.23, 0.16, 0.09), false, 2.0)
	for i in n:
		var c := Vector2(x0 + cw * (i + 0.5), y + 36)
		var visible := phase == "show" or i < step
		var s: Dictionary = rec[i]
		if visible:
			if s.k == "ing":
				draw_tex(_tex[s.v], c, 56.0)
			else:
				var arrow := "↺" if s.v < 0 else "↻"
				stage.draw_string(f, c + Vector2(-18, 16), arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(0.23, 0.16, 0.09))
			if i < step:
				stage.draw_string(f, c + Vector2(14, 34), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#3c8a4a"))
		else:
			stage.draw_string(f, c + Vector2(-10, 14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(0.23, 0.16, 0.09, 0.5))
	if phase == "show":
		var fr := clampf(_show_t / _show_max, 0.0, 1.0)
		stage.draw_rect(Rect2(x0 - 16, y + 88, (n * cw + 32) * fr, 6), Color(0.85, 0.55, 0.2))

# ------------------------------------------------------------------ Test-Bot (merkt sich alles, braucht 0,3 s pro Schritt)
var _bot_t := 0.0
func bot(dt: float) -> void:
	if state != "play" or phase == "wait":
		return
	_bot_t += dt
	if phase == "show" and _show_t > _show_max - 1.0:
		return
	if _bot_t < 0.3:
		return
	_bot_t = 0.0
	var want: Dictionary = recipes[cur][step]
	if randf() < 0.08:
		want = {"k": "ing", "v": (int(want.v) + 1) % 5} if want.k == "ing" else {"k": "stir", "v": -int(want.v)}
	_input_step(want)
