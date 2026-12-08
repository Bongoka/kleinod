class_name GrindBench
extends Control
## Das Schleif-Minispiel.
## Der Spieler bekommt einen Auftrag (nur die Zielform als Zeichnung auf einem Zettel) und schleift
## ohne jede Hilfe. Erst wenn er selbst "Fertig" sagt, wird bewertet:
##   Form  – wie genau ist die Zielform getroffen (Drehung egal)?
##   Größe – wie groß ist der Stein im Vergleich zum größten, der in diesem Rohling steckte?
## Beides zusammen ergibt die Seltenheit, und die Seltenheit bestimmt die Werte.
##
## Die Schleifscheibe steht fest. Der Stein wird von oben auf die Scheibe gedrückt.
## Drehen: Stein ziehen, Mausrad, A/D.  Schleifen: Leertaste, rechte Maustaste oder Knopf halten.
## Umschalt (Shift) hält man für feines Drehen und feines Schleifen.

signal finished(gem: Dictionary)
signal cancelled

const WHEEL_RAD := 255.0              # Scheibe in Pixeln
const WHEEL_TOP := Vector2(420, 600)  # oberster Punkt der Scheibe (Schleifstelle), fest
const STAGE_RADIUS := 205.0           # so groß (Pixel) wird der Rohling dargestellt
const LIFT := 7.0                    # so weit (Stein-Einheiten) hebt sich der Stein, wenn man loslässt
const MIN_H := 18.0                   # näher an die Mitte geht es nicht
const INDEX_STEP := 5.0               # die Drehachse klickt alle 5° (wie ein Teilkopf)
const INK := Color("#3a2817")
const INK_SOFT := Color("#3a2817b0")

var stone: Dictionary
var shape: Dictionary
var rough: Array        # Rohling im Originalzustand (Bezug für "größtmöglich")
var r: Array            # aktueller Stein
var mask: Array
var us := 1.7           # Pixel pro Stein-Einheit
var alpha := 0.0
var rot_held := 0.0
var grinding := false
var grind_t := 0.0
var hh = null
var wheel_h := 0.0      # Abstand Steinmitte -> Scheibe (Stein-Einheiten)
var wheel_a := 0.0
var wheel_spin := 0.6
var state := "play"     # play | eval | done
var pressure := 0.0
var wheel_drop := 0.0
var speed_k := 1.0
var ev: Dictionary = {}

var _btn_grind := false
var _rmb := false
var _drag = null
var _stroke_cut := false
var _cut_any := false
var _last_index := 0
var _shake := Juice.Shake.new()
var _tension := 0.0
var _confirm_t := 0.0
var _spd := 1.0         # Tempo der Auswertung (Klick = schneller)
var _unlocked := 0      # mit diesem Stein neu freigeschaltete Schwierigkeit (0 = keine)

# Schönheit live: Wie nah ist der Stein an der Zielform? Wird im Hintergrund gerechnet,
# damit das Schleifen nicht ruckelt. Der Stein wird umso klarer und funkelnder, je näher er kommt.
var _q_task := -1
var _q_result := 0.0
var _q_target := 0.0
var _q_dirty := true
var _q_cool := 0.0
var _q_shown := 0.0
var _show3d := false    # ab der Enthüllung: Stein kippt Richtung Maus (Fake-3D), beim Schleifen nie
var _t3d := 0.0

var _rig: Node2D
var _back: Node2D
var _wheel: Node2D
var _gem: GemRenderer
var _front: Node2D
var _sparks: CPUParticles2D
var _dust: CPUParticles2D
var _stage: Control
var _ui: Control        # alles, was beim Schleifen am Rand liegt (Zettel, Schilder)
var _finish_btn: Button
var _vignette: ColorRect
var _dim: ColorRect

# Auswertung
var _ov_phase := ""          # "" | form | size
var _ov_p := 0.0             # Fortschritt der Einblendung 0..1
var _ov_a := 1.0             # Deckkraft
var _slip: Control
var _slip_box: VBoxContainer
var _alpha_end := 0.0
var _holder_a := 1.0
var _name_edit: LineEdit

static var _serif: Font
static var _serif_bold: Font
static var _serif_italic: Font

# ------------------------------------------------------------------ Schrift & Laden-Look
static func serif(bold: bool = false, italic: bool = false) -> Font:
	if _serif == null:
		for v in [[false, false], [true, false], [false, true]]:
			var f := SystemFont.new()
			f.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Georgia", "Times New Roman", "serif"])
			f.font_weight = 700 if v[0] else 400
			f.font_italic = v[1]
			f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			if v[0]:
				_serif_bold = f
			elif v[1]:
				_serif_italic = f
			else:
				_serif = f
	if bold:
		return _serif_bold
	return _serif_italic if italic else _serif

