class_name GrindBench
extends Control
## Das Schleif-Minispiel.
## Drehen: Ziehen mit der Maus, Mausrad, A/D.  Schleifen: Leertaste, rechte Maustaste oder Knopf halten.
## Der Druck wächst, solange man hält. Loslassen, bevor die Scheibe die Ziellinie unterschreitet.
## Jeder Schliff wird bewertet (Perfekt / Gut / Zu tief). Am Ende: Enthüllung mit Rang.

signal finished(gem: Dictionary)
signal cancelled

const WHEEL_R := 150.0
const US := 1.7                       # Pixel pro Stein-Einheit
const GEM_CENTER := Vector2(420, 290) # Steinmitte auf dem Bildschirm
const PERFECT := 1.5
const GOOD_TOL := 6.0
const MAX_DEPTH := 10.0              # tiefer als Ziellinie minus das geht die Scheibe nicht (Anschlag)

var stone: Dictionary
var r: Array
var mask: Array
var target: Array
var alpha := 0.0
var rot_held := 0.0
var grinding := false
var grind_t := 0.0
var hh = null
var wheel_h := 0.0
var wheel_a := 0.0
var wheel_spin := 0.6
var quality := 0.0
var shown_q := 0.0
var facet_state: Array = []    # pro Ziel-Facette: 0 offen, 1 gut, 2 perfekt, -1 zu tief
var combo := 0
var state := "play"            # play | reveal | done
var pressure := 0.0
var wheel_drop := 0.0

var _btn_grind := false
var _rmb := false
var _drag = null
var _stroke_cut := false
var _need_release := false   # nach dem Anschlag erst loslassen, bevor neu geschliffen wird
var _beep_t := 0.0
var _last_facet := -1
var _shake := Juice.Shake.new()
var _tension := 0.0
var _last_rank := ""

var _rig: Node2D
var _back: Node2D
var _wheel: Node2D
var _gem: GemRenderer
var _front: Node2D
var _sparks: CPUParticles2D
var _dust: CPUParticles2D
var _stage: Control
var _panel: PanelContainer
var _q_label: Label
var _rank_label: Label
var _pips: Control
var _pressure_bar: ProgressBar
var _vignette: ColorRect
var _flash: ColorRect
var _dim: ColorRect

