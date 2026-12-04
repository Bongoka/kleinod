class_name GrindBench
extends Control
## Das Schleif-Minispiel: Stein drehen, Schleifen halten, Druck wächst.
## Zu tiefe Schnitte sind unwiderruflich. Qualität wird live berechnet.

signal finished(gem: Dictionary)
signal cancelled

const W := 360.0   # Logik-Breite der Schleifbank
const H := 400.0   # Logik-Höhe
const CX := 180.0
const CY := 165.0
const WHEEL_R := 150.0

var stone: Dictionary
var r: Array          # aktuelle Radien (werden beim Schleifen kleiner)
var mask: Array       # 1 = an dieser Stelle wurde geschliffen
var target: Array
var alpha := 0.0      # Drehung des Steins in Grad
var rot_held := 0.0
var grinding := false
var grind_t := 0.0
var hh = null         # aktuelle Schnitthöhe beim Schleifen (null = nicht schleifen)
var wheel_h := 0.0    # Abstand Steinmitte -> Schleifscheibe
var wheel_a := 0.0
var sparks: Array = []
var quality := 0.0
var drag_x = null

var _btn_rot := 0     # -1/0/1 durch gehaltene Knöpfe
var _btn_grind := false
var _canvas: Control
var _q_bar: ProgressBar
var _q_label: Label

func setup(st: Dictionary) -> void:
	stone = st
	r = st.R.duplicate()
	mask = []
	mask.resize(360)
	mask.fill(0)
	target = Data.target_r(st.N, st.off)
	alpha = randf() * 360.0
	quality = Data.score_gem(r, target)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.PAPER
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	add_child(m)
	var v := UI.vbox(8)
	m.add_child(v)
	var gt: Dictionary = Data.GEM_TYPES[stone.type]
	v.add_child(UI.label("Roh-%s %s · %d Facetten" % [gt.name, Data.stars(stone.grade), stone.N], 24))
	v.add_child(UI.label("Drehen: ◀ ▶, A/D oder auf dem Stein ziehen. Schleifen: Knopf oder Leertaste halten – der Druck wächst. Loslassen, bevor die Scheibe die gestrichelte Linie unterschreitet.", 15, UI.SOFT, true))
	v.add_child(UI.label("Meisterschaft %d%s" % [Game.mastery(), " · Ausrichtungshilfe aktiv" if Game.mastery() > 1 else ""], 14, UI.SOFT))

	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(300, 300)
	_canvas.clip_contents = true
	_canvas.draw.connect(_draw_bench)
	_canvas.gui_input.connect(_canvas_input)
	v.add_child(_canvas)

	var qrow := UI.hbox()
	qrow.add_child(UI.label("Qualität", 16, UI.SOFT))
	_q_bar = ProgressBar.new()
	_q_bar.max_value = 1.0
	_q_bar.step = 0.001
	_q_bar.show_percentage = false
	_q_bar.custom_minimum_size.y = 14
	_q_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_q_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_q_bar.add_theme_stylebox_override("background", UI.box(UI.LINE, 8, Color(), 0, 0))
	_q_bar.add_theme_stylebox_override("fill", UI.box(UI.GOOD, 8, Color(), 0, 0))
	qrow.add_child(_q_bar)
	_q_label = UI.label("0%", 18)
	_q_label.custom_minimum_size.x = 56
	qrow.add_child(_q_label)
	v.add_child(qrow)

	var ctrl := UI.hbox(8)
	var bl := UI.button("◀", Callable(), "alt", 24)
	var bg_btn := UI.button("Schleifen (halten)", Callable(), "warm", 20)
	var br := UI.button("▶", Callable(), "alt", 24)
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_btn.size_flags_stretch_ratio = 3.0
	for b in [bl, bg_btn, br]:
		b.custom_minimum_size.y = 64
		ctrl.add_child(b)
	bl.button_down.connect(_set_btn_rot.bind(-1))
	bl.button_up.connect(_set_btn_rot.bind(0))
	br.button_down.connect(_set_btn_rot.bind(1))
	br.button_up.connect(_set_btn_rot.bind(0))
	bg_btn.button_down.connect(_set_btn_grind.bind(true))
	bg_btn.button_up.connect(_set_btn_grind.bind(false))
	v.add_child(ctrl)

	var row2 := UI.hbox(8)
	var bq := UI.button("Abbrechen", func(): cancelled.emit(), "alt")
	var bf := UI.button("Fertig – Stein beurteilen", _finish)
	bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf.size_flags_stretch_ratio = 2.0
	bq.custom_minimum_size.y = 52
	bf.custom_minimum_size.y = 52
	row2.add_child(bq)
	row2.add_child(bf)
	v.add_child(row2)

func _set_btn_rot(v: int) -> void:
	_btn_rot = v

func _set_btn_grind(v: bool) -> void:
	_btn_grind = v

