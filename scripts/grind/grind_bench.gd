class_name GrindBench
extends Control
## Das Schleif-Minispiel.
## Der Spieler bekommt einen Auftrag (Zielform) und schleift ohne jede Hilfe: keine Ziellinie,
## keine Prozentanzeige, kein Einrasten. Erst wenn er selbst "Fertig" sagt, wird bewertet:
##   Form  – wie genau ist die Zielform getroffen (Drehung egal)?
##   Größe – wie groß ist der Stein im Vergleich zum größten, der in diesem Rohling steckte?
## Beides zusammen ergibt die Seltenheit, und die Seltenheit bestimmt die Werte.
##
## Drehen: Stein ziehen, Mausrad, A/D.  Schleifen: Leertaste, rechte Maustaste oder Knopf halten.
## Umschalt (Shift) hält man für feines Drehen und feines Schleifen.

signal finished(gem: Dictionary)
signal cancelled

const WHEEL_R := 150.0
const GEM_CENTER := Vector2(420, 300) # Steinmitte auf dem Bildschirm
const STAGE_RADIUS := 215.0           # so groß (Pixel) wird der Rohling dargestellt
const MIN_H := 18.0                   # näher an die Mitte kommt die Scheibe nicht
const INDEX_STEP := 5.0               # die Drehachse klickt alle 5° (wie ein Teilkopf)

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
var wheel_h := 0.0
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

var _rig: Node2D
var _back: Node2D
var _wheel: Node2D
var _gem: GemRenderer
var _front: Node2D
var _sparks: CPUParticles2D
var _dust: CPUParticles2D
var _stage: Control
var _panel: PanelContainer
var _pressure_bar: ProgressBar
var _finish_btn: Button
var _vignette: ColorRect
var _dim: ColorRect

# Auswertung
var _ov_phase := ""          # "" | form | size
var _ov_p := 0.0             # Fortschritt der Einblendung 0..1
var _ov_a := 1.0             # Deckkraft
var _res: PanelContainer
var _res_box: VBoxContainer
var _alpha_end := 0.0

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
	wheel_h = Data.max_proj(r, fposmod(90.0 - alpha, 360.0)) + 10.0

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
	_rig = Node2D.new()
	_rig.position = GEM_CENTER
	_stage.add_child(_rig)
	_back = Node2D.new()
	_back.draw.connect(_draw_back)
	_rig.add_child(_back)
	_wheel = Node2D.new()
	_wheel.draw.connect(_draw_wheel)
	_rig.add_child(_wheel)
	_gem = GemRenderer.new()
	_gem.unit_scale = us
	_gem.set_stone(r, Data.GEM_TYPES[stone.type].color, mask)
	_rig.add_child(_gem)
	_front = Node2D.new()
	_front.draw.connect(_draw_front)
	_rig.add_child(_front)
	_sparks = _make_sparks()
	_rig.add_child(_sparks)
	_dust = _make_dust()
	_rig.add_child(_dust)

	_vignette = ColorRect.new()
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://shaders/vignette.gdshader")
	_vignette.material = vm
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	_build_panel()
	Sfx.loop("wheel_hum", -14.0, 0.8)
	Sfx.play("whoosh", 0.9, -6.0)
	_gem.scale = Vector2(0.6, 0.6)
	_gem.create_tween().tween_property(_gem, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UI.box(Color(0.98, 0.96, 0.91, 0.94), 26, Color("#e8dfcc"), 3, 22, 16))
	_panel.position = Vector2(850, 24)
	_panel.size = Vector2(406, 672)
	add_child(_panel)
	var v := UI.vbox(10)
	_panel.add_child(v)
	var gt: Dictionary = Data.GEM_TYPES[stone.type]
	var head := UI.hbox(10)
	head.add_child(GemIcon.make(stone, 54))
	var hv := UI.vbox(0)
	hv.add_child(UI.label("Roh-" + gt.name, 28, UI.INK, false, true))
	hv.add_child(UI.label("%s %s   ·   %s" % [Data.stars(stone.grade), Data.TIERS[stone.grade], gt.label], 14, UI.SOFT))
	head.add_child(hv)
	v.add_child(head)
	v.add_child(HSeparator.new())
	# Der Auftrag: nur die Form, klein und für sich. Kein Hinweis, wo oder wie tief.
	v.add_child(UI.label("Auftrag", 15, UI.SOFT))
	var order := UI.hbox(14)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(110, 96)
	icon.draw.connect(_draw_order_icon.bind(icon))
	order.add_child(icon)
	var ov := UI.vbox(2)
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.add_child(UI.label(shape.name, 26, UI.INK, false, true))
	ov.add_child(UI.label(shape.desc, 14, UI.SOFT, true))
	order.add_child(ov)
	v.add_child(order)
	v.add_child(UI.label("Bewertet wird erst am Ende: wie genau die Form sitzt (Drehung egal) und wie viel vom Rohling du dabei behalten hast.", 13, UI.SOFT, true))
	v.add_child(HSeparator.new())
	v.add_child(UI.label("Druck", 15, UI.SOFT))
	_pressure_bar = ProgressBar.new()
	_pressure_bar.show_percentage = false
	_pressure_bar.max_value = 1.0
	_pressure_bar.step = 0.001
	_pressure_bar.custom_minimum_size.y = 14
	_pressure_bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.1), 7, Color(), 0, 0))
	_pressure_bar.add_theme_stylebox_override("fill", UI.box(UI.WARM, 7, Color(), 0, 0))
	v.add_child(_pressure_bar)
	v.add_child(UI.label("Drehen: Stein ziehen · Mausrad · A / D\nSchleifen: Leertaste · rechte Maustaste halten\nUmschalt gedrückt halten = fein drehen / fein schleifen", 13, UI.SOFT, true))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var hold := UI.button("Schleifen  (halten)", Callable(), "warm", 24)
	hold.custom_minimum_size.y = 70
	hold.button_down.connect(_set_btn_grind.bind(true))
	hold.button_up.connect(_set_btn_grind.bind(false))
	v.add_child(hold)
	var row := UI.hbox(10)
	var bq := UI.button("Zurück", _cancel, "alt", 18)
	_finish_btn = UI.button("Fertig – bewerten", _finish_pressed, "gold", 20)
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finish_btn.size_flags_stretch_ratio = 1.8
	bq.custom_minimum_size.y = 56
	_finish_btn.custom_minimum_size.y = 56
	row.add_child(bq)
	row.add_child(_finish_btn)
	v.add_child(row)
	_panel.position.x = 930
	_panel.modulate.a = 0
	var tw := _panel.create_tween().set_parallel()
	tw.tween_property(_panel, "position:x", 850.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.3)