static func ink_label(text: String, size: int, col: Color = INK, bold: bool = false, italic: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", serif(bold, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Holzschild als Knopf. Ohne Bild: dunkles Holz als Fläche.
static func plaque(text: String, size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", serif(true))
	b.add_theme_font_size_override("font_size", size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("#f3e3c3"))
	b.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.03, 0.9))
	b.add_theme_constant_override("outline_size", 4)
	var tex := Data.tex("ui_plaque")
	var states := {"normal": Color(0.62, 0.5, 0.42), "hover": Color(0.75, 0.62, 0.52), "pressed": Color(0.48, 0.38, 0.32), "disabled": Color(0.4, 0.36, 0.34)}
	for k in states:
		var sb: StyleBox
		if tex:
			var st := StyleBoxTexture.new()
			st.texture = tex
			st.texture_margin_left = tex.get_width() * 0.12
			st.texture_margin_right = tex.get_width() * 0.12
			st.texture_margin_top = tex.get_height() * 0.2
			st.texture_margin_bottom = tex.get_height() * 0.2
			st.modulate_color = states[k]
			sb = st
		else:
			var sf := StyleBoxFlat.new()
			sf.bg_color = Color("#4a2f1c") * states[k]
			sf.set_corner_radius_all(6)
			sf.border_color = Color("#2a190d")
			sf.set_border_width_all(2)
			sb = sf
		sb.content_margin_left = 26
		sb.content_margin_right = 26
		sb.content_margin_top = 10
		sb.content_margin_bottom = 12
		b.add_theme_stylebox_override(k, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_entered.connect(func(): Sfx.play("hover", 0.8, -10.0))
	b.pressed.connect(func(): Sfx.play("click", 0.8, -4.0))
	return b

## Ein Stück Pergament (Bild) mit einem Inhalts-Container darauf.
func _parchment(pos: Vector2, size: Vector2, rot_deg: float, margin: Vector4) -> Dictionary:
	var root := Control.new()
	root.position = pos
	root.size = size
	root.pivot_offset = size / 2.0
	root.rotation_degrees = rot_deg
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := Data.tex("ui_parchment")
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tr)
	else:
		var cr := ColorRect.new()
		cr.color = Color("#efe1c0")
		cr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(cr)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", int(margin.x))
	m.add_theme_constant_override("margin_top", int(margin.y))
	m.add_theme_constant_override("margin_right", int(margin.z))
	m.add_theme_constant_override("margin_bottom", int(margin.w))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	return {"root": root, "box": v}

# ------------------------------------------------------------------ Aufbau
func setup(st: Dictionary) -> void:
	stone = st
	shape = Data.shape_of(st)
	rough = st.get("R0", st.R)
	r = st.R.duplicate()
	if st.has("mask"):
		mask = st.mask.duplicate()
		_cut_any = true
	else:
		mask = []
		mask.resize(360)
		mask.fill(0)
	var m := 0.0
	for v in rough:
		m = maxf(m, float(v))
	us = STAGE_RADIUS / m
	alpha = float(st.get("alpha", randf() * 360.0))
	_last_index = floori(alpha / INDEX_STEP)
	speed_k = Data.TIER_SPEED[clampi(int(st.grade), 1, 3)]
	wheel_h = Data.max_proj(r, fposmod(90.0 - alpha, 360.0)) + LIFT

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/bg/workshop.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_dim = ColorRect.new()
	_dim.color = Color(0.08, 0.05, 0.04, 0.45)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_stage_input)
	add_child(_stage)
	_wheel = Node2D.new()
	_wheel.draw.connect(_draw_wheel)
	_stage.add_child(_wheel)
	_rig = Node2D.new()
	_rig.position = _rig_pos()
	_stage.add_child(_rig)
	_back = Node2D.new()
	_back.draw.connect(_draw_back)
	_rig.add_child(_back)
	_gem = GemRenderer.new()
	_gem.unit_scale = us
	_gem.configure(stone)
	_gem.set_stone(r, Data.GEM_TYPES[stone.type].color, mask)
	_rig.add_child(_gem)
	_front = Node2D.new()
	_front.draw.connect(_draw_front)
	_rig.add_child(_front)
	_sparks = _make_sparks()
	_stage.add_child(_sparks)
	_dust = _make_dust()
	_stage.add_child(_dust)
	_sparks.position = WHEEL_TOP
	_dust.position = WHEEL_TOP

	_vignette = ColorRect.new()
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://shaders/vignette.gdshader")
	_vignette.material = vm
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	_build_ui()
	Sfx.loop("wheel_hum", -14.0, 0.8)
	Sfx.play("whoosh", 0.9, -6.0)
	_gem.scale = Vector2(0.6, 0.6)
	_gem.create_tween().tween_property(_gem, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _rig_pos() -> Vector2:
	return WHEEL_TOP - Vector2(0, wheel_h * us)

func _build_ui() -> void:
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	# Auftragszettel: nur die Form.
	var p := _parchment(Vector2(990, 40), Vector2(240, 300), 2.5, Vector4(34, 34, 34, 40))
	_ui.add_child(p.root)
	var head := ink_label("Auftrag", 22, INK_SOFT, false, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.box.add_child(head)
	var icon := Control.new()
	icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_order_icon.bind(icon))
	p.box.add_child(icon)
	# Schilder unten rechts
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.position = Vector2(1000, 500)
	col.size = Vector2(240, 0)
	_ui.add_child(col)
	var hold := plaque("Schleifen", 26)
	hold.custom_minimum_size.y = 76
	hold.button_down.connect(_set_btn_grind.bind(true))
	hold.button_up.connect(_set_btn_grind.bind(false))
	col.add_child(hold)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bq := plaque("Zurück", 18)
	_finish_btn = plaque("Fertig", 20)
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_btn.size_flags_stretch_ratio = 1.3
	bq.pressed.connect(_cancel)
	_finish_btn.pressed.connect(_finish_pressed)
	row.add_child(bq)
	row.add_child(_finish_btn)
	col.add_child(row)
	# Tastenhinweis, ganz leise
	var keys := ink_label("A / D  drehen     Leertaste  schleifen     Shift  fein", 14, Color(1, 0.94, 0.85, 0.4), false, true)
	keys.position = Vector2(24, 690)
	_ui.add_child(keys)
	_ui.modulate.a = 0.0
	_ui.create_tween().tween_property(_ui, "modulate:a", 1.0, 0.4)

func _draw_order_icon(c: Control) -> void:
	var vs := GemEval.vertices(shape.facets, 0.0, 1.0)
	var m := 0.0
	for p in vs:
		m = maxf(m, maxf(absf(p.x) / (c.size.x * 0.5), absf(p.y) / (c.size.y * 0.5)))
	var pts := PackedVector2Array()
	for p in vs:
		pts.append(c.size / 2.0 + p / m * 0.8)
	c.draw_colored_polygon(pts, Color(Data.GEM_TYPES[stone.type].color, 0.18))
	pts.append(pts[0])
	c.draw_polyline(pts, INK, 2.5, true)

func _set_btn_grind(v: bool) -> void:
	_btn_grind = v

# ------------------------------------------------------------------ Partikel
func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 90
	p.lifetime = 0.55
	p.emitting = false
	p.local_coords = false
	p.direction = Vector2(-1, -0.6)
	p.spread = 40.0
	p.gravity = Vector2(0, 1400)
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 620.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(26, 2)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.85, 1))
	g.set_color(1, Color(1, 0.45, 0.1, 0))
	g.add_point(0.35, Color(1, 0.8, 0.35, 1))
	p.color_ramp = g
	return p