func setup(st: Dictionary) -> void:
	stone = st
	r = st.R.duplicate()
	mask = []
	mask.resize(360)
	mask.fill(0)
	target = Data.target_r(st.N, st.off)
	alpha = randf() * 360.0
	quality = Data.score_gem(r, target)
	shown_q = quality
	facet_state.resize(st.N)
	facet_state.fill(0)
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
	_gem.unit_scale = US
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
	_flash = ColorRect.new()
	_flash.color = Color(1, 0.2, 0.2, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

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
	hv.add_child(UI.label("%s   %d Facetten   ·   %s" % [Data.stars(stone.grade), stone.N, gt.label], 14, UI.SOFT))
	head.add_child(hv)
	v.add_child(head)
	v.add_child(HSeparator.new())
	var qrow := UI.hbox(12)
	_q_label = UI.label("0%", 64, UI.INK, false, true)
	_q_label.custom_minimum_size.x = 170
	qrow.add_child(_q_label)
	var rv := UI.vbox(0)
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_child(UI.label("Qualität", 15, UI.SOFT))
	_rank_label = UI.label("Grob", 26, UI.SOFT, false, true)
	rv.add_child(_rank_label)
	qrow.add_child(rv)
	v.add_child(qrow)
	v.add_child(UI.label("Facetten", 15, UI.SOFT))
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(360, 34)
	_pips.draw.connect(_draw_pips)
	v.add_child(_pips)
	v.add_child(UI.label("Druck", 15, UI.SOFT))
	_pressure_bar = ProgressBar.new()
	_pressure_bar.show_percentage = false
	_pressure_bar.max_value = 1.0
	_pressure_bar.step = 0.001
	_pressure_bar.custom_minimum_size.y = 16
	_pressure_bar.add_theme_stylebox_override("background", UI.box(Color(0, 0, 0, 0.1), 8, Color(), 0, 0))
	_pressure_bar.add_theme_stylebox_override("fill", UI.box(UI.WARM, 8, Color(), 0, 0))
	v.add_child(_pressure_bar)
	v.add_child(UI.label("Drehen: Stein ziehen · Mausrad · A / D\nSchleifen: Leertaste · rechte Maustaste halten\nLoslassen, bevor die Scheibe die goldene Linie unterschreitet.", 14, UI.SOFT, true))
	if Game.mastery() > 1:
		v.add_child(UI.label("Meisterschaft %d · ruhigere Hand, Einrasten" % Game.mastery(), 14, UI.GOOD))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var hold := UI.button("Schleifen  (halten)", Callable(), "warm", 24)
	hold.custom_minimum_size.y = 74
	hold.button_down.connect(_set_btn_grind.bind(true))
	hold.button_up.connect(_set_btn_grind.bind(false))
	v.add_child(hold)
	var row := UI.hbox(10)
	var bq := UI.button("Abbrechen", _cancel, "alt", 18)
	var bf := UI.button("Fertig – beurteilen", _finish, "gold", 20)
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf.size_flags_stretch_ratio = 1.6
	bq.custom_minimum_size.y = 56
	bf.custom_minimum_size.y = 56
	row.add_child(bq)
	row.add_child(bf)
	v.add_child(row)
	_panel.position.x = 930
	_panel.modulate.a = 0
	var tw := _panel.create_tween().set_parallel()
	tw.tween_property(_panel, "position:x", 850.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.3)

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
	if state != "play":
		return
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				_drag = e.position.x if e.pressed else null
			MOUSE_BUTTON_RIGHT:
				_rmb = e.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed and not grinding:
					alpha -= 2.0
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed and not grinding:
					alpha += 2.0
	elif e is InputEventMouseMotion and _drag != null and not grinding:
		alpha += (e.position.x - _drag) * 0.3
		_drag = e.position.x

func _cur_phi() -> float:
	return fposmod(90.0 - alpha, 360.0)

## [Index der Ziel-Facette unter der Scheibe, Abweichung in Grad]
func _facet_at(phi: float) -> Array:
	var step: float = 360.0 / stone.N
	var k := roundi((phi - stone.off) / step)
	var dev := Data.ang_diff(phi, stone.off + k * step)
	return [posmod(k, stone.N), dev]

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
	_pips.queue_redraw()
	var vm: ShaderMaterial = _vignette.material
	vm.set_shader_parameter("strength", 0.45 + 0.35 * _tension)
	vm.set_shader_parameter("softness", 0.55 - 0.2 * _tension)

func _play_step(dt: float) -> void:
	var rot := 0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		rot -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		rot += 1
	var want := _btn_grind or _rmb or Input.is_physical_key_pressed(KEY_SPACE)
	if not want:
		_need_release = false
	if want and not grinding and not _need_release:
		_start_grind()
	elif not want and grinding:
		_end_stroke()
	if not grinding and rot != 0:
		rot_held += dt
		alpha += rot * (14.0 + minf(80.0, rot_held * 90.0)) * dt
	elif rot == 0:
		rot_held = 0.0

	var phi := _cur_phi()
	var fa := _facet_at(phi)
	if not grinding:
		if fa[0] != _last_facet and absf(fa[1]) < 2.0:
			_last_facet = fa[0]
			Sfx.play("tick", 1.0, -4.0)
		elif absf(fa[1]) > 6.0:
			_last_facet = -1
	var proj := Data.max_proj(r, phi)
	if grinding:
		grind_t += dt
		var k := maxf(0.5, 1.0 - 0.06 * (Game.mastery() - 1))
		var speed := (16.0 + minf(46.0, grind_t * 26.0)) * k
		pressure = clampf(minf(46.0, grind_t * 26.0) / 46.0, 0.0, 1.0)
		if hh == null or hh > proj:
			hh = proj
		var before: float = hh
		hh = maxf(hh - speed * dt, Data.HT - MAX_DEPTH)
		if hh < proj:
			_stroke_cut = true
		Data.apply_cut(r, mask, phi, hh)
		wheel_h = hh
		wheel_spin = lerpf(wheel_spin, 14.0, dt * 3.0)
		_sparks.emitting = _stroke_cut
		_dust.emitting = _stroke_cut
		var contact := Vector2(0, wheel_h * US)
		_sparks.position = contact
		_dust.position = contact
		_sparks.speed_scale = 0.8 + pressure * 0.8
		_shake.add(dt * (0.25 + pressure * 0.9))
		Sfx.loop("grind_loop", lerpf(-12.0, -2.0, pressure), 0.85 + pressure * 0.45)
		Sfx.loop("wheel_hum", -10.0, 1.0 + pressure * 0.4)
		var dist := wheel_h - Data.HT
		# Annäherung: piepen, je näher desto schneller
		if dist > 0 and dist < 12.0:
			_beep_t -= dt
			if _beep_t <= 0:
				_beep_t = lerpf(0.05, 0.38, dist / 12.0)
				Sfx.play("beep", 1.0 + (1.0 - dist / 12.0) * 0.6, -8.0, 0.0)
		if before >= Data.HT - PERFECT and hh < Data.HT - PERFECT:
			Sfx.play("crack", 1.3, -6.0)  # gerade eben zu tief geworden
			_flash_red(0.18)
		if hh <= Data.HT - MAX_DEPTH:
			# Anschlag erreicht: Schliff endet von selbst, erst loslassen, dann weiter.
			_need_release = true
			_end_stroke()
	else:
		hh = null
		wheel_h = lerpf(wheel_h, proj + 10.0, 1.0 - exp(-dt * 10.0))
		wheel_spin = lerpf(wheel_spin, 0.8, dt * 2.0)
		pressure = lerpf(pressure, 0.0, dt * 6.0)
		_sparks.emitting = false
		_dust.emitting = false
		Sfx.stop_loop("grind_loop")
		Sfx.loop("wheel_hum", -14.0, 0.8)
	var close := 0.0
	if grinding:
		close = clampf(1.0 - (wheel_h - Data.HT) / 14.0, 0.0, 1.0)
	_tension = lerpf(_tension, close, 1.0 - exp(-dt * 6.0))
	_rig.scale = Vector2.ONE * (1.0 + _tension * 0.06)
	_pressure_bar.value = pressure
	var fill: StyleBoxFlat = _pressure_bar.get_theme_stylebox("fill")
	fill.bg_color = UI.WARM.lerp(UI.ROSE, pressure)
	quality = Data.score_gem(r, target)
	shown_q = lerpf(shown_q, quality, 1.0 - exp(-dt * 10.0))
	_q_label.text = "%d%%" % roundi(shown_q * 100)
	var rank := Data.rank_name(quality)
	if rank != _last_rank:
		var up := _last_rank != ""
		_last_rank = rank
		_rank_label.text = rank
		_rank_label.add_theme_color_override("font_color", _rank_color(quality))
		if up:
			Juice.pulse(_rank_label, 1.35)
			Juice.pulse(_q_label, 1.15)

func _start_grind() -> void:
	var assist := minf(4.0, (Game.mastery() - 1) * 0.8)
	if assist > 0:
		var fa := _facet_at(_cur_phi())
		if absf(fa[1]) <= assist:
			alpha += fa[1]
	grinding = true
	grind_t = 0.0
	_stroke_cut = false
	_beep_t = 0.0

## Ein Schliff ist zu Ende: bewerten und Rückmeldung geben.
func _end_stroke() -> void:
	grinding = false
	if not _stroke_cut:
		return
	var d := wheel_h - Data.HT
	var fa := _facet_at(_cur_phi())
	var k: int = fa[0]
	var pos := GEM_CENTER + Vector2(0, wheel_h * US * _rig.scale.y) + Vector2(-140, -30)
	if d < -PERFECT:
		facet_state[k] = -1
		combo = 0
		Juice.popup(self, "Zu tief!", pos, UI.ROSE, 40)
		Sfx.play("crack", 1.0, 0.0)
		_shake.add(0.65)
		_flash_red(0.35)
		_burst(Vector2(0, wheel_h * US), Data.GEM_TYPES[stone.type].color, 26, 380.0, 900.0, false)
		Juice.hitstop(get_tree(), 0.07)
	elif d <= PERFECT:
		combo += 1
		if facet_state[k] != -1:
			facet_state[k] = 2
		var txt := "Perfekt!" if combo < 2 else "Perfekt! ×%d" % combo
		Juice.popup(self, txt, pos, UI.GOLD, 42 + mini(combo, 5) * 2)
		Sfx.play("perfect", 1.0 + mini(combo - 1, 6) * 0.06, -2.0, 0.0)
		_burst(Vector2(0, wheel_h * US), Color(1, 0.9, 0.5), 36, 520.0)
		_shake.add(0.2)
	elif d <= GOOD_TOL:
		combo = 0
		if facet_state[k] == 0:
			facet_state[k] = 1
		Juice.popup(self, "Gut", pos, Color("#8fe0b0"), 32)
		Sfx.play("good", 1.0, -4.0)
	else:
		combo = 0

func _flash_red(a: float) -> void:
	_flash.color.a = a
	_flash.create_tween().tween_property(_flash, "color:a", 0.0, 0.4)

func _rank_color(q: float) -> Color:
	if q >= 0.95: return UI.GOLD.darkened(0.1)
	if q >= 0.85: return Color("#7a5cc9")
	if q >= 0.7: return UI.GOOD
	if q >= 0.45: return Color("#4f86b8")
	return UI.SOFT

# ------------------------------------------------------------------ Zeichnen
func _draw_back() -> void:
	var col: Color = Data.GEM_TYPES[stone.type].color
	var t := UI.radial_tex()
	_back.draw_texture_rect(t, Rect2(-330, -330, 660, 660), false, Color(1, 0.85, 0.6, 0.22))
	_back.draw_texture_rect(t, Rect2(-240, -240, 480, 480), false, Color(col, 0.25 + 0.2 * _tension))

func _draw_wheel() -> void:
	var c := _wheel
	var wc := Vector2(0, (wheel_h + WHEEL_R) * US + wheel_drop)
	var rad := WHEEL_R * US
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
	var d := wheel_h - Data.HT
	var rim := Color(0.35, 0.33, 0.32)
	if grinding:
		if d < -PERFECT:
			rim = UI.ROSE
		elif d <= PERFECT:
			rim = Color("#4fbf8a")
		elif d < 12.0:
			rim = UI.GOLD
		else:
			rim = Color(0.6, 0.58, 0.55)
	c.draw_arc(wc, rad, 0, TAU, 128, rim, 6.0, true)

func _draw_front() -> void:
	var c := _front
	var step: float = 360.0 / stone.N
	var corner_r := Data.HT / cos(deg_to_rad(step / 2.0)) * US
	var corners: Array = []
	for k in stone.N:
		var a := deg_to_rad(stone.off + step / 2.0 + k * step + alpha)
		corners.append(Vector2(cos(a), sin(a)) * corner_r)
	var fa := _facet_at(_cur_phi())
	var active: int = fa[0]
	var aligned := absf(fa[1]) < 2.0
	var t := Time.get_ticks_msec() / 1000.0
	for k in stone.N:
		# Ziel-Facette k liegt zwischen Ecke k-1 und Ecke k
		var p0: Vector2 = corners[posmod(k - 1, stone.N)]
		var p1: Vector2 = corners[k]
		var st: int = facet_state[k]
		var col := Color(1, 0.96, 0.85, 0.7)
		var w := 2.0
		if st == 2:
			col = Color(UI.GOLD, 0.95)
		elif st == 1:
			col = Color("#8fe0b0")
		elif st == -1:
			col = Color(UI.ROSE, 0.9)
		if k == active and state == "play":
			w = 4.0 if aligned else 3.0
			col = col.lerp(Color.WHITE, 0.4 + 0.3 * sin(t * 8.0))
		c.draw_dashed_line(p0, p1, col, w, 9.0, true, true)
	if state != "play":
		return
	# Ziellinie (Laser) auf Höhe HT
	var y := Data.HT * US
	var glow := 0.35 + 0.65 * _tension
	c.draw_line(Vector2(-260, y), Vector2(260, y), Color(UI.GOLD, 0.15 + 0.35 * glow), 7.0 * glow + 1.0)
	c.draw_line(Vector2(-260, y), Vector2(260, y), Color(1, 0.95, 0.7, 0.4 + 0.5 * glow), 1.5)
	# Präzisions-Lineal rechts: 6-fach vergrößert
	var gx := 300.0
	var span := 20.0
	var top := y - span * 6.0
	var bot := y + span * 6.0
	c.draw_rect(Rect2(gx - 16, top, 32, bot - top), Color(0.08, 0.06, 0.05, 0.55))
	c.draw_rect(Rect2(gx - 16, y - GOOD_TOL * 6.0, 32, GOOD_TOL * 6.0), Color(0.56, 0.88, 0.69, 0.3))
	c.draw_rect(Rect2(gx - 16, y + PERFECT * 6.0, 32, bot - y - PERFECT * 6.0), Color(0.88, 0.38, 0.37, 0.45))
	c.draw_rect(Rect2(gx - 16, y - PERFECT * 6.0, 32, PERFECT * 12.0), Color(0.31, 0.75, 0.54, 0.9))
	for i in range(-20, 21, 5):
		c.draw_line(Vector2(gx - 16, y + i * 6.0), Vector2(gx - 8, y + i * 6.0), Color(1, 1, 1, 0.5), 1.0)
	var md := clampf(wheel_h - Data.HT, -span, span)
	var my := y - md * 6.0
	var mc := Color.WHITE
	if grinding:
		if md < -PERFECT:
			mc = UI.ROSE
		elif md <= PERFECT:
			mc = Color("#4fbf8a")
		else:
			mc = UI.GOLD
	c.draw_colored_polygon(PackedVector2Array([Vector2(gx - 28, my - 9), Vector2(gx - 14, my), Vector2(gx - 28, my + 9)]), mc)
	c.draw_line(Vector2(gx - 16, my), Vector2(gx + 16, my), mc, 3.0)
	c.draw_string(UI.font_head(), Vector2(gx - 40, top - 10), "Tiefe", HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1, 1, 1, 0.85))