func _draw_order_icon(c: Control) -> void:
	var col: Color = Data.GEM_TYPES[stone.type].color
	var vs := GemEval.vertices(shape.facets, 0.0, 1.0)
	var m := 0.0
	for p in vs:
		m = maxf(m, maxf(absf(p.x) / (c.size.x * 0.5), absf(p.y) / (c.size.y * 0.5)))
	var pts := PackedVector2Array()
	for p in vs:
		pts.append(c.size / 2.0 + p / m * 0.86)
	c.draw_colored_polygon(pts, Color(col, 0.35))
	pts.append(pts[0])
	c.draw_polyline(pts, col.darkened(0.25), 3.0, true)

func _set_btn_grind(v: bool) -> void:
	_btn_grind = v

# ------------------------------------------------------------------ Partikel
func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 90
	p.lifetime = 0.55
	p.emitting = false
	p.local_coords = false
	p.direction = Vector2(0, -1)
	p.spread = 75.0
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

func _burst(pos: Vector2, col: Color, amount: int, speed: float, gravity: float = 0.0, soft: bool = true) -> void:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	if soft:
		p.texture = UI.radial_tex()
		p.scale_amount_min = 0.06
		p.scale_amount_max = 0.22
	else:
		p.scale_amount_min = 3.0
		p.scale_amount_max = 6.0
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
	_stage.position = _shake.update(dt)
	wheel_a += dt * wheel_spin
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
			_finish_btn.text = "Fertig – bewerten"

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
		if hh == null or hh > proj:
			hh = proj
		hh = maxf(hh - speed * dt, MIN_H)
		if hh < proj:
			_stroke_cut = true
			_cut_any = true
		Data.apply_cut(r, mask, phi, hh)
		wheel_h = hh
		wheel_spin = lerpf(wheel_spin, 14.0, dt * 3.0)
		_sparks.emitting = _stroke_cut
		_dust.emitting = _stroke_cut
		var contact := Vector2(0, wheel_h * us)
		_sparks.position = contact
		_dust.position = contact
		_sparks.speed_scale = 0.8 + pressure * 0.8
		_shake.add(dt * (0.2 + pressure * 0.8))
		Sfx.loop("grind_loop", lerpf(-12.0, -2.0, pressure), 0.85 + pressure * 0.45)
		Sfx.loop("wheel_hum", -10.0, 1.0 + pressure * 0.4)
	else:
		hh = null
		wheel_h = lerpf(wheel_h, proj + 10.0, 1.0 - exp(-dt * 10.0))
		wheel_spin = lerpf(wheel_spin, 0.8, dt * 2.0)
		pressure = lerpf(pressure, 0.0, dt * 6.0)
		_sparks.emitting = false
		_dust.emitting = false
		Sfx.stop_loop("grind_loop")
		Sfx.loop("wheel_hum", -14.0, 0.8)
	# Spannung wächst mit dem Druck – nicht mit der Nähe zu einem Ziel (das kennt das Spiel nicht vor).
	_tension = lerpf(_tension, pressure if grinding else 0.0, 1.0 - exp(-dt * 4.0))
	_rig.scale = Vector2.ONE * (1.0 + _tension * 0.04)
	_pressure_bar.value = pressure
	var fill: StyleBoxFlat = _pressure_bar.get_theme_stylebox("fill")
	fill.bg_color = UI.WARM.lerp(UI.ROSE, pressure)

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

