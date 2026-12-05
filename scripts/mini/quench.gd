class_name QuenchGame
extends MiniGame
## Abschrecken.
## Die glühende Klinge muss genau eine vorgegebene Zeit ins Wasser – ohne Uhr, nur nach Gefühl.
## Gedrückt halten = eintauchen, loslassen = herausziehen. Nach jeder Klinge sieht man die
## tatsächliche Zeit; so lernt man sein inneres Zeitgefühl kennen und wird immer genauer.
## Leicht: ein Ticken alle halbe Sekunde hilft. Mittel: ohne Ticken. Schwer: zwei Tauchgänge
## hintereinander (z. B. 0,6 s, dann 1,4 s), dazwischen kurz heraus.

var blades: Array = []      # je Klinge: Array der Soll-Zeiten (Sekunden)
var cur := 0
var dip := 0                # welcher Tauchgang der aktuellen Klinge
var dipped := false
var _t_down := 0
var _held := []             # gemessene Zeiten der aktuellen Klinge
var _scores: Array = []
var _errs: Array = []
var _wait := 0.0
var _depth := 0.0           # 0 = über dem Wasser, 1 = ganz eingetaucht (Animation)
var _cool := 0.0            # 0 = glühend, 1 = abgekühlt
var _tick_acc := 0.0
var _rng := RandomNumberGenerator.new()
var _blade: Sprite2D
var _front: Node2D
var _steam: CPUParticles2D
var _lbl_info: Label
var _lbl_target: Label
var _lbl_last: Label
var tex_barrel: Texture2D

const TOL := [0.0, 0.3, 0.22, 0.16]
const BLADE_LEN := 370.0
const WATER_FRAC := 0.21     # Wasserlinie im Fass-Bild (Anteil der Bildhöhe von oben)

func _init() -> void:
	super()
	game_id = "abschrecken"
	title = "Abschrecken"

func info() -> Array:
	return ["Tauche die glühende Klinge genau so lange ins Wasser, wie auf dem Zettel steht – ohne Uhr, nur nach Gefühl. Nach jeder Klinge siehst du, wie lange du wirklich gehalten hast. Auf Schwer gibt es zwei Tauchgänge pro Klinge.",
		"Leertaste oder Maustaste gedrückt halten = eintauchen, loslassen = herausziehen.",
		"Inneres Zeitgefühl, Ruhe und Gleichmaß."]

func tier_note(t: int) -> String:
	return ["", "5 Klingen, 1 bis 2,5 Sekunden, ein leises Ticken alle halbe Sekunde hilft.", "6 Klingen, 0,7 bis 3,5 Sekunden, kein Ticken.", "8 Klingen mit je zwei Tauchgängen, kein Ticken, wenig Spielraum."][t]

func _build() -> void:
	tex_barrel = Data.tex("obj_barrel")
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)
	_lbl_target = GrindBench.ink_label("", 46, CREAM, true)
	_lbl_target.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
	_lbl_target.add_theme_constant_override("outline_size", 10)
	_lbl_target.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_lbl_target.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_lbl_target.offset_right = -60
	_lbl_target.offset_left = -60
	_lbl_target.offset_top = 150
	_lbl_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_lbl_target)
	_lbl_last = GrindBench.ink_label("", 22, CREAM, true)
	_lbl_last.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
	_lbl_last.add_theme_constant_override("outline_size", 6)
	_lbl_last.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_lbl_last.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_lbl_last.offset_right = -60
	_lbl_last.offset_left = -60
	_lbl_last.offset_top = 220
	_lbl_last.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(_lbl_last)
	_steam = CPUParticles2D.new()
	_steam.amount = 70
	_steam.lifetime = 1.3
	_steam.emitting = false
	_steam.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_steam.emission_rect_extents = Vector2(160, 6)
	_steam.direction = Vector2(0, -1)
	_steam.spread = 20.0
	_steam.initial_velocity_min = 60.0
	_steam.initial_velocity_max = 150.0
	_steam.gravity = Vector2(0, -40)
	_steam.scale_amount_min = 6.0
	_steam.scale_amount_max = 14.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.5))
	g.set_color(1, Color(1, 1, 1, 0.0))
	_steam.color_ramp = g
	_blade = Sprite2D.new()
	_blade.texture = Data.tex("obj_blade")
	_blade.rotation = PI / 2.0     # Spitze nach unten
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/heat.gdshader")
	_blade.material = mat
	stage.add_child(_blade)
	_front = Node2D.new()
	_front.draw.connect(_draw_water)
	stage.add_child(_front)
	stage.add_child(_steam)

