class_name LockGame
extends MiniGame
## Schloss & Riegel.
## Jedes Schloss hat mehrere Stifte. Für jeden Stift gibt es einen verborgenen Winkel, in dem der
## Dietrich greift. Je näher man ihm kommt, desto stärker zittert der Dietrich und desto höher
## summt das Schloss. Mit der Leertaste (oder Klick) drückt man: Trifft man, rastet der Stift ein.
## Daneben verbiegt den Dietrich – nach drei verbogenen Dietrichen ist das Schloss verloren.
## Es zählt Tempo: Die Zeit für alle Schlösser ist begrenzt.

var locks: Array = []        # je Schloss: Array der Zielwinkel (Grad, 0..180)
var cur := 0
var pin := 0
var angle := 90.0            # aktueller Winkel des Dietrichs
var picks := 3
var _bent := 0
var _set_pins := 0
var _total_pins := 0
var _opened := 0
var time_left := 60.0
var time_max := 60.0
var _turn := 0.0             # Anzeige: Schloss dreht sich beim Einrasten/Öffnen
var _wobble := 0.0
var _wait := 0.0
var _keys_dir := 0.0
var _rng := RandomNumberGenerator.new()
var _lbl_info: Label
var _lbl_time: Label
var tex_lock: Texture2D

const TOL := [0.0, 7.0, 5.0, 3.5]
const FEEL := [0.0, 40.0, 32.0, 26.0]   # ab dieser Entfernung (Grad) spürt man etwas

func _init() -> void:
	super()
	game_id = "schloss"
	title = "Schloss & Riegel"
	bg_path = "res://assets/bg/workshop.jpg"

func info() -> Array:
	return ["Öffne so viele Schlösser wie möglich. Bewege den Dietrich, bis er zittert und das Schloss hoch summt – dann drücken. Trifft der Winkel, rastet der Stift ein. Daneben verbiegt den Dietrich; nach dem dritten ist das Schloss verloren.",
		"Maus links/rechts bewegen (oder A/D, ←/→; mit Umschalt fein). Leertaste oder Klick = drücken.",
		"Feingefühl, genaues Hinhören und Hinsehen, schnelles Eingrenzen."]

func tier_note(t: int) -> String:
	return ["", "3 Stifte pro Schloss, 70 Sekunden, viel Spielraum.", "4 Stifte, 70 Sekunden, weniger Spielraum.", "5 Stifte, 80 Sekunden, kaum Spielraum, das Zittern ist schwächer."][t]

func _build() -> void:
	tex_lock = Data.tex("obj_lock")
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)
	_lbl_time = hud_label(Vector2(24, 88), 18)

func _center() -> Vector2:
	return Vector2(stage.size.x * 0.5, stage.size.y * 0.56)

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	locks.clear()
	for i in 12:
		var l := []
		for k in [0, 3, 4, 5][tier]:
			l.append(_rng.randf_range(12.0, 168.0))
		locks.append(l)
	cur = 0
	_opened = 0
	_set_pins = 0
	_total_pins = 0
	_bent = 0
	time_max = [0.0, 70.0, 70.0, 80.0][tier]
	time_left = time_max
	_start_lock()

func _start_lock() -> void:
	pin = 0
	picks = 3
	_turn = 0.0
	_wait = 0.0
	_update_hud()

func _update_hud() -> void:
	_lbl_info.text = "Geöffnet: %d · Dietriche: %s" % [_opened, "|".repeat(picks)]

func _on_stop() -> void:
	Sfx.stop_loop("hum_loop")

func _closeness() -> float:
	if cur >= locks.size() or pin >= locks[cur].size():
		return 0.0
	var d: float = absf(angle - float(locks[cur][pin]))
	return clampf(1.0 - d / FEEL[tier], 0.0, 1.0)

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo:
		match ev.keycode:
			KEY_SPACE, KEY_W, KEY_UP:
				if ev.pressed:
					get_viewport().set_input_as_handled()
					_press()
			KEY_A, KEY_LEFT:
				_keys_dir = -1.0 if ev.pressed else 0.0
			KEY_D, KEY_RIGHT:
				_keys_dir = 1.0 if ev.pressed else 0.0

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var k := 0.12 if Input.is_key_pressed(KEY_SHIFT) else 0.35
		angle = clampf(angle + ev.relative.x * k, 0.0, 180.0)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_press()