func _draw_wheel() -> void:
	var c := _wheel
	var wc := Vector2(0, wheel_h * us + WHEEL_R * 1.7 + wheel_drop)
	var rad := WHEEL_R * 1.7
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
			for k in shape.facets.size():
				var d: float = fd[k]
				if absf(d) < 0.015:
					continue
				var phi := deg_to_rad(float(shape.facets[k][0]) + fit.rot)
				var h: float = fit.s * float(shape.facets[k][1])
				var pos := _to_view(center + Vector2.from_angle(phi) * (h + 26.0 / us))
				var txt := "%+d %%" % roundi(d * 100.0)
				var col := Color(1.0, 0.45, 0.45) if d < 0.0 else Color(1.0, 0.8, 0.35)
				var font := UI.font_head()
				var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
				c.draw_string_outline(font, pos + Vector2(-w / 2.0, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.8 * _ov_a))
				c.draw_string(font, pos + Vector2(-w / 2.0, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(col, _ov_a))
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
	_stop_sounds()

## Erster Klick fragt nach, zweiter Klick bewertet. Danach gibt es kein Zurück.
func _finish_pressed() -> void:
	if state != "play":
		return
	if _confirm_t <= 0.0:
		_confirm_t = 3.0
		_finish_btn.text = "Sicher? Nochmal klicken"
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
		"ct": snappedf(ev.ct, 0.01), "name": ""}
	# Sofort speichern: wer jetzt abbricht, bekommt trotzdem genau diesen Stein.
	var stones: Array = Game.s.stones
	for i in range(stones.size() - 1, -1, -1):
		if stones[i].id == stone.id:
			stones.remove_at(i)
	Game.s.gems.append(gem)
	Game.s.crafts += 1
	Game.save()
	_evaluate_show(gem)

# ------------------------------------------------------------------ Auswertung
func _wait(t: float) -> void:
	await get_tree().create_timer(t / _spd).timeout