func _barrel_rect() -> Rect2:
	var bw := minf(stage.size.x * 0.26, 330.0)
	var bh := bw * (float(tex_barrel.get_height()) / tex_barrel.get_width() if tex_barrel else 1.1)
	return Rect2(stage.size.x * 0.5 - bw / 2.0, stage.size.y - bh - 20.0, bw, bh)

func _water_y() -> float:
	var r := _barrel_rect()
	return r.position.y + r.size.y * WATER_FRAC

func _barrel_c() -> Vector2:
	return _barrel_rect().get_center()

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	blades.clear()
	var n: int = [0, 5, 6, 8][tier]
	for i in n:
		match tier:
			1: blades.append([snappedf(_rng.randf_range(1.0, 2.5), 0.1)])
			2: blades.append([snappedf(_rng.randf_range(0.7, 3.5), 0.1)])
			_: blades.append([snappedf(_rng.randf_range(0.4, 1.5), 0.1), snappedf(_rng.randf_range(0.6, 2.4), 0.1)])
	cur = 0
	_scores.clear()
	_errs.clear()
	_lbl_last.text = ""
	_start_blade()

func _start_blade() -> void:
	dip = 0
	dipped = false
	_held = []
	_cool = 0.0
	_wait = 0.0
	_update_labels()

func _update_labels() -> void:
	_lbl_info.text = "Klinge %d von %d" % [mini(cur + 1, blades.size()), blades.size()]
	if cur >= blades.size():
		_lbl_target.text = ""
		return
	var parts := []
	var b: Array = blades[cur]
	for i in b.size():
		var s := ("%.1f s" % b[i]).replace(".", ",")
		parts.append(("[%s]" % s) if i == dip and b.size() > 1 else s)
	_lbl_target.text = "  dann  ".join(parts)

func _on_stop() -> void:
	Sfx.stop_loop("pour_loop")
	dipped = false
	_steam.emitting = false

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo and ev.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_set_dip(ev.pressed)

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_set_dip(ev.pressed)

func _set_dip(down: bool) -> void:
	if _wait > 0.0 or cur >= blades.size():
		return
	if down and not dipped:
		dipped = true
		_t_down = Time.get_ticks_usec()
		_tick_acc = 0.0
		Sfx.play("sizzle", 1.0, -2.0)
		_steam.emitting = true
		shake(0.1)
	elif not down and dipped:
		dipped = false
		_steam.emitting = false
		var held := (Time.get_ticks_usec() - _t_down) / 1000000.0
		_held.append(held)
		dip += 1
		Sfx.play("plop", 1.4, -8.0)
		if dip >= blades[cur].size():
			_blade_done()
		else:
			_update_labels()

func _blade_done() -> void:
	var b: Array = blades[cur]
	var tol: float = TOL[tier]
	var sc := 0.0
	var txt := []
	for i in b.size():
		var err: float = _held[i] - b[i]
		_errs.append(absf(err))
		var s := 1.0 if absf(err) <= tol * 0.15 else clampf(1.0 - absf(err) / tol, 0.0, 1.0)
		sc += s / b.size()
		txt.append(("%.2f s (%+.2f)" % [_held[i], err]).replace(".", ","))
	_scores.append(sc)
	_lbl_last.text = "Gehalten: " + "  ·  ".join(txt)
	var col := Color("#ffd65a") if sc >= 0.9 else (Color("#8fe08a") if sc >= 0.5 else Color("#e0605f"))
	popup("Perfekt!" if sc >= 0.99 else "%d%%" % roundi(sc * 100.0), Vector2(stage.size.x * 0.5, _water_y() - 200), col, 34)
	if sc >= 0.99:
		Sfx.play("perfect", 1.1, -6.0)
	_wait = 1.3

