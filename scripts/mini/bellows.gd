class_name BellowsGame
extends MiniGame
## Glut halten.
## Mit dem Blasebalg Luft in die Esse pumpen. Die Luft facht das Feuer an, das Feuer erhitzt die
## Klinge – beides mit Verzögerung. Die gewünschte Schmiedehitze (das helle Band auf der Leiste)
## wandert, springt und wird schmaler. Ziel: die Klinge möglichst lange im Band halten.
## Auf Schwer gibt es keinen Zeiger mehr: Man muss die Hitze an der Glühfarbe der Klinge erkennen.

const PUFF := 0.34
const AIR_DECAY := 1.8

var air := 0.0
var fire := 0.0
var temp := 0.0
var _band_c := 0.4
var _band_w := 0.09
var _segs: Array = []        # [{t0, t1, c0, c1}]
var duration := 30.0
var _in_sum := 0.0
var _in_time := 0.0
var _streak := 0.0
var _best_streak := 0.0
var _puff_anim := 0.0
var _rng := RandomNumberGenerator.new()
var _blade: Sprite2D
var _embers: CPUParticles2D
var _air_fx: CPUParticles2D
var _lbl_time: Label
var _lbl_in: Label
var tex_bellows: Texture2D

## Glühfarben von kalt bis weißglühend (so lesen Schmiede die Hitze).
const RAMP := [
	[0.0, Color(0.25, 0.22, 0.22)], [0.2, Color(0.45, 0.08, 0.05)], [0.38, Color(0.75, 0.12, 0.06)],
	[0.55, Color(0.95, 0.35, 0.08)], [0.72, Color(1.0, 0.62, 0.15)], [0.86, Color(1.0, 0.88, 0.45)], [1.0, Color(1.0, 0.98, 0.9)],
]

static func heat_color(t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	for i in range(1, RAMP.size()):
		if t <= RAMP[i][0]:
			var a: Array = RAMP[i - 1]
			var b: Array = RAMP[i]
			return (a[1] as Color).lerp(b[1], (t - a[0]) / (b[0] - a[0]))
	return RAMP[-1][1]

func _init() -> void:
	super()
	game_id = "esse"
	title = "Glut halten"

func info() -> Array:
	return ["Pumpe mit dem Blasebalg Luft in die Esse und halte die Klinge in der gewünschten Schmiedehitze (helles Band auf der Leiste rechts). Luft, Feuer und Klinge reagieren verzögert – wer zu spät pumpt oder zu lange nachpumpt, schießt übers Ziel hinaus.",
		"Leertaste, Maustaste oder Tippen = ein Stoß mit dem Blasebalg. Schnell hintereinander = mehr Hitze.",
		"Feingefühl mit Trägheit und Verzögerung, gleichmäßiger Takt, Glühfarben lesen (Schwer: ohne Zeiger)."]

func tier_note(t: int) -> String:
	return ["", "30 Sekunden, breites Band, sanfte Wechsel.", "35 Sekunden, schmaleres Band, auch Sprünge.", "40 Sekunden, schmales Band, keine Anzeige – nur die Glühfarbe zählt."][t]

func _build() -> void:
	tex_bellows = Data.tex("obj_bellows")
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_time = hud_label(Vector2(24, 60), 18)
	_lbl_in = hud_label(Vector2(24, 88), 18)
	_embers = CPUParticles2D.new()
	_embers.amount = 60
	_embers.lifetime = 1.4
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(220, 10)
	_embers.direction = Vector2(0, -1)
	_embers.spread = 25.0
	_embers.initial_velocity_min = 40.0
	_embers.initial_velocity_max = 140.0
	_embers.gravity = Vector2(0, -30)
	_embers.scale_amount_min = 1.5
	_embers.scale_amount_max = 3.5
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4))
	g.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	_embers.color_ramp = g
	stage.add_child(_embers)
	_air_fx = CPUParticles2D.new()
	_air_fx.amount = 16
	_air_fx.lifetime = 0.35
	_air_fx.one_shot = true
	_air_fx.explosiveness = 0.9
	_air_fx.emitting = false
	_air_fx.direction = Vector2(1, 0.2)
	_air_fx.spread = 18.0
	_air_fx.initial_velocity_min = 200.0
	_air_fx.initial_velocity_max = 380.0
	_air_fx.gravity = Vector2.ZERO
	_air_fx.color = Color(1, 1, 1, 0.35)
	_air_fx.scale_amount_min = 2.0
	_air_fx.scale_amount_max = 3.0
	stage.add_child(_air_fx)
	_blade = Sprite2D.new()
	_blade.texture = Data.tex("obj_blade")
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/heat.gdshader")
	_blade.material = mat
	stage.add_child(_blade)

func _hearth() -> Vector2:
	return Vector2(stage.size.x * 0.47, stage.size.y * 0.68)