func _evaluate_show(gem: Dictionary) -> void:
	var fit: Dictionary = ev.fit
	var sym: float = shape.sym
	# Am Ende so drehen, dass die Form aufrecht steht wie im Auftrag.
	var disp := alpha + float(fit.rot)
	var delta := -(fposmod(disp + sym / 2.0, sym) - sym / 2.0)
	_alpha_end = alpha + 360.0 + delta
	Sfx.play("whoosh", 0.8)
	var target_pos := Vector2(410, 385)
	var tw := create_tween().set_parallel()
	tw.tween_property(_panel, "modulate:a", 0.0, 0.3)
	tw.tween_property(_panel, "position:x", 960.0, 0.4)
	tw.tween_property(self, "wheel_drop", 600.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "color:a", 0.8, 0.6)
	tw.tween_property(_rig, "position", target_pos, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "scale", Vector2(1.08, 1.08), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "alpha", _alpha_end, 1.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	await tw.finished
	alpha = _alpha_end
	await _wait(0.5)

	# Ergebnis-Tafel rechts
	_res = PanelContainer.new()
	_res.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.08, 0.07, 0.86), 22, Color(1, 1, 1, 0.08), 2, 22, 14))
	_res.position = Vector2(800, 28)
	_res.custom_minimum_size = Vector2(450, 0)
	add_child(_res)
	_res_box = UI.vbox(6)
	_res.add_child(_res_box)
	var title := _wlabel("Auswertung  ·  " + shape.name, 22, Color(1, 1, 1, 0.7), true)
	_res_box.add_child(title)
	Juice.appear(_res, 0.0, 20.0)
	await _wait(0.5)

	# ---------- 1. Form
	_ov_phase = "form"
	_ov_a = 1.0
	_ov_p = 0.0
	Sfx.play("whoosh", 1.3, -8.0)
	var ow := create_tween()
	ow.tween_property(self, "_ov_p", 1.0, 1.4 / _spd).set_trans(Tween.TRANS_SINE)
	var form_row := _score_row("Form", "Wie genau sitzt die Zielform?")
	await ow.finished
	await _count_to(form_row, ev.shape, 1.3)
	for note in _form_notes():
		_res_box.add_child(_note(note))
		Sfx.play("tink", 1.2, -10.0)
		await _wait(0.45)
	await _wait(1.6)

	# ---------- 2. Größe
	var fade := create_tween()
	fade.tween_property(self, "_ov_a", 0.0, 0.35 / _spd)
	await fade.finished
	_ov_phase = "size"
	_ov_p = 0.0
	_ov_a = 1.0
	Sfx.play("whoosh", 1.0, -8.0)
	var sw := create_tween()
	sw.tween_property(self, "_ov_p", 1.0, 1.1 / _spd).set_trans(Tween.TRANS_SINE)
	var size_row := _score_row("Größe", "%s ct von möglichen %s ct" % [_ct(ev.ct), _ct(ev.ct_max)])
	await sw.finished
	await _count_to(size_row, ev.size, 1.3)
	for note in _size_notes():
		_res_box.add_child(_note(note))
		Sfx.play("tink", 1.2, -10.0)
		await _wait(0.45)
	await _wait(1.4)

	# ---------- 3. Gesamt: Balken läuft durch die Seltenheiten
	_res_box.add_child(HSeparator.new())
	var total_lbl := _wlabel("Gesamt", 18, Color(1, 1, 1, 0.75), true)
	_res_box.add_child(total_lbl)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(400, 58)
	bar.set_meta("v", 0.0)
	bar.draw.connect(_draw_total_bar.bind(bar))
	_res_box.add_child(bar)
	await _wait(0.4)
	await _sweep_total(bar, ev.total)
	await _stamp_rarity(gem)
	_show_result_ui(gem)

## Eine Zeile mit Überschrift, großer Prozentzahl und Balken.
func _score_row(head: String, sub: String) -> Dictionary:
	_res_box.add_child(HSeparator.new())
	var row := UI.hbox(12)
	var hv := UI.vbox(0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_wlabel(head, 26, Color.WHITE, true))
	hv.add_child(_wlabel(sub, 14, Color(1, 1, 1, 0.65)))
	row.add_child(hv)
	var num := _wlabel("0 %", 40, Color.WHITE, true)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.custom_minimum_size.x = 120
	row.add_child(num)
	_res_box.add_child(row)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.custom_minimum_size.y = 10
	bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.1), 5, Color(), 0, 0))
	bar.add_theme_stylebox_override("fill", UI.box(UI.GOLD, 5, Color(), 0, 0))
	_res_box.add_child(bar)
	_fade_in(row)
	return {"num": num, "bar": bar}

func _count_to(row: Dictionary, v: float, dur: float) -> void:
	var num: Label = row.num
	var bar: ProgressBar = row.bar
	var steps := 36
	var shown := -1
	for i in steps + 1:
		var x := v * ease(float(i) / steps, 0.35)
		bar.value = x
		var p := roundi(x * 100.0)
		if p != shown:
			shown = p
			num.text = "%d %%" % p
			Sfx.play("count", 0.8 + float(i) / steps * 0.7, -10.0, 0.0)
		await get_tree().create_timer(dur / steps / _spd).timeout
	var col := _score_color(v)
	num.add_theme_color_override("font_color", col)
	var fill: StyleBoxFlat = bar.get_theme_stylebox("fill")
	fill.bg_color = col
	Juice.pulse(num, 1.25)
	if v >= 0.9:
		Sfx.play("good", 1.2, -4.0)

func _score_color(v: float) -> Color:
	if v >= 0.9: return UI.GOLD
	if v >= 0.7: return Color("#8fe0b0")
	if v >= 0.45: return Color("#e8c9a0")
	return Color("#ff8a80")