func _make_dust() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 40
	p.lifetime = 1.4
	p.emitting = false
	p.local_coords = false
	p.texture = UI.radial_tex()
	p.direction = Vector2(0, -1)
	p.spread = 60.0
	p.gravity = Vector2(0, -40)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.35
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(30, 4)
	var c: Color = Data.GEM_TYPES[stone.type].color.lerp(Color(0.85, 0.82, 0.78), 0.6)
	var g := Gradient.new()
	g.set_color(0, Color(c, 0.45))
	g.set_color(1, Color(c, 0))
	p.color_ramp = g
	return p

func _burst(pos: Vector2, col: Color, amount: int, speed: float, gravity: float = 0.0) -> void:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.texture = UI.radial_tex()
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.22
	p.spread = 180.0
	p.gravity = Vector2(0, gravity)
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.6
	p.damping_max = speed * 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(col, 0))
	g.add_point(0.3, col)
	p.color_ramp = g
	p.position = pos
	_rig.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

# ------------------------------------------------------------------ Eingabe
func _stage_input(e: InputEvent) -> void:
	if state == "eval":
		if e is InputEventMouseButton and e.pressed:
			_spd = 4.0   # Auswertung beschleunigen
		return
	if state != "play":
		return
	var fine := Input.is_physical_key_pressed(KEY_SHIFT)
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_drag = e.position.x if e.pressed else null
			MOUSE_BUTTON_RIGHT:
				_rmb = e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed and not grinding:
					alpha -= 0.25 if fine else 1.0
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed and not grinding:
					alpha += 0.25 if fine else 1.0
	elif e is InputEventMouseMotion and _drag != null and not grinding:
		alpha += (e.position.x - _drag) * (0.06 if fine else 0.3)
		_drag = e.position.x

func _unhandled_key_input(e: InputEvent) -> void:
	if state == "eval" and e.is_pressed():
		_spd = 4.0

func _cur_phi() -> float:
	return fposmod(90.0 - alpha, 360.0)

# ------------------------------------------------------------------ Spielschleife
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if state == "play":
		_play_step(dt)
		_rig.position = _rig_pos()
	_stage.position = _shake.update(dt)
	wheel_a += dt * wheel_spin
	_update_quality(dt)
	_update_tilt(dt)
	_gem.rot_deg = alpha
	_gem.refresh()
	_back.queue_redraw()
	_wheel.queue_redraw()
	_front.queue_redraw()
	var vm: ShaderMaterial = _vignette.material
	vm.set_shader_parameter("strength", 0.45 + 0.35 * _tension)
	vm.set_shader_parameter("softness", 0.55 - 0.2 * _tension)
	if _confirm_t > 0.0:
		_confirm_t -= dt
		if _confirm_t <= 0.0 and state == "play":
			_finish_btn.text = "Fertig"

func _play_step(dt: float) -> void:
	var fine := Input.is_physical_key_pressed(KEY_SHIFT)
	var rot := 0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		rot -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		rot += 1
	var want := _btn_grind or _rmb or Input.is_physical_key_pressed(KEY_SPACE)
	if want and not grinding:
		_start_grind()
	elif not want and grinding:
		grinding = false
	if not grinding and rot != 0:
		rot_held += dt
		var spd := 3.0 if fine else 14.0 + minf(80.0, rot_held * 90.0)
		alpha += rot * spd * dt
	elif rot == 0:
		rot_held = 0.0
	# Teilkopf: gleichmäßiges Klicken beim Drehen. Verrät nichts über die Zielform,
	# erlaubt aber Abzählen – eine Fertigkeit, kein Hinweis.
	var idx := floori(alpha / INDEX_STEP)
	if idx != _last_index:
		_last_index = idx
		Sfx.play("tick", 1.0, -12.0, 0.02)

	var phi := _cur_phi()
	var proj := Data.max_proj(r, phi)
	if grinding:
		grind_t += dt
		var speed: float
		if fine:
			speed = 3.5 * speed_k
			pressure = lerpf(pressure, 0.15, dt * 8.0)
		else:
			var ramp := minf(1.0, grind_t / 1.4)
			speed = (7.0 + 33.0 * ramp * ramp) * speed_k
			pressure = ramp
		# Erst absenken bis zur Scheibe, dann frisst sie sich hinein.
		if hh == null:
			hh = wheel_h
		if hh > proj:
			hh = maxf(proj, hh - 90.0 * dt)
		else:
			hh = maxf(hh - speed * dt, MIN_H)
		if hh < proj:
			_stroke_cut = true
			_cut_any = true
			Data.apply_cut(r, mask, phi, hh)
			_q_dirty = true
		wheel_h = hh
		wheel_spin = lerpf(wheel_spin, 14.0, dt * 3.0)
		_sparks.emitting = _stroke_cut
		_dust.emitting = _stroke_cut
		_sparks.speed_scale = 0.8 + pressure * 0.8
		if _stroke_cut:
			_shake.add(dt * (0.2 + pressure * 0.8))
			Sfx.loop("grind_loop", lerpf(-12.0, -2.0, pressure), 0.85 + pressure * 0.45)
		Sfx.loop("wheel_hum", -10.0, 1.0 + pressure * 0.4)
	else:
		hh = null
		_stroke_cut = false
		wheel_h = lerpf(wheel_h, proj + LIFT, 1.0 - exp(-dt * 8.0))
		wheel_spin = lerpf(wheel_spin, 0.8, dt * 2.0)
		pressure = lerpf(pressure, 0.0, dt * 6.0)
		_sparks.emitting = false
		_dust.emitting = false
		Sfx.stop_loop("grind_loop")
		Sfx.loop("wheel_hum", -14.0, 0.8)
	_tension = lerpf(_tension, pressure if _stroke_cut else 0.0, 1.0 - exp(-dt * 4.0))

