class_name PolishLayer
extends Node2D
## Polieren nach dem Schleifen (freiwillig, ohne Wertung).
## Auf dem fertigen Stein liegt noch Schleifstaub. Mit gedrückter Maustaste wischt man mit dem Tuch
## darüber; jeder Fleck verblasst nach und nach, der Stein fängt an zu funkeln. Sind alle Flecken
## weg, läuft ein Lichtschein über den Stein und er gilt als „glanzpoliert".

signal polished

var poly := PackedVector2Array()
var renderer: GemRenderer
var smudges: Array = []        # {p, r, a}
var gloss := 0.0
var done := false
var _appear := 0.0
var _rub_t := 0.0
var _mouse := Vector2.ZERO
var _over := false
var _down := false
var _stars: Array = []         # kleine Funken beim Wegwischen
var _tex_cloth: Texture2D

func setup(outline: PackedVector2Array, gem_renderer: GemRenderer) -> void:
	poly = outline
	renderer = gem_renderer
	_tex_cloth = Data.tex("obj_cloth")
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var span := (hi - lo).length()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var tries := 0
	while smudges.size() < 12 and tries < 400:
		tries += 1
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		if not Geometry2D.is_point_in_polygon(p * 1.1, poly):
			continue
		smudges.append({"p": p, "r": span * rng.randf_range(0.07, 0.13), "a": 1.0, "rot": rng.randf() * TAU})

func _process(dt: float) -> void:
	_appear = minf(1.0, _appear + dt * 1.5)
	_mouse = get_local_mouse_position()
	_over = _inside(_mouse, 50.0)
	_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_rub_t = maxf(0.0, _rub_t - dt)
	if _rub_t > 0.0:
		Sfx.loop("rub_loop", -10.0, 0.9 + gloss * 0.3)
	else:
		Sfx.stop_loop("rub_loop")
	for s in _stars:
		s.t += dt
		s.p += s.v * dt
	_stars = _stars.filter(func(s): return s.t < 0.7)
	queue_redraw()

func _inside(p: Vector2, grow: float) -> bool:
	if Geometry2D.is_point_in_polygon(p, poly):
		return true
	for q in poly:
		if q.distance_to(p) < grow:
			return true
	return false

func _input(ev: InputEvent) -> void:
	if done or _appear < 0.6:
		return
	if ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var p := get_local_mouse_position()
		if not _inside(p, 30.0):
			return
		var moved: float = ev.relative.length()
		_rub_t = 0.15
		for s in smudges:
			if s.a <= 0.0:
				continue
			var d: float = s.p.distance_to(p)
			if d < s.r + 34.0:
				s.a -= moved * 0.006 * (1.0 - d / (s.r + 40.0))
				if s.a <= 0.0:
					s.a = 0.0
					Sfx.play("tink", randf_range(1.2, 1.7), -8.0)
					for k in 6:
						_stars.append({"p": s.p, "v": Vector2.from_angle(randf() * TAU) * randf_range(40, 120), "t": 0.0})
		_update_gloss()

func _update_gloss() -> void:
	var sum := 0.0
	for s in smudges:
		sum += s.a
	gloss = 1.0 - sum / maxf(1.0, smudges.size())
	if renderer:
		renderer.set_sparkle(0.3 + gloss * 0.7)
	if gloss >= 0.999 and not done:
		done = true
		Sfx.stop_loop("rub_loop")
		Sfx.play("perfect", 1.2, -4.0)
		if renderer:
			create_tween().tween_method(renderer.set_sweep, -160.0, 160.0, 0.9).set_trans(Tween.TRANS_SINE)
		for k in 30:
			_stars.append({"p": Vector2.ZERO, "v": Vector2.from_angle(randf() * TAU) * randf_range(120, 320), "t": 0.0})
		polished.emit()

func _exit_tree() -> void:
	Sfx.stop_loop("rub_loop")

func _draw() -> void:
	var rad := UI.radial_tex()
	# leichter Grauschleier über dem ganzen Stein
	if not done and poly.size() > 2:
		draw_colored_polygon(poly, Color(0.92, 0.9, 0.84, 0.16 * (1.0 - gloss) * _appear))
	for s in smudges:
		if s.a <= 0.0:
			continue
		var a: float = s.a * _appear
		var r: float = s.r
		draw_set_transform(s.p, s.rot, Vector2(1.0, 0.7))
		draw_texture_rect(rad, Rect2(Vector2(-r, -r) * 1.4, Vector2(r, r) * 2.8), false, Color(0.8, 0.76, 0.68, 0.8 * a))
		draw_texture_rect(rad, Rect2(Vector2(-r, -r) * 0.7, Vector2(r, r) * 1.4), false, Color(0.48, 0.43, 0.36, 0.6 * a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for st in _stars:
		var k: float = st.t / 0.7
		var sz := 7.0 * (1.0 - k)
		draw_line(st.p - Vector2(sz, 0), st.p + Vector2(sz, 0), Color(1, 1, 0.9, 1.0 - k), 2.0)
		draw_line(st.p - Vector2(0, sz), st.p + Vector2(0, sz), Color(1, 1, 0.9, 1.0 - k), 2.0)
	# Tuch am Mauszeiger
	if _over and not done and _tex_cloth:
		var wob := sin(Time.get_ticks_msec() * 0.02) * (0.15 if _down else 0.03)
		var sc := 110.0 / _tex_cloth.get_width() * (0.92 if _down else 1.0)
		draw_set_transform(_mouse + Vector2(20, 14), wob - 0.3, Vector2(sc, sc))
		draw_texture(_tex_cloth, -Vector2(_tex_cloth.get_size()) / 2.0, Color(1, 1, 1, 0.95))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