func _draw_pips() -> void:
	var n: int = stone.N
	var gap := minf(44.0, _pips.size.x / n)
	for k in n:
		var p := Vector2(gap * (k + 0.5), _pips.size.y / 2.0)
		var st: int = facet_state[k]
		var col := Color(0, 0, 0, 0.12)
		match st:
			2: col = UI.GOLD
			1: col = Color("#8fe0b0")
			-1: col = UI.ROSE
		_pips.draw_circle(p, 12.0, col)
		_pips.draw_arc(p, 12.0, 0, TAU, 24, Color(0, 0, 0, 0.25), 2.0, true)
		if st == 2:
			_pips.draw_circle(p, 4.0, Color.WHITE)

# ------------------------------------------------------------------ Abschluss
func _cancel() -> void:
	_stop_sounds()
	cancelled.emit()

func _stop_sounds() -> void:
	Sfx.stop_loop("grind_loop")
	Sfx.stop_loop("wheel_hum")

func _exit_tree() -> void:
	_stop_sounds()

func _finish() -> void:
	if state != "play":
		return
	state = "reveal"
	grinding = false
	_tension = 0.0
	_sparks.emitting = false
	_dust.emitting = false
	_stop_sounds()
	var gem := {"id": stone.id, "type": stone.type, "grade": stone.grade, "N": stone.N, "R": r.duplicate(),
		"q": quality, "name": ""}
	var stones: Array = Game.s.stones
	for i in range(stones.size() - 1, -1, -1):
		if stones[i].id == stone.id:
			stones.remove_at(i)
	Game.s.gems.append(gem)
	Game.s.crafts += 1
	Game.save()
	_reveal(gem)