## Holt fertige Messungen ab, startet neue (höchstens alle 0,25 s) und lässt den Glanz weich nachziehen.
func _update_quality(dt: float) -> void:
	if _q_task != -1 and WorkerThreadPool.is_task_completed(_q_task):
		WorkerThreadPool.wait_for_task_completion(_q_task)
		_q_task = -1
		_q_target = _q_result
	_q_cool -= dt
	if state == "play" and _q_dirty and _q_task == -1 and _q_cool <= 0.0:
		_q_dirty = false
		_q_cool = 0.25
		_q_task = WorkerThreadPool.add_task(_measure_quality.bind(r.duplicate(), mask.duplicate(), shape))
	if state == "play":
		var k := 1.0 - exp(-dt * (2.5 if _q_target > _q_shown else 5.0))
		_q_shown = lerpf(_q_shown, _q_target, k)
		_gem.set_quality(_q_shown)

## Ergebnis: Der fertige Stein neigt sich zur Maus und wiegt sich leise, als hielte man ihn in der Hand.
func _update_tilt(dt: float) -> void:
	if not _show3d:
		return
	_t3d += dt
	var gp := _gem.get_global_transform_with_canvas().origin
	var rel := (get_global_mouse_position() - gp) / 380.0
	var want := rel.limit_length(1.0) * 0.24
	want += Vector2(sin(_t3d * 0.7), cos(_t3d * 0.53)) * 0.05
	var k := 1.0 - exp(-dt * 3.5)
	_gem.tilt = _gem.tilt.lerp(want * minf(1.0, _t3d / 0.8), k)

## Läuft im Hintergrund (nur Rechnen, keine Szene anfassen).
func _measure_quality(rr: Array, mm: Array, sh: Dictionary) -> void:
	var fit := GemEval.shape_fit(rr, sh)
	var crust := 0.0
	for v in mm:
		if int(v) == 0:
			crust += 1.0
	_q_result = GemRenderer.quality_from(float(fit.rms), crust / maxf(1.0, mm.size()))

func _start_grind() -> void:
	grinding = true
	grind_t = 0.0
	_stroke_cut = false

# ------------------------------------------------------------------ Zeichnen
func _draw_back() -> void:
	var col: Color = Data.GEM_TYPES[stone.type].color
	var t := UI.radial_tex()
	_back.draw_texture_rect(t, Rect2(-330, -330, 660, 660), false, Color(1, 0.85, 0.6, 0.22))
	_back.draw_texture_rect(t, Rect2(-240, -240, 480, 480), false, Color(col, 0.25 + 0.2 * _tension))
	if state == "play" or _holder_a > 0.0:
		# Kittstock: hält den Stein von oben und drückt ihn auf die Scheibe.
		var a := _holder_a
		_back.draw_rect(Rect2(-13, -900, 26, 900), Color(0.33, 0.21, 0.12, a))
		_back.draw_rect(Rect2(-13, -900, 8, 900), Color(0.48, 0.32, 0.19, a))
		_back.draw_rect(Rect2(-18, -70, 36, 18), Color(0.62, 0.48, 0.24, a))
		_back.draw_rect(Rect2(-18, -70, 36, 5), Color(0.82, 0.68, 0.38, a))
		_back.draw_circle(Vector2.ZERO, 22.0, Color(0.22, 0.14, 0.08, a))

func _draw_wheel() -> void:
	var c := _wheel
	var wc := WHEEL_TOP + Vector2(0, WHEEL_RAD + wheel_drop)
	var rad := WHEEL_RAD
	var tex := Data.tex("obj_wheel")
	c.draw_texture_rect(UI.radial_tex(), Rect2(wc - Vector2(rad, rad) * 1.25, Vector2(rad, rad) * 2.5), false, Color(0, 0, 0, 0.35))
	if tex:
		c.draw_set_transform(wc, wheel_a, Vector2(2.0 * rad / tex.get_width(), 2.0 * rad / tex.get_height()))
		c.draw_texture(tex, -tex.get_size() / 2.0, Color(0.78, 0.74, 0.7))
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		c.draw_circle(wc, rad, Color("#a9a39a"))
	if wheel_spin > 3.0:
		var a := clampf((wheel_spin - 3.0) / 10.0, 0.0, 1.0) * 0.35
		for i in 3:
			var start := wheel_a * 1.7 + i * TAU / 3.0
			c.draw_arc(wc, rad * (0.55 + i * 0.13), start, start + 1.2, 16, Color(1, 1, 1, a), 3.0, true)
	c.draw_arc(wc, rad, 0, TAU, 128, Color(0.35, 0.33, 0.32), 6.0, true)

## Stein-Koordinaten -> Bildschirm (relativ zur Steinmitte), mit der aktuellen Drehung.
func _to_view(p: Vector2) -> Vector2:
	return p.rotated(deg_to_rad(alpha)) * us