func _gauge_rect() -> Rect2:
	return Rect2(stage.size.x - 150.0, 140.0, 46.0, stage.size.y - 280.0)

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	duration = [0.0, 30.0, 35.0, 40.0][tier]
	_band_w = [0.0, 0.085, 0.065, 0.05][tier]
	air = 0.0
	fire = 0.08
	temp = 0.05
	_in_sum = 0.0
	_in_time = 0.0
	_streak = 0.0
	_best_streak = 0.0
	_make_segments()
	_band_c = _segs[0].c0
	Sfx.loop("fire_loop", -14.0, 1.0)

func _make_segments() -> void:
	_segs.clear()
	var t := 0.0
	var c := _rng.randf_range(0.35, 0.5)
	# Anfang: Zeit zum Aufheizen
	_segs.append({"t0": 0.0, "t1": 4.0, "c0": c, "c1": c})
	t = 4.0
	while t < duration:
		var kind := _rng.randi() % (3 if tier >= 2 else 2)
		var seg_len := _rng.randf_range(2.0, 4.5) - tier * 0.3
		var nc := clampf(c + _rng.randf_range(-0.35, 0.35), 0.22, 0.86)
		if absf(nc - c) < 0.12:
			nc = clampf(c + (0.18 if c < 0.5 else -0.18), 0.22, 0.86)
		match kind:
			0:   # halten
				_segs.append({"t0": t, "t1": t + seg_len, "c0": c, "c1": c})
			1:   # gleiten
				_segs.append({"t0": t, "t1": t + seg_len, "c0": c, "c1": nc})
				c = nc
			2:   # springen, dann halten
				c = nc
				_segs.append({"t0": t, "t1": t + seg_len, "c0": c, "c1": c})
		t += seg_len

func _band_at(t: float) -> float:
	for s in _segs:
		if t <= s.t1:
			return lerpf(s.c0, s.c1, smoothstep(s.t0, s.t1, t))
	return _segs[-1].c1

func _on_stop() -> void:
	Sfx.stop_loop("fire_loop")

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_SPACE, KEY_W, KEY_UP]:
		get_viewport().set_input_as_handled()
		_puff()

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_puff()

func _puff() -> void:
	air = minf(air + PUFF, 1.6)
	_puff_anim = 1.0
	Sfx.play("puff", 1.0 + randf() * 0.1, -6.0)
	_air_fx.position = _nozzle()
	_air_fx.restart()
	_air_fx.emitting = true

func _tick(dt: float) -> void:
	air = maxf(0.0, air - air * AIR_DECAY * dt)
	fire += (minf(air, 1.2) - fire) * minf(1.0, 1.7 * dt)
	temp += (fire * 1.02 - temp) * minf(1.0, 0.95 * dt)
	temp = clampf(temp, 0.0, 1.0)
	_puff_anim = maxf(0.0, _puff_anim - dt * 4.0)
	_band_c = _band_at(play_t)
	var d := absf(temp - _band_c)
	var v := 1.0 if d <= _band_w else clampf(1.0 - (d - _band_w) / _band_w, 0.0, 1.0)
	if play_t > 3.0:    # Aufheizen zählt nicht
		_in_sum += v * dt
		_in_time += dt
	if d <= _band_w:
		_streak += dt
		_best_streak = maxf(_best_streak, _streak)
	else:
		_streak = 0.0
	_embers.amount = 60
	_embers.speed_scale = 0.5 + fire
	_embers.modulate.a = clampf(0.2 + fire, 0.0, 1.0)
	Sfx.loop("fire_loop", -20.0 + 14.0 * fire, 0.8 + 0.5 * fire)
	_lbl_time.text = "Noch %d s" % ceili(maxf(0.0, duration - play_t))
	_lbl_in.text = "Im Band %d%%" % roundi(100.0 * _in_sum / maxf(0.01, _in_time)) if _in_time > 0.0 else "Aufheizen …"
	if play_t >= duration:
		var score := _in_sum / maxf(0.01, _in_time)
		finish(score, ["Zeit im Band (mit Rand): %d%%" % roundi(score * 100.0),
			"Längste Strecke im Band: %.1f s" % _best_streak])