func _press() -> void:
	if _wait > 0.0 or cur >= locks.size():
		return
	var target: float = locks[cur][pin]
	var d := absf(angle - target)
	if d <= TOL[tier]:
		pin += 1
		_set_pins += 1
		Sfx.play("pin", 1.0 + pin * 0.08, -2.0)
		_turn = float(pin) / locks[cur].size() * 0.35
		popup("Klick!", _center() + Vector2(0, -170), Color("#ffd65a"), 26)
		if pin >= locks[cur].size():
			_opened += 1
			Sfx.play("collect", 1.0, -4.0)
			popup("Offen!", _center() + Vector2(0, -210), Color("#ffd65a"), 40)
			_turn = 1.0
			_wait = 0.6
	else:
		picks -= 1
		_bent += 1
		_wobble = 1.0
		shake(0.25)
		Sfx.play("snap", 1.0, -4.0)
		popup("Verbogen! (%s)" % ("zu weit links" if angle < target else "zu weit rechts") if tier == 1 else "Verbogen!", _center() + Vector2(0, -170), Color("#e0605f"), 22)
		if picks <= 0:
			popup("Schloss verloren", _center() + Vector2(0, -210), Color("#e0605f"), 30)
			_wait = 0.8
	_update_hud()

func _tick(dt: float) -> void:
	time_left -= dt
	_lbl_time.text = "Zeit %d s" % ceili(maxf(0.0, time_left))
	angle = clampf(angle + _keys_dir * dt * (25.0 if Input.is_key_pressed(KEY_SHIFT) else 70.0), 0.0, 180.0)
	_wobble = maxf(0.0, _wobble - dt * 3.0)
	if _wait > 0.0:
		_wait -= dt
		Sfx.stop_loop("hum_loop")
		if _wait <= 0.0:
			_total_pins += locks[cur].size()
			cur += 1
			if cur >= locks.size():
				_end()
				return
			_start_lock()
	else:
		var c := _closeness()
		Sfx.loop("hum_loop", -34.0 + 22.0 * c * c, 0.6 + 0.9 * c * c)
	if time_left <= 0.0:
		_end()

func _end() -> void:
	var per_lock: float = [0.0, 3.0, 4.0, 5.0][tier]
	var goal: float = [0.0, 6.0, 6.0, 6.0][tier]     # so viele Schlösser schafft ein Meister in der Zeit
	var done := float(_set_pins) / per_lock
	var score := clampf(done / goal - _bent * 0.02, 0.0, 1.0)
	finish(score, ["Geöffnet: %d Schlösser · %d Stifte eingerastet" % [_opened, _set_pins],
		"Verbogene Dietriche: %d · Ziel für 100%%: %d Schlösser" % [_bent, int(goal)]])

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var c := _center()
	var size := minf(stage.size.y * 0.62, 460.0)
	var rot := _turn * 0.5 if _wait <= 0.0 or picks > 0 else 0.0
	draw_tex(tex_lock, c, size, rot)
	if state != "play" or cur >= locks.size():
		return
	# Stifte oben
	var n: int = locks[cur].size()
	for i in n:
		var p := c + Vector2((i - (n - 1) / 2.0) * 44.0, -size * 0.62)
		var ok := i < pin
		stage.draw_rect(Rect2(p - Vector2(12, 20), Vector2(24, 40)), Color(0.15, 0.1, 0.05, 0.85))
		stage.draw_rect(Rect2(p - Vector2(8, 16 if ok else 2), Vector2(16, 18 if ok else 18)), Color("#f2c14e") if ok else Color(0.6, 0.6, 0.62))
	# Dietrich
	var c_amt := _closeness()
	var trem: float = [0.0, 6.0, 4.5, 3.0][tier] * pow(c_amt, 2.0)
	var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * trem
	var a := deg_to_rad(180.0 + angle)     # 0° = links, 180° = rechts, Bogen oben
	var dir := Vector2(cos(a), sin(a))
	var tip := c + jitter
	var handle := c - dir * (size * 0.85) + jitter * 0.3
	var bend := _wobble * 14.0
	stage.draw_line(handle, tip, Color(0.12, 0.1, 0.1), 9.0, true)
	stage.draw_line(handle, tip + dir.orthogonal() * bend, Color(0.75, 0.75, 0.8), 5.0, true)
	stage.draw_circle(handle, 16.0, Color(0.45, 0.3, 0.18))
	stage.draw_circle(handle, 11.0, Color(0.6, 0.42, 0.25))
	# Winkel-Skala
	for k in 13:
		var aa := deg_to_rad(180.0 + k * 15.0)
		var r0 := size * 0.95
		stage.draw_line(c - Vector2(cos(aa), sin(aa)) * r0, c - Vector2(cos(aa), sin(aa)) * (r0 + (14.0 if k % 2 == 0 else 7.0)), Color(CREAM, 0.35), 2.0)

# ------------------------------------------------------------------ Test-Bot (sucht in groben Schritten)
var _bot_t := 0.0
func bot(dt: float) -> void:
	if state != "play" or _wait > 0.0 or cur >= locks.size() or pin >= locks[cur].size():
		return
	_bot_t += dt
	var target: float = locks[cur][pin]
	angle = move_toward(angle, target + randf_range(-4, 4), 400.0 * dt)
	if _bot_t > 0.5:
		_bot_t = 0.0
		_press()