func _draw_front() -> void:
	if _ov_phase == "" or ev.is_empty():
		return
	var c := _front
	var fit: Dictionary = ev.fit
	if _ov_phase == "form":
		var center: Vector2 = fit.center
		var dev: PackedFloat32Array = fit.dev
		var tgt: PackedFloat32Array = fit.target
		var inr: float = fit.s * _min_d()
		var upto := int(360.0 * _ov_p)
		# Abweichungsflächen: rot = zu tief (fehlt Material), bernstein = Überstand.
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for i in upto:
			var j := (i + 1) % 360
			var d0: float = dev[i]
			if absf(d0) < 0.004:
				continue
			var a0 := deg_to_rad(i)
			var a1 := deg_to_rad(i + 1)
			var t0: float = tgt[i]
			var t1: float = tgt[j]
			var f0: float = t0 + d0 * inr
			var f1: float = t1 + float(dev[j]) * inr
			var col := Color(1.0, 0.25, 0.3, 0.75 * _ov_a) if d0 < 0.0 else Color(1.0, 0.72, 0.2, 0.7 * _ov_a)
			var b := pts.size()
			pts.append_array(PackedVector2Array([
				_to_view(center + Vector2.from_angle(a0) * t0), _to_view(center + Vector2.from_angle(a0) * f0),
				_to_view(center + Vector2.from_angle(a1) * f1), _to_view(center + Vector2.from_angle(a1) * t1)]))
			cols.append_array(PackedColorArray([col, col, col, col]))
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
		if not idx.is_empty():
			RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), idx, pts, cols)
		# Rohe, ungeschliffene Stellen: dicke dunkle Linie auf dem Umriss.
		for i in upto:
			if int(mask[i]) != 0:
				continue
			var q0 := _to_view(Vector2.from_angle(deg_to_rad(i)) * float(r[i]))
			var q1 := _to_view(Vector2.from_angle(deg_to_rad(i + 1)) * float(r[(i + 1) % 360]))
			c.draw_line(q0, q1, Color(0.16, 0.1, 0.06, 0.9 * _ov_a), 7.0, true)
			c.draw_line(q0, q1, Color(0.55, 0.45, 0.35, 0.9 * _ov_a), 3.0, true)
		# Die perfekte Form, bestmöglich daraufgelegt.
		var vs := GemEval.vertices(shape.facets, fit.rot, fit.s)
		var n := vs.size()
		var shown := int(ceil(n * _ov_p))
		for k in shown:
			var p0 := _to_view(center + vs[k])
			var p1 := _to_view(center + vs[(k + 1) % n])
			c.draw_line(p0, p1, Color(0, 0, 0, 0.45 * _ov_a), 5.0, true)
			c.draw_dashed_line(p0, p1, Color(1, 1, 1, 0.95 * _ov_a), 2.5, 10.0, true, true)
		# Abweichung pro Seite als Zahl, wo es wirklich daneben liegt.
		if _ov_p >= 1.0:
			var fd: Array = fit.facet_dev
			var font := serif(true)
			for k in shape.facets.size():
				var d: float = fd[k]
				if absf(d) < 0.015:
					continue
				var phi := deg_to_rad(float(shape.facets[k][0]) + fit.rot)
				var h: float = fit.s * float(shape.facets[k][1])
				var pos := _to_view(center + Vector2.from_angle(phi) * (h + 26.0 / us))
				var txt := "%+d" % roundi(d * 100.0)
				var col := Color(1.0, 0.5, 0.5) if d < 0.0 else Color(1.0, 0.82, 0.4)
				var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
				c.draw_string_outline(font, pos + Vector2(-w / 2.0, 8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.8 * _ov_a))
				c.draw_string(font, pos + Vector2(-w / 2.0, 8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(col, _ov_a))
	elif _ov_phase == "size":
		# Rohling (wie er ankam) und der größte Stein, der darin gesteckt hätte.
		var rp := PackedVector2Array()
		for i in range(0, 361, 2):
			var a := deg_to_rad(i % 360)
			rp.append(_to_view(Vector2.from_angle(a) * float(rough[i % 360])))
		c.draw_polyline(rp, Color(1, 1, 1, 0.35 * _ov_a), 2.0, true)
		var mx: Dictionary = ev.max
		var vs := GemEval.vertices(shape.facets, mx.rot, mx.s, mx.t)
		var n := vs.size()
		var shown := int(ceil(n * _ov_p))
		for k in shown:
			var p0 := _to_view(vs[k])
			var p1 := _to_view(vs[(k + 1) % n])
			c.draw_line(p0, p1, Color(0, 0, 0, 0.45 * _ov_a), 5.0, true)
			c.draw_dashed_line(p0, p1, Color(UI.GOLD, 0.95 * _ov_a), 3.0, 12.0, true, true)

func _min_d() -> float:
	var m := 1.0e9
	for f in shape.facets:
		m = minf(m, float(f[1]))
	return m

# ------------------------------------------------------------------ Zurück / Fertig
func _cancel() -> void:
	if state != "play":
		return
	# Was abgeschliffen ist, bleibt ab. Kein Neuanfang durch Abbrechen.
	if _cut_any:
		if not stone.has("R0"):
			stone.R0 = rough.duplicate()
		stone.R = r.duplicate()
		stone.mask = mask.duplicate()
		stone.alpha = alpha
		Game.save()
	_stop_sounds()
	cancelled.emit()

func _stop_sounds() -> void:
	Sfx.stop_loop("grind_loop")
	Sfx.stop_loop("wheel_hum")

func _exit_tree() -> void:
	if _q_task != -1:
		WorkerThreadPool.wait_for_task_completion(_q_task)
		_q_task = -1
	_stop_sounds()

## Erster Klick fragt nach, zweiter Klick bewertet. Danach gibt es kein Zurück.
func _finish_pressed() -> void:
	if state != "play":
		return
	if _confirm_t <= 0.0:
		_confirm_t = 3.0
		_finish_btn.text = "Sicher?"
		Juice.pulse(_finish_btn, 1.08)
		return
	_finish()

func _finish() -> void:
	if state != "play":
		return
	state = "eval"
	grinding = false
	_btn_grind = false
	_rmb = false
	_tension = 0.0
	_sparks.emitting = false
	_dust.emitting = false
	_stop_sounds()
	ev = GemEval.evaluate(r, rough, mask, shape)
	var gem := {"id": stone.id, "type": stone.type, "grade": stone.grade, "shape": stone.get("shape", ""),
		"R": r.duplicate(), "q": ev.total, "s": ev.shape, "z": ev.size, "rarity": ev.rarity,
		"ct": snappedf(ev.ct, 0.01), "name": "",
		"vq": snappedf(minf(1.0, GemRenderer.quality_from(float(ev.fit.rms), 0.0) + 0.05 * int(ev.rarity)), 0.001)}
	# Sofort speichern: wer jetzt abbricht, bekommt trotzdem genau diesen Stein.
	var stones: Array = Game.s.stones
	for i in range(stones.size() - 1, -1, -1):
		if stones[i].id == stone.id:
			stones.remove_at(i)
	Game.s.gems.append(gem)
	Game.s.crafts += 1
	Game.refill_stones()   # sofort ein neuer, zufälliger Rohstein derselben Schwierigkeit
	_unlocked = Game.check_unlock(gem)
	Game.save()
	_evaluate_show(gem)

# ------------------------------------------------------------------ Auswertung
func _wait(t: float) -> void:
	await get_tree().create_timer(t / _spd).timeout

func _evaluate_show(gem: Dictionary) -> void:
	var fit: Dictionary = ev.fit
	var sym: float = shape.sym
	# Am Ende so drehen, dass die Form aufrecht steht wie auf dem Auftragszettel.
	var disp := alpha + float(fit.rot)
	var delta := -(fposmod(disp + sym / 2.0, sym) - sym / 2.0)
	_alpha_end = alpha + 360.0 + delta
	Sfx.play("whoosh", 0.8)
	var tw := create_tween().set_parallel()
	tw.tween_property(_ui, "modulate:a", 0.0, 0.3)
	tw.tween_property(self, "_holder_a", 0.0, 0.4)
	tw.tween_property(self, "wheel_drop", 500.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "color:a", 0.8, 0.6)
	tw.tween_property(_rig, "position", Vector2(430, 400), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "scale", Vector2(1.05, 1.05), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "alpha", _alpha_end, 1.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	await tw.finished
	alpha = _alpha_end
	_ui.visible = false
	await _wait(0.4)

	# Gutachten: ein Zettel, wenige Zahlen.
	var p := _parchment(Vector2(890, 60), Vector2(340, 470), -1.5, Vector4(46, 46, 46, 50))
	_slip = p.root
	_slip_box = p.box
	add_child(_slip)
	var head := ink_label("Gutachten", 26, INK_SOFT, false, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slip_box.add_child(head)
	_slip_box.add_child(_ink_rule())
	_slip.modulate.a = 0.0
	_slip.position.y += 30
	var sp := create_tween().set_parallel()
	sp.tween_property(_slip, "modulate:a", 1.0, 0.35)
	sp.tween_property(_slip, "position:y", _slip.position.y - 30, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Sfx.play("whoosh", 1.4, -10.0)
	await _wait(0.5)

	# ---------- 1. Form
	_ov_phase = "form"
	_ov_a = 1.0
	_ov_p = 0.0
	var ow := create_tween()
	ow.tween_property(self, "_ov_p", 1.0, 1.4 / _spd).set_trans(Tween.TRANS_SINE)
	var pen := roundi(float(ev.crust_penalty) * 100.0)
	var form_num := _score_line("Form", ("−%d rohe Stellen" % pen) if pen > 0 else "", Color("#9c2a22"))
	await ow.finished
	await _count_to(form_num, ev.shape, 1.2)
	await _wait(1.8)

	# ---------- 2. Größe
	var fade := create_tween()
	fade.tween_property(self, "_ov_a", 0.0, 0.35 / _spd)
	await fade.finished
	_ov_phase = "size"
	_ov_p = 0.0
	_ov_a = 1.0
	var sw := create_tween()
	sw.tween_property(self, "_ov_p", 1.0, 1.1 / _spd).set_trans(Tween.TRANS_SINE)
	var size_num := _score_line("Größe", "%s / %s ct" % [_ct(ev.ct), _ct(ev.ct_max)])
	await sw.finished
	await _count_to(size_num, ev.size, 1.2)
	await _wait(1.5)

	# ---------- 3. Gesamt: Zeiger läuft durch die Seltenheiten und bremst
	_slip_box.add_child(_ink_rule())
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(240, 30)
	bar.set_meta("v", 0.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_total_bar.bind(bar))
	_slip_box.add_child(bar)
	await _wait(0.3)
	await _sweep_total(bar, ev.total)
	await _stamp_rarity(gem)
	_show_result_ui(gem)

func _ink_rule() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 14)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): c.draw_line(Vector2(c.size.x * 0.1, 7), Vector2(c.size.x * 0.9, 7), Color(INK, 0.35), 1.5, true))
	return c

## Eine Zeile auf dem Gutachten: Name links, Zahl rechts, darunter klein ein Zusatz.
func _score_line(name: String, sub: String, sub_col: Color = INK_SOFT) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nl := ink_label(name, 26, INK, true)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(nl)
	var num := ink_label("0", 44, INK, true)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.custom_minimum_size.x = 100
	row.add_child(num)
	_slip_box.add_child(row)
	_fade_in(row)
	if sub != "":
		var sl := ink_label(sub, 16, sub_col, false, true)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_slip_box.add_child(sl)
		_fade_in(sl)
	return num

func _count_to(num: Label, v: float, dur: float) -> void:
	var steps := 34
	var shown := -1
	for i in steps + 1:
		var x := v * ease(float(i) / steps, 0.35)
		var p := roundi(x * 100.0)
		if p != shown:
			shown = p
			num.text = str(p)
			Sfx.play("count", 0.8 + float(i) / steps * 0.7, -10.0, 0.0)
		await get_tree().create_timer(dur / steps / _spd).timeout
	num.add_theme_color_override("font_color", _score_ink(v))
	Juice.pulse(num, 1.2)
	if v >= 0.9:
		Sfx.play("good", 1.2, -4.0)

func _score_ink(v: float) -> Color:
	if v >= 0.9: return Color("#9a6b00")
	if v >= 0.7: return Color("#2f6b3a")
	if v >= 0.45: return INK
	return Color("#9c2a22")

## Skala auf dem Gutachten: Abschnitte je Seltenheit, ein Zeiger läuft hindurch.
func _draw_total_bar(bar: Control) -> void:
	var w := bar.size.x
	var y0 := 8.0
	var h := 12.0
	var v: float = bar.get_meta("v")
	var rs: Array = Data.RARITIES
	for i in rs.size():
		var x0: float = rs[i].min * w
		var x1: float = (rs[i + 1].min if i + 1 < rs.size() else 1.0) * w
		var col: Color = rs[i].color.darkened(0.15)
		bar.draw_rect(Rect2(x0, y0, x1 - x0, h), Color(col, 0.22))
		var fx := clampf(v * w, x0, x1)
		if fx > x0:
			bar.draw_rect(Rect2(x0, y0, fx - x0, h), Color(col, 0.9))
		if i > 0:
			bar.draw_line(Vector2(x0, y0 - 4), Vector2(x0, y0 + h + 4), Color(INK, 0.6), 1.5)
	bar.draw_rect(Rect2(0, y0, w, h), Color(INK, 0.5), false, 1.0)
	var px := v * w
	bar.draw_colored_polygon(PackedVector2Array([Vector2(px - 6, y0 - 9), Vector2(px + 6, y0 - 9), Vector2(px, y0 - 1)]), INK)
	bar.draw_line(Vector2(px, y0), Vector2(px, y0 + h), INK, 2.0)

func _sweep_total(bar: Control, v: float) -> void:
	var rs: Array = Data.RARITIES
	var passed := 0
	var steps := 70
	var dur := 3.2
	for i in steps + 1:
		var tt := float(i) / steps
		var x := v * (1.0 - pow(1.0 - tt, 3.0))   # bremst zum Schluss: Spannung
		bar.set_meta("v", x)
		bar.queue_redraw()
		while passed + 1 < rs.size() and x >= rs[passed + 1].min:
			passed += 1
			Sfx.play("tink", 0.9 + passed * 0.15, -2.0, 0.0)
			_shake.add(0.12 + passed * 0.05)
		if i % 3 == 0:
			Sfx.play("count", 0.7 + tt * 0.9, -12.0, 0.0)
		await get_tree().create_timer(dur / steps / _spd).timeout

func _stamp_rarity(gem: Dictionary) -> void:
	var rr: int = ev.rarity
	var rd: Dictionary = Data.RARITIES[rr]
	var col: Color = rd.color
	await _wait(0.5)
	var rays := ColorRect.new()
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://shaders/rays.gdshader")
	rm.set_shader_parameter("ray_color", col.lightened(0.2))
	rm.set_shader_parameter("intensity", 0.15 + rr * 0.2)
	rays.material = rm
	rays.size = Vector2(900, 900)
	rays.position = Vector2(-450, -450)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.modulate.a = 0.0
	_rig.add_child(rays)
	_rig.move_child(rays, 0)
	create_tween().tween_property(rays, "modulate:a", 1.0, 0.6)
	create_tween().tween_property(self, "_ov_a", 0.0, 0.4)
	_gem.polish_all = 1.0
	_gem.set_sparkle(0.3 + rr * 0.15)
	_show3d = true
	create_tween().tween_method(_gem.set_quality, _gem.quality, float(gem.vq), 0.9).set_trans(Tween.TRANS_SINE)
	create_tween().tween_method(_gem.set_sweep, -160.0, 160.0, 0.8).set_trans(Tween.TRANS_SINE)
	Sfx.play("reveal", 1.0, -2.0, 0.0)
	# Siegel aufs Gutachten
	var seal := _make_seal(col)
	_slip.add_child(seal)
	seal.position = Vector2(_slip.size.x / 2.0 - 60, _slip.size.y - 175)
	seal.pivot_offset = Vector2(60, 60)
	seal.scale = Vector2(2.6, 2.6)
	seal.modulate.a = 0.0
	seal.rotation_degrees = randf_range(-14, 14)
	# Seltenheit groß über dem Stein
	var lbl := ink_label(rd.name, 76, col.lightened(0.2), true)
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.9))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.add_theme_color_override("font_shadow_color", Color(col, 0.5))
	lbl.add_theme_constant_override("shadow_offset_y", 0)
	lbl.add_theme_constant_override("shadow_outline_size", 28)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(760, 100)
	lbl.position = Vector2(430 - 380, 36)
	lbl.pivot_offset = lbl.size / 2.0
	lbl.scale = Vector2(2.2, 2.2)
	lbl.modulate.a = 0.0
	add_child(lbl)
	var st := create_tween().set_parallel()
	st.tween_property(lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	st.tween_property(lbl, "modulate:a", 1.0, 0.12)
	st.tween_property(seal, "scale", Vector2.ONE, 0.2).set_delay(0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	st.tween_property(seal, "modulate:a", 1.0, 0.1).set_delay(0.08)
	await st.finished
	Sfx.play("stamp")
	_shake.add(0.4 + rr * 0.15)
	_burst(Vector2.ZERO, col.lightened(0.3), 20 + rr * 25, 300.0 + rr * 120.0)
	if rr >= 3:
		Sfx.play("perfect", 0.9, 0.0, 0.0)
		_burst(Vector2.ZERO, Color(1, 0.9, 0.6), 60, 700.0)
		Juice.hitstop(get_tree(), 0.08)
		_show_showpiece(col)
	elif rr >= 2:
		Sfx.play("good", 1.1)
	await _wait(0.35)
	var stat := ink_label(Data.gem_desc(gem), 28, Color("#f3e3c3"), false, true)
	stat.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.85))
	stat.add_theme_constant_override("outline_size", 6)
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat.size = Vector2(760, 40)
	stat.position = Vector2(430 - 380, 128)
	add_child(stat)
	_fade_in(stat)
	await _wait(0.3)
	if _unlocked > 0:
		await _wait(0.6)
		var nl := ink_label("Neue Rohsteine: %s %s" % [Data.stars(_unlocked), Data.TIERS[_unlocked]], 30, Color("#ffe7a8"), true, true)
		nl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.9))
		nl.add_theme_constant_override("outline_size", 7)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.size = Vector2(760, 44)
		nl.position = Vector2(430 - 380, 172)
		add_child(nl)
		_fade_in(nl)
		Sfx.play("good", 0.8)