func _nozzle() -> Vector2:
	return _hearth() + Vector2(-250, -10)

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var hc := _hearth()
	# Esse: Steinbett mit Glut
	var bed := Rect2(hc.x - 260, hc.y - 10, 520, 90)
	stage.draw_rect(Rect2(bed.position - Vector2(16, 16), bed.size + Vector2(32, 40)), Color(0.24, 0.2, 0.18))
	stage.draw_rect(bed, Color(0.08, 0.05, 0.04))
	var fl := 0.85 + 0.15 * sin(play_t * 13.0) * sin(play_t * 7.3)
	var fc := heat_color(0.25 + fire * 0.7)
	glow(hc + Vector2(0, 20), 300.0 * (0.6 + fire * 0.6), Color(fc, (0.25 + 0.5 * fire) * fl))
	# Kohlen, dazwischen glimmt es je nach Feuer
	var coal := Data.tex("ore_kohle")
	for i in 14:
		var ex := bed.position.x + 22.0 + fposmod(i * 137.0, 480.0)
		var ey := bed.position.y + 30.0 + fposmod(i * 53.0, 50.0)
		var gl := 0.5 + 0.5 * sin(i * 1.7 + play_t * (2.0 + fire * 4.0))
		glow(Vector2(ex, ey + 6), 34.0, Color(fc, (0.25 + 0.6 * fire) * gl))
		draw_tex(coal, Vector2(ex, ey), 64.0 + fposmod(i * 29.0, 20.0), i * 0.9, Color(0.75 + 0.25 * fire, 0.6 + 0.2 * fire, 0.55))
	for i in 10:
		var ex := bed.position.x + 50.0 + fposmod(i * 211.0, 430.0)
		var ey := bed.position.y + 36.0 + fposmod(i * 71.0, 40.0)
		var gl := 0.5 + 0.5 * sin(i * 2.9 + play_t * (3.0 + fire * 5.0))
		glow(Vector2(ex, ey), 16.0 + 10.0 * fire, Color(fc.lightened(0.3), (0.2 + 0.8 * fire) * gl))
	_embers.position = hc + Vector2(0, 10)
	# Klinge im Feuer
	_blade.position = hc + Vector2(30, -8)
	var bs := 560.0 / float(_blade.texture.get_width()) if _blade.texture else 1.0
	_blade.scale = Vector2(bs, bs)
	var mat := _blade.material as ShaderMaterial
	mat.set_shader_parameter("heat", heat_color(temp))
	mat.set_shader_parameter("glow", clampf(temp * 3.0, 0.0, 1.0))
	glow(_blade.position, 220.0, Color(heat_color(temp), clampf((temp - 0.3) * 0.8, 0.0, 0.5)))
	# Blasebalg
	if tex_bellows:
		var w := 300.0
		var s := w / float(tex_bellows.get_width())
		var squash := 1.0 - 0.22 * _puff_anim
		stage.draw_set_transform(_nozzle() + Vector2(-w * 0.45, -20), 0.0, Vector2(s, s * squash))
		stage.draw_texture(tex_bellows, -Vector2(tex_bellows.get_size()) / 2.0)
		stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_gauge()

func _draw_gauge() -> void:
	var r := _gauge_rect()
	stage.draw_rect(r.grow(6), Color(0.1, 0.06, 0.04, 0.8))
	var steps := 40
	for i in steps:
		var t0 := float(i) / steps
		var yy := r.end.y - r.size.y * (t0 + 1.0 / steps)
		stage.draw_rect(Rect2(r.position.x, yy, r.size.x, r.size.y / steps + 1.0), heat_color(t0))
	if state == "play" or state == "result":
		var y0 := r.end.y - r.size.y * clampf(_band_c + _band_w, 0, 1)
		var y1 := r.end.y - r.size.y * clampf(_band_c - _band_w, 0, 1)
		stage.draw_rect(Rect2(r.position.x - 14, y0, r.size.x + 28, y1 - y0), Color(1, 1, 1, 0.0), true)
		stage.draw_rect(Rect2(r.position.x - 14, y0, r.size.x + 28, y1 - y0), Color(1, 1, 1, 0.95), false, 3.0)
		# Vorschau: wohin wandert das Band in den nächsten 2 Sekunden?
		var pts := PackedVector2Array()
		for k in 9:
			var tt := play_t + k * 0.25
			pts.append(Vector2(r.position.x - 30.0 - k * 9.0, r.end.y - r.size.y * _band_at(tt)))
		stage.draw_polyline(pts, Color(1, 1, 1, 0.4), 2.0, true)
		if tier < 3:
			var ny := r.end.y - r.size.y * temp
			stage.draw_line(Vector2(r.position.x - 22, ny), Vector2(r.end.x + 22, ny), Color(0.1, 0.06, 0.03), 5.0)
			stage.draw_line(Vector2(r.position.x - 22, ny), Vector2(r.end.x + 22, ny), CREAM, 2.0)
		else:
			# Schwer: nur ein Farbmuster der Zielhitze neben der Klinge
			var sw := Vector2(r.position.x - 120, r.end.y + 20)
			stage.draw_rect(Rect2(sw, Vector2(90, 28)), heat_color(_band_c))
			stage.draw_rect(Rect2(sw, Vector2(90, 28)), CREAM, false, 2.0)
	var f := GrindBench.serif(true)
	stage.draw_string_outline(f, Vector2(r.position.x - 30, r.position.y - 16), "Hitze", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0.1, 0.05, 0.02, 0.9))
	stage.draw_string(f, Vector2(r.position.x - 30, r.position.y - 16), "Hitze", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CREAM)

# ------------------------------------------------------------------ Test-Bot
var _bot_acc := 0.0
func bot(dt: float) -> void:
	_bot_acc += dt
	if state == "play" and _bot_acc > 0.2:
		_bot_acc = 0.0
		if temp + (fire - temp) * 0.8 < _band_at(play_t + 0.8):
			_puff()