## Die Enthüllung: Stein in die Mitte, Licht, Zahl zählt hoch, Rang wird gestempelt.
func _reveal(gem: Dictionary) -> void:
	var q: float = gem.q
	Sfx.play("whoosh", 0.8)
	var tw := create_tween().set_parallel()
	tw.tween_property(_panel, "modulate:a", 0.0, 0.3)
	tw.tween_property(_panel, "position:x", 960.0, 0.4)
	tw.tween_property(self, "wheel_drop", 500.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_dim, "color:a", 0.78, 0.6)
	tw.tween_property(_rig, "position", Vector2(640, 270), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "scale", Vector2(1.12, 1.12), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "alpha", alpha + 360.0, 1.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	var rays := ColorRect.new()
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://shaders/rays.gdshader")
	rm.set_shader_parameter("ray_color", Color(1, 0.9, 0.6).lerp(Data.GEM_TYPES[gem.type].color, 0.3))
	rm.set_shader_parameter("intensity", 0.25 + q * 0.75)
	rays.material = rm
	rays.size = Vector2(900, 900)
	rays.position = Vector2(-450, -450)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.modulate.a = 0.0
	_rig.add_child(rays)
	_rig.move_child(rays, 0)
	tw.tween_property(rays, "modulate:a", 1.0, 1.2).set_delay(0.4)
	Sfx.play("reveal", 1.0, -2.0, 0.0)
	await tw.finished
	var sw := create_tween()
	sw.tween_method(_gem.set_sweep, -160.0, 160.0, 0.7).set_trans(Tween.TRANS_SINE)
	var big := UI.label("0%", 84, Color.WHITE, false, true)
	big.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05, 0.9))
	big.add_theme_constant_override("outline_size", 14)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.size = Vector2(400, 100)
	big.position = Vector2(440, 470)
	add_child(big)
	var shown := 0
	var steps := 40
	for i in steps + 1:
		var v := roundi(q * 100.0 * ease(float(i) / steps, 0.4))
		if v != shown:
			shown = v
			big.text = "%d%%" % v
			Sfx.play("count", 0.8 + float(i) / steps * 0.8, -8.0, 0.0)
		await get_tree().create_timer(0.025).timeout
	var rank := UI.label(Data.rank_name(q), 64, _rank_color(q).lightened(0.25), false, true)
	rank.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05, 0.95))
	rank.add_theme_constant_override("outline_size", 16)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.size = Vector2(800, 90)
	rank.position = Vector2(240, 30)
	rank.pivot_offset = rank.size / 2.0
	rank.scale = Vector2(3, 3)
	rank.modulate.a = 0.0
	rank.rotation = -0.06
	add_child(rank)
	var st := create_tween().set_parallel()
	st.tween_property(rank, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	st.tween_property(rank, "modulate:a", 1.0, 0.12)
	await st.finished
	Sfx.play("stamp")
	_shake.add(0.55)
	if q >= 0.9:
		Sfx.play("perfect", 0.9, 0.0, 0.0)
		_burst(Vector2.ZERO, Color(1, 0.85, 0.4), 80, 700.0)
		_burst(Vector2.ZERO, Data.GEM_TYPES[gem.type].color.lightened(0.3), 50, 500.0)
	elif q >= 0.7:
		Sfx.play("good", 1.2)
		_burst(Vector2.ZERO, Color(1, 0.9, 0.6), 30, 400.0)
	await get_tree().create_timer(0.35).timeout
	_show_result_ui(gem)

var _name_edit: LineEdit

func _show_result_ui(gem: Dictionary) -> void:
	state = "done"
	var box := UI.vbox(10)
	box.size = Vector2(560, 120)
	box.position = Vector2(360, 575)
	add_child(box)
	var desc := UI.label("%s  ·  %s" % [Data.GEM_TYPES[gem.type].name, Data.gem_desc(gem)], 22, Color.WHITE, false, true)
	desc.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	desc.add_theme_constant_override("outline_size", 8)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(desc)
	var row := UI.hbox(10)
	if gem.q >= 0.9:
		_name_edit = LineEdit.new()
		_name_edit.max_length = 22
		_name_edit.placeholder_text = "Ein Meisterstück braucht einen Namen …"
		_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_name_edit)
	else:
		var hint := UI.label("Ab 90 % darfst du dem Stein einen Namen geben.", 16, Color(1, 1, 1, 0.75))
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hint)
	row.add_child(UI.button("Weiter", _result_done.bind(gem), "gold", 22))
	box.add_child(row)
	Juice.appear(box, 0.0, 30.0)
	if _name_edit:
		_name_edit.grab_focus()

func _result_done(gem: Dictionary) -> void:
	if _name_edit and _name_edit.text.strip_edges() != "":
		gem.name = _name_edit.text.strip_edges()
		Game.save()
	finished.emit(gem)