## Prunkstück: Bei Episch und Legendär wird aus dem geschliffenen Stein das gemalte Schmuckbild
## der Zielform in der Farbe der Steinart (gem_<form>_<art>). Die Bilder haben genau den Umriss
## der Zielform (tools/comfy/gem_guides.py) und werden nur noch auf die Größe gestreckt.
func _show_showpiece(rar_col: Color) -> void:
	var key: String = stone.get("shape", "")
	var tex := Data.tex("gem_%s_%s" % [key, stone.type])
	if tex == null:
		return
	var fit: Dictionary = ev.fit
	# Zielform, wie sie gerade auf dem Bildschirm steht (aufrecht, siehe _evaluate_show)
	var vs := GemEval.vertices(shape.facets, 0.0, float(fit.s))
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in vs:
		lo = lo.min(p)
		hi = hi.max(p)
	var want := (hi - lo) * us * 1.03
	var art := Vector2(tex.get_size())
	var holder := Node2D.new()
	holder.position = _to_view(fit.center) + (lo + hi) * 0.5 * us
	_rig.add_child(holder)
	for glow in [false, true]:
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.scale = want / art
		if glow:
			# leuchtende Kopie obendrauf: blitzt beim Erscheinen auf und klingt ab
			var m := CanvasItemMaterial.new()
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			sp.material = m
		sp.modulate = Color(1, 1, 1, 0)
		holder.add_child(sp)
		var tw := sp.create_tween()
		tw.tween_property(sp, "modulate:a", 0.6 if glow else 1.0, 0.5)
		if glow:
			tw.tween_property(sp, "modulate:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	holder.scale = Vector2(0.85, 0.85)
	holder.create_tween().tween_property(holder, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_gem.create_tween().tween_property(_gem, "modulate:a", 0.0, 0.5)
	_burst(holder.position, Color(1, 1, 1), 50, 500.0)
	_burst(holder.position, rar_col.lightened(0.3), 40, 380.0)
	Sfx.play("reveal", 1.3, -4.0, 0.0)

## Wachssiegel in der Farbe der Seltenheit (Bild, sonst gezeichnet).
func _make_seal(col: Color) -> Control:
	var c := Control.new()
	c.size = Vector2(120, 120)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := Data.tex("ui_seal")
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.modulate = col.lerp(Color(0.55, 0.1, 0.1), 0.15)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(tr)
	else:
		c.draw.connect(func():
			c.draw_circle(Vector2(60, 60), 54, col.darkened(0.2))
			c.draw_circle(Vector2(60, 60), 40, col)
			c.draw_arc(Vector2(60, 60), 46, 0, TAU, 48, col.darkened(0.35), 3.0, true))
	return c

func _ct(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")

## Einblenden ohne Positions-Animation (Kinder von Containern dürfen nicht verschoben werden).
func _fade_in(c: CanvasItem) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.25)

# ------------------------------------------------------------------ Abschluss
func _show_result_ui(gem: Dictionary) -> void:
	state = "done"
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.position = Vector2(905, 560)
	col.size = Vector2(310, 0)
	add_child(col)
	if int(gem.rarity) >= 3:
		_name_edit = LineEdit.new()
		_name_edit.max_length = 22
		_name_edit.placeholder_text = "Name …"
		_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_edit.add_theme_font_override("font", serif(false, true))
		_name_edit.add_theme_font_size_override("font_size", 22)
		_name_edit.add_theme_color_override("font_color", Color("#f3e3c3"))
		_name_edit.add_theme_color_override("font_placeholder_color", Color(1, 0.94, 0.85, 0.4))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.35)
		sb.border_color = Color(1, 0.9, 0.7, 0.35)
		sb.border_width_bottom = 2
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		_name_edit.add_theme_stylebox_override("normal", sb)
		_name_edit.add_theme_stylebox_override("focus", sb)
		col.add_child(_name_edit)
	_start_polish(gem, col)
	var b := plaque("Weiter", 22)
	b.custom_minimum_size.y = 60
	b.pressed.connect(_result_done.bind(gem))
	col.add_child(b)
	_fade_in(col)
	if _name_edit:
		_name_edit.grab_focus()

## Freiwilliges Polieren: Schleifstaub mit dem Tuch vom fertigen Stein wischen (PolishLayer).
func _start_polish(gem: Dictionary, col: VBoxContainer) -> void:
	var outline := PackedVector2Array()
	for p in _gem._outer():
		outline.append(p * _gem.scale + _gem.position)
	var pl := PolishLayer.new()
	pl.setup(outline, _gem)
	_rig.add_child(pl)
	var hint := ink_label("Noch etwas Schleifstaub drauf – mit gedrückter Maus über den Stein wischen. Ganz freiwillig.", 16, Color("#f3e3c3"), false, true)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 310
	col.add_child(hint)
	pl.polished.connect(func():
		gem.glanz = true
		Game.save()
		hint.text = "✦ Glanzpoliert!"
		hint.add_theme_color_override("font_color", Color("#ffe7a8"))
		hint.add_theme_font_size_override("font_size", 26))

func _result_done(gem: Dictionary) -> void:
	if _name_edit and _name_edit.text.strip_edges() != "":
		gem.name = _name_edit.text.strip_edges()
		Game.save()
	finished.emit(gem)