func _cur_phi() -> float:
	return fposmod(90.0 - alpha, 360.0)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	# Eingabe: Knöpfe + Tastatur zusammenführen
	var key_rot := 0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		key_rot -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		key_rot += 1
	var rot := clampi(_btn_rot + key_rot, -1, 1)
	var want_grind := _btn_grind or Input.is_physical_key_pressed(KEY_SPACE)
	if want_grind and not grinding:
		_start_grind()
	elif not want_grind and grinding:
		grinding = false

	if not grinding and rot != 0:
		rot_held += dt
		alpha += rot * (14.0 + minf(80.0, rot_held * 90.0)) * dt
	elif rot == 0:
		rot_held = 0.0

	var phi := _cur_phi()
	var proj := Data.max_proj(r, phi)
	if grinding:
		grind_t += dt
		var k := maxf(0.5, 1.0 - 0.06 * (Game.mastery() - 1))
		var speed := (16.0 + minf(46.0, grind_t * 26.0)) * k
		if hh == null or hh > proj:
			hh = proj
		hh -= speed * dt
		Data.apply_cut(r, mask, phi, hh)
		wheel_h = hh
		wheel_a += dt * 30.0
		if randf() < 0.7:
			sparks.append({"p": Vector2.ZERO, "v": Vector2(randf_range(-80, 80), -60 - randf() * 120), "l": 0.4})
	else:
		hh = null
		wheel_h = proj
		wheel_a += dt * 4.0
	for s in sparks:
		s.p += s.v * dt
		s.v.y += 300.0 * dt
		s.l -= dt
	sparks = sparks.filter(func(s): return s.l > 0)
	quality = Data.score_gem(r, target)
	_q_bar.value = quality
	_q_label.text = "%d%%" % roundi(quality * 100)
	_canvas.queue_redraw()

## Mit höherer Meisterschaft rastet der Stein leicht auf der nächsten Facette ein.
func _start_grind() -> void:
	var assist := minf(4.0, (Game.mastery() - 1) * 0.8)
	if assist > 0:
		var step: float = 360.0 / stone.N
		var phi := _cur_phi()
		var d := fposmod(phi - stone.off, step)
		if d > step / 2.0:
			d -= step
		if absf(d) <= assist:
			alpha = 90.0 - (phi - d)
	grinding = true
	grind_t = 0.0

func _canvas_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		drag_x = e.position.x if e.pressed else null
	elif e is InputEventMouseMotion and drag_x != null and not grinding:
		var sc := _scale()
		alpha += (e.position.x - drag_x) / sc * 0.35
		drag_x = e.position.x

func _scale() -> float:
	return minf(_canvas.size.x / W, _canvas.size.y / H)

func _draw_bench() -> void:
	var c := _canvas
	var sc := _scale()
	var origin := Vector2((c.size.x - W * sc) / 2.0, (c.size.y - H * sc) / 2.0)
	var center := origin + Vector2(CX, CY) * sc
	c.draw_rect(Rect2(Vector2.ZERO, c.size), UI.CARD)
	var col: Color = Data.GEM_TYPES[stone.type].color

	# Zielform (gestrichelt): Ecken des regelmäßigen N-Ecks
	var step: float = 360.0 / stone.N
	var corner_r := Data.HT / cos(deg_to_rad(step / 2.0))
	var corners := []
	for k in stone.N:
		var a := deg_to_rad(stone.off + step / 2.0 + k * step + alpha)
		corners.append(center + Vector2(cos(a), sin(a)) * corner_r * sc)
	# Stein
	var gcol := col
	gcol.a = 0.92
	GemDraw.draw_gem(c, r, center, sc, gcol, alpha, false, mask)
	for k in corners.size():
		c.draw_dashed_line(corners[k], corners[(k + 1) % corners.size()], Color(UI.INK, 0.75), 1.8, 7.0)

	# Schleifscheibe
	var y := CY + wheel_h
	var over := wheel_h < Data.HT - 1.5
	var hit := absf(wheel_h - Data.HT) <= 1.5
	var near := wheel_h < Data.HT + 6.0
	var rim := Color("#9aa8b0")
	if over:
		rim = UI.ROSE
	elif hit:
		rim = Color("#4fbf8a")
	elif near and grinding:
		rim = UI.WARM
	var wc := origin + Vector2(CX, y + WHEEL_R) * sc
	c.draw_circle(wc, WHEEL_R * sc, Color("#b5c1c8"))
	c.draw_arc(wc, WHEEL_R * sc, 0, TAU, 96, rim, 5.0, true)
	for i in 12:
		var a := wheel_a + i * PI / 6.0
		c.draw_line(wc, wc + Vector2(cos(a), sin(a)) * (WHEEL_R - 5) * sc, Color(0, 0, 0, 0.18), 2.0)
	# Funken
	if grinding:
		for s in sparks:
			var p: Vector2 = origin + (Vector2(CX + randf_range(-25, 25), y) + s.p) * sc
			c.draw_rect(Rect2(p, Vector2(3, 3)), Color(1, 0.85, 0.47, clampf(s.l * 2.5, 0, 1)))
	var txt := "zu tief!" if over else ("passt" if hit else "")
	if txt != "":
		var f := ThemeDB.fallback_font
		c.draw_string(f, origin + Vector2(W - 12 - 70, y - 8) * sc, txt, HORIZONTAL_ALIGNMENT_RIGHT, 70 * sc, 18, rim)

func _finish() -> void:
	var gem := {"id": stone.id, "type": stone.type, "grade": stone.grade, "N": stone.N, "R": r.duplicate(),
		"q": quality, "name": ""}
	var stones: Array = Game.s.stones
	for i in range(stones.size() - 1, -1, -1):
		if stones[i].id == stone.id:
			stones.remove_at(i)
	Game.s.gems.append(gem)
	Game.s.crafts += 1
	Game.save()
	finished.emit(gem)