func _tick(dt: float) -> void:
	_depth = move_toward(_depth, 1.0 if dipped else 0.0, dt * 9.0)
	if dipped:
		_cool = minf(1.0, _cool + dt * 0.25)
		var held := (Time.get_ticks_usec() - _t_down) / 1000000.0
		Sfx.loop("pour_loop", -14.0 - held * 3.0, 1.6)
		_steam.amount = 70
		_steam.modulate.a = clampf(1.0 - held * 0.25, 0.25, 1.0)
		if tier == 1:
			_tick_acc += dt
			if _tick_acc >= 0.5:
				_tick_acc -= 0.5
				Sfx.play("tick", 1.2, -10.0, 0.0)
	else:
		Sfx.stop_loop("pour_loop")
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			cur += 1
			if cur >= blades.size():
				_end()
				return
			_start_blade()

func _end() -> void:
	var t := 0.0
	for s in _scores:
		t += s
	var me := 0.0
	for e in _errs:
		me += e
	me /= maxf(1.0, _errs.size())
	finish(t / maxf(1.0, _scores.size()), [("Mittlere Abweichung: %.2f s" % me).replace(".", ","),
		"Perfekt (fast genau): %d von %d Tauchgängen" % [_errs.filter(func(e): return e <= TOL[tier] * 0.15).size(), _errs.size()]])

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var bc := _barrel_c()
	var wy := _water_y()
	var br := _barrel_rect()
	if tex_barrel:
		stage.draw_texture_rect(tex_barrel, br, false)
	# Klinge: hängt über dem Fass und taucht ein
	if _blade.texture:
		var s := BLADE_LEN / float(_blade.texture.get_width())
		_blade.scale = Vector2(s, s)
		var top_y := wy - BLADE_LEN - 20.0 + _depth * 190.0
		_blade.position = Vector2(bc.x, top_y + BLADE_LEN / 2.0)
		var mat := _blade.material as ShaderMaterial
		mat.set_shader_parameter("heat", BellowsGame.heat_color(0.75 - _cool * 0.5))
		mat.set_shader_parameter("glow", 1.0 - _cool)
	_steam.position = Vector2(bc.x, wy)
	_front.queue_redraw()

## Vorderer Teil des Fasses (unterhalb der Wasserlinie) vor der Klinge: verdeckt den eingetauchten Teil.
func _draw_water() -> void:
	if tex_barrel == null:
		return
	var r := _barrel_rect()
	var tw := float(tex_barrel.get_width())
	var th := float(tex_barrel.get_height())
	var src := Rect2(0, th * WATER_FRAC, tw, th * (1.0 - WATER_FRAC))
	var dst := Rect2(r.position.x, r.position.y + r.size.y * WATER_FRAC, r.size.x, r.size.y * (1.0 - WATER_FRAC))
	_front.draw_texture_rect_region(tex_barrel, dst, src)
	var wy := _water_y()
	var wave := 3.0 * sin(play_t * 9.0) * _depth
	var half := r.size.x * 0.33
	_front.draw_line(Vector2(r.get_center().x - half, wy + wave), Vector2(r.get_center().x + half, wy - wave), Color(0.7, 0.85, 1.0, 0.7), 3.0, true)

# ------------------------------------------------------------------ Test-Bot
var _bot_t := 0.0
func bot(dt: float) -> void:
	if state != "play" or _wait > 0.0 or cur >= blades.size():
		return
	if not dipped:
		_set_dip(true)
		_bot_t = 0.0
	else:
		if (Time.get_ticks_usec() - _t_down) / 1000000.0 >= float(blades[cur][dip]) - 0.03:
			_set_dip(false)