## Gesamtbalken: farbige Abschnitte je Seltenheit, der Zeiger läuft hindurch und bremst am Ende.
func _draw_total_bar(bar: Control) -> void:
	var w := bar.size.x
	var y0 := 16.0
	var h := 22.0
	var v: float = bar.get_meta("v")
	var rs: Array = Data.RARITIES
	var font := UI.font_body()
	for i in rs.size():
		var x0: float = rs[i].min * w
		var x1: float = (rs[i + 1].min if i + 1 < rs.size() else 1.0) * w
		var col: Color = rs[i].color
		bar.draw_rect(Rect2(x0, y0, x1 - x0, h), Color(col, 0.18))
		var fx := clampf(v * w, x0, x1)
		if fx > x0:
			bar.draw_rect(Rect2(x0, y0, fx - x0, h), col)
		if i > 0:
			bar.draw_line(Vector2(x0, y0 - 3), Vector2(x0, y0 + h + 3), Color(1, 1, 1, 0.5), 2.0)
		# Name unter den Abschnitt; passt er nicht hinein, darüber.
		var label: String = rs[i].name
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var lx := clampf((x0 + x1 - lw) / 2.0, 0.0, w - lw)
		var ly := y0 + h + 15 if lw < x1 - x0 - 2 else y0 - 5
		bar.draw_string(font, Vector2(lx, ly), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col.lightened(0.2), 0.95))
	var px := v * w
	bar.draw_line(Vector2(px, y0 - 5), Vector2(px, y0 + h + 5), Color.WHITE, 3.0)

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
	rm.set_shader_parameter("intensity", 0.2 + rr * 0.2)
	rays.material = rm
	rays.size = Vector2(900, 900)
	rays.position = Vector2(-450, -450)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.modulate.a = 0.0
	_rig.add_child(rays)
	_rig.move_child(rays, 0)
	create_tween().tween_property(rays, "modulate:a", 1.0, 0.6)
	var fade := create_tween()
	fade.tween_property(self, "_ov_a", 0.0, 0.4)
	_gem.polish_all = 1.0
	_gem.set_sparkle(0.3 + rr * 0.15)
	create_tween().tween_method(_gem.set_sweep, -160.0, 160.0, 0.8).set_trans(Tween.TRANS_SINE)
	Sfx.play("reveal", 1.0, -2.0, 0.0)
	var lbl := UI.label(rd.name, 72, col.lightened(0.15), false, true)
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.95))
	lbl.add_theme_constant_override("outline_size", 18)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(760, 100)
	lbl.position = Vector2(410 - 380, 40)
	lbl.pivot_offset = lbl.size / 2.0
	lbl.scale = Vector2(3, 3)
	lbl.modulate.a = 0.0
	lbl.rotation = -0.05
	add_child(lbl)
	var st := create_tween().set_parallel()
	st.tween_property(lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	st.tween_property(lbl, "modulate:a", 1.0, 0.12)
	await st.finished
	Sfx.play("stamp")
	_shake.add(0.4 + rr * 0.15)
	_burst(Vector2.ZERO, col.lightened(0.3), 20 + rr * 25, 300.0 + rr * 120.0)
	if rr >= 3:
		Sfx.play("perfect", 0.9, 0.0, 0.0)
		_burst(Vector2.ZERO, Color(1, 0.9, 0.6), 60, 700.0)
		Juice.hitstop(get_tree(), 0.08)
	elif rr >= 2:
		Sfx.play("good", 1.1)
	# Werte des Steins
	await _wait(0.35)
	var stat := _wlabel("%s  ·  %s" % [Data.GEM_TYPES[gem.type].name, Data.gem_desc(gem)], 26, col.lightened(0.35), true)
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat.size = Vector2(760, 40)
	stat.position = Vector2(410 - 380, 130)
	add_child(stat)
	Juice.appear(stat, 0.0, 10.0)
	if rr + 1 < Data.RARITIES.size():
		var miss := roundi((float(Data.RARITIES[rr + 1].min) - float(ev.total)) * 100.0)
		_res_box.add_child(_note("Gesamt %d %%  ·  bis %s fehlten %d Punkte." % [roundi(ev.total * 100.0), Data.RARITIES[rr + 1].name, maxi(1, miss)]))
	else:
		_res_box.add_child(_note("Gesamt %d %%  ·  höchste Seltenheit!" % roundi(ev.total * 100.0)))
	await _wait(0.3)

# ------------------------------------------------------------------ Rückmeldung in Worten
const DIRS := ["rechts", "unten rechts", "unten", "unten links", "links", "oben links", "oben", "oben rechts"]

func _dir_word(phi_stone: float) -> String:
	var a := fposmod(phi_stone + alpha, 360.0)
	return DIRS[posmod(roundi(a / 45.0), 8)]

func _form_notes() -> Array:
	var out: Array = []
	var fit: Dictionary = ev.fit
	var fd: Array = fit.facet_dev
	var order: Array = range(fd.size())
	order.sort_custom(func(a, b): return absf(fd[a]) > absf(fd[b]))
	var n := 0
	for k in order:
		var d: float = fd[k]
		if absf(d) < 0.02 or n >= 3:
			break
		var where := _dir_word(float(shape.facets[k][0]) + float(fit.rot))
		if d < 0.0:
			out.append("Seite %s zu tief geschliffen (%d %%)." % [where, roundi(d * 100.0)])
		else:
			out.append("Seite %s steht noch über (+%d %%)." % [where, roundi(d * 100.0)])
		n += 1
	if shape.name == Data.SHAPES.smaragd.name:
		# Verhältnis lang : kurz aus den gemessenen Seitenabständen
		var a := (1.5 + (float(fd[0]) + float(fd[4])) * 0.5)
		var b := (1.0 + (float(fd[2]) + float(fd[6])) * 0.5)
		var ratio := a / b
		if absf(ratio - 1.5) > 0.04:
			out.append("Verhältnis %.2f : 1 statt 1,50 : 1." % ratio)
	if float(ev.crust) > 0.04:
		out.append("An %d %% des Umrisses ist noch rohe Kruste." % roundi(float(ev.crust) * 100.0))
	if out.is_empty():
		if float(fit.rms) < 0.015:
			out.append("Saubere, gleichmäßige Seiten. Kaum eine Abweichung.")
		else:
			out.append("Viele kleine Abweichungen, keine einzelne große.")
	return out

func _size_notes() -> Array:
	var out: Array = []
	var sz: float = ev.size
	var fit: Dictionary = ev.fit
	var mx: Dictionary = ev.max
	if sz >= 0.97:
		out.append("Fast alles herausgeholt, was im Rohling steckte.")
	elif sz >= 0.85:
		out.append("Etwas mehr abgetragen als nötig.")
	else:
		out.append("Deutlich mehr abgetragen als nötig. Gold gestrichelt: so groß wäre es gegangen.")
	if sz < 0.92:
		var sym: float = shape.sym
		var drot := absf(fposmod(float(fit.rot) - float(mx.rot) + sym / 2.0, sym) - sym / 2.0)
		if drot > 6.0:
			out.append("Anders gedreht hätte die Form mehr Platz im Rohling gehabt.")
	var mean := 0.0
	for v in rough:
		mean += float(v) / 360.0
	if mean < 88.0:
		out.append("Kleiner Rohling: mehr als %s ct war nicht drin. Bewertet wird nur, was möglich war." % _ct(ev.ct_max))
	return out

func _ct(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")

func _wlabel(text: String, size: int, col: Color, head: bool = false) -> Label:
	var l := UI.label(text, size, col, false, head)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4)
	return l

func _note(text: String) -> Label:
	var l := UI.label("·  " + text, 16, Color(1, 1, 1, 0.88), true)
	l.custom_minimum_size.x = 400
	_fade_in(l)
	return l

## Einblenden ohne Positions-Animation (Kinder von Containern dürfen nicht verschoben werden).
func _fade_in(c: CanvasItem) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.25)

# ------------------------------------------------------------------ Abschluss
var _name_edit: LineEdit

func _show_result_ui(gem: Dictionary) -> void:
	state = "done"
	_res_box.add_child(HSeparator.new())
	var row := UI.hbox(10)
	if int(gem.rarity) >= 3:
		_name_edit = LineEdit.new()
		_name_edit.max_length = 22
		_name_edit.placeholder_text = "Ein solcher Stein braucht einen Namen …"
		_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_name_edit)
	else:
		var hint := _wlabel("Ab Episch darfst du den Stein benennen.", 14, Color(1, 1, 1, 0.6))
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hint)
	row.add_child(UI.button("Weiter", _result_done.bind(gem), "gold", 22))
	_res_box.add_child(row)
	_fade_in(row)
	if _name_edit:
		_name_edit.grab_focus()

func _result_done(gem: Dictionary) -> void:
	if _name_edit and _name_edit.text.strip_edges() != "":
		gem.name = _name_edit.text.strip_edges()
		Game.save()
	finished.emit(gem)
