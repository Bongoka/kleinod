class_name EngraveGame
extends MiniGame
## Runen gravieren.
## Auf der Steintafel ist eine Rune vorgezeichnet. Mit gedrückter Maus fährt man jeden Strich in
## Pfeilrichtung nach. Bewertet wird, wie nah man an der Linie bleibt UND wie schnell man ist.
## Rutscht man zu weit ab, gibt es einen Kratzer, und man muss am letzten Punkt neu ansetzen.
## Schwer: Die Vorzeichnung verblasst nach einem kurzen Blick.

var runes: Array = []        # je Rune: Array von Strichen; Strich = PackedVector2Array (Bildschirm-Punkte, dicht)
var cur := 0
var stroke := 0
var prog := 0                # Index des erreichten Punkts im aktuellen Strich
var engraving := false
var _dev_sum := 0.0
var _dev_len := 0.0
var _rune_t := 0.0
var _rune_started := false
var _slips := 0
var _total_slips := 0
var _carved: Array = []      # fertige Rillen der aktuellen Rune (PackedVector2Array)
var _cur_line := PackedVector2Array()
var _scratches: Array = []   # [a, b]
var _scores: Array = []
var _accs: Array = []
var _times: Array = []
var _last_pos := Vector2.ZERO
var _next_wait := 0.0
var _guide_a := 1.0
var _rng := RandomNumberGenerator.new()
var _lbl_info: Label
var tex_tablet: Texture2D

const TOL := [0.0, 9.0, 7.0, 5.5]        # Pixel Abweichung, ab der es nichts mehr gibt
const PAR := [0.0, 230.0, 300.0, 380.0]  # Soll-Tempo in Pixel pro Sekunde
const RUNE_HALF := 150.0

func _init() -> void:
	super()
	game_id = "gravur"
	title = "Runen gravieren"
	bg_path = "res://assets/bg/workshop.jpg"

func info() -> Array:
	return ["Fahre jede Rune mit dem Stichel nach – Strich für Strich, in Pfeilrichtung, beginnend am leuchtenden Punkt. Bleib nah an der Linie und sei zügig: beides zählt. Rutschst du ab, gibt es einen Kratzer, und du setzt am letzten Punkt neu an.",
		"Maus gedrückt halten und ziehen (oder mit dem Finger).",
		"Ruhige Hand, saubere Linienführung unter Zeitdruck, auf Schwer: Formen merken."]

func tier_note(t: int) -> String:
	return ["", "5 Runen aus geraden Strichen.", "6 Runen, auch Bögen und Wellen, enger.", "7 Runen mit Spiralen; die Vorzeichnung verblasst nach einem Blick."][t]

func _build() -> void:
	tex_tablet = Data.tex("obj_tablet")
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)

# ------------------------------------------------------------------ Runen
static func _arc(c: Vector2, r: float, a0: float, a1: float) -> Array:
	var pts := []
	var n := maxi(8, int(absf(a1 - a0) * r * 12.0))
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

static func _wave(x0: float, x1: float, y: float, amp: float, waves: float) -> Array:
	var pts := []
	for i in 41:
		var f := float(i) / 40.0
		pts.append(Vector2(lerpf(x0, x1, f), y + sin(f * TAU * waves) * amp))
	return pts

static func _spiral(turns: float, r0: float, r1: float) -> Array:
	var pts := []
	var n := int(turns * 40)
	for i in n + 1:
		var f := float(i) / n
		var a := f * turns * TAU - PI / 2.0
		pts.append(Vector2(cos(a), sin(a)) * lerpf(r0, r1, f))
	return pts

## Runen in Einheiten (-1..1). Jede Rune = Liste von Strichen (Punktlisten).
static func rune_defs(t: int) -> Array:
	var straight := [
		[[Vector2(0, -1), Vector2(0, 1)], [Vector2(0, -0.2), Vector2(0.65, -0.85)]],
		[[Vector2(0, 1), Vector2(0, -1)], [Vector2(-0.6, -0.35), Vector2(0, -1), Vector2(0.6, -0.35)]],
		[[Vector2(-0.5, -1), Vector2(0.45, -0.3), Vector2(-0.45, 0.3), Vector2(0.5, 1)]],
		[[Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.8, -0.5), Vector2(0.8, 0.5)], [Vector2(0.8, -0.5), Vector2(-0.8, 0.5)]],
		[[Vector2(-0.8, 0.7), Vector2(-0.8, -0.7), Vector2(-0.25, 0.05), Vector2(0, -0.85), Vector2(0.25, 0.05), Vector2(0.8, -0.7), Vector2(0.8, 0.7), Vector2(-0.8, 0.7)]],
		[[Vector2(-0.6, 1), Vector2(-0.6, -1), Vector2(0.6, -0.3), Vector2(-0.6, 0.3)]],
		[[Vector2(-0.7, -1), Vector2(0.7, -1)], [Vector2(0, -1), Vector2(0, 1)], [Vector2(-0.7, 0.4), Vector2(0, 1), Vector2(0.7, 0.4)]],
	]
	var curved := [
		[_arc(Vector2(0.25, 0), 0.9, 110, 250), [Vector2(-0.2, -0.35), Vector2(0.6, -0.35)]],
		[_arc(Vector2.ZERO, 0.75, -90, 270), [Vector2(-1, 0), Vector2(1, 0)]],
		[_wave(-1, 1, -0.35, 0.3, 1.5), _wave(-1, 1, 0.45, 0.3, 1.5)],
		[[Vector2(-0.5, -1), Vector2(-0.5, 0.45)] + _arc(Vector2(0, 0.45), 0.5, 180, 0) + [Vector2(0.5, -0.4)]],
		[_arc(Vector2(0, -0.45), 0.5, 0, -270) + _arc(Vector2(0, 0.5), 0.45, -90, 180)],
		[[Vector2(-0.65, 1), Vector2(-0.65, -0.3)] + _arc(Vector2(0, -0.3), 0.65, 180, 360) + [Vector2(0.65, 1)], [Vector2(-0.65, 0.35), Vector2(0.65, 0.35)]],
	]
	var hard := [
		[_spiral(1.75, 0.1, 0.95)],
		[_arc(Vector2(-0.45, 0), 0.45, 0, 360), _arc(Vector2(0.45, 0), 0.45, 180, 540)],
		[_wave(-1, 1, 0.0, 0.55, 2.5), [Vector2(-0.8, -0.9), Vector2(0.8, 0.9)]],
	]
	match t:
		1: return straight
		2: return straight + curved
	return curved + hard + straight.slice(2, 5)

func _layout(def: Array) -> Array:
	var c := _tablet_center()
	var out := []
	for s in def:
		var raw := PackedVector2Array()
		for p in s:
			raw.append(c + (p as Vector2) * RUNE_HALF)
		out.append(_resample(raw, 3.0))
	return out

static func _resample(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	var carry := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var d := step - carry
		while d <= seg:
			out.append(a.lerp(b, d / seg))
			d += step
		carry = seg - (d - step)
	if out[-1].distance_to(pts[-1]) > 0.5:
		out.append(pts[-1])
	return out

func _tablet_center() -> Vector2:
	return Vector2(stage.size.x * 0.5, stage.size.y * 0.55)

static func _length(s: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, s.size()):
		l += s[i - 1].distance_to(s[i])
	return l

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	var defs := rune_defs(tier)
	var order := range(defs.size())
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp = order[i]
		order[i] = order[j]
		order[j] = tmp
	runes.clear()
	var n: int = [0, 5, 6, 7][tier]
	for i in n:
		runes.append(_layout(defs[order[i % order.size()]]))
	_scores.clear()
	_accs.clear()
	_times.clear()
	_total_slips = 0
	cur = 0
	_start_rune()

func _start_rune() -> void:
	stroke = 0
	prog = 0
	engraving = false
	_dev_sum = 0.0
	_dev_len = 0.0
	_rune_t = 0.0
	_rune_started = false
	_slips = 0
	_carved.clear()
	_cur_line = PackedVector2Array()
	_scratches.clear()
	_guide_a = 1.0
	_next_wait = 0.0
	_update_hud()

func _on_stop() -> void:
	Sfx.stop_loop("engrave_loop")
	engraving = false

func _update_hud() -> void:
	_lbl_info.text = "Rune %d von %d" % [mini(cur + 1, runes.size()), runes.size()]

func _tick(dt: float) -> void:
	if _next_wait > 0.0:
		_next_wait -= dt
		if _next_wait <= 0.0:
			cur += 1
			if cur >= runes.size():
				_end()
				return
			_start_rune()
		return
	if _rune_started:
		_rune_t += dt
	if tier >= 3:
		_guide_a = maxf(0.0, _guide_a - dt / 1.4) if _rune_started else 1.0
	if engraving:
		Sfx.loop("engrave_loop", -14.0, 1.0 + randf() * 0.05)
	else:
		Sfx.stop_loop("engrave_loop")

func _pointer(ev: InputEvent) -> void:
	if _next_wait > 0.0 or cur >= runes.size():
		return
	var s: PackedVector2Array = runes[cur][stroke]
	var tol: float = TOL[tier]
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if ev.position.distance_to(s[prog]) <= maxf(18.0, tol * 2.6):
				engraving = true
				_rune_started = true
				_last_pos = ev.position
				if _cur_line.is_empty():
					_cur_line.append(s[prog])
				_cur_line.append(ev.position)
		else:
			engraving = false
	elif ev is InputEventMouseMotion and engraving:
		_trace(ev.position, s, tol)

func _trace(p: Vector2, s: PackedVector2Array, tol: float) -> void:
	# nächster Punkt im Fenster vor dem Fortschritt
	var lo := maxi(0, prog - 3)
	var hi := mini(s.size() - 1, prog + 28)
	var best := prog
	var bd := INF
	for i in range(lo, hi + 1):
		var d := p.distance_squared_to(s[i])
		if d < bd:
			bd = d
			best = i
	var dist := sqrt(bd)
	var catch_r := tol * 2.6 + 6.0
	if dist > catch_r:
		# abgerutscht
		_scratches.append([_last_pos, p])
		_slips += 1
		_total_slips += 1
		engraving = false
		shake(0.2)
		Sfx.play("crack", 1.6, -8.0)
		popup("Abgerutscht!", p + Vector2(0, -30), Color("#e0605f"), 22)
		return
	var moved := _last_pos.distance_to(p)
	_dev_sum += dist * moved
	_dev_len += moved
	_last_pos = p
	_cur_line.append(p)
	if best > prog:
		prog = best
	if prog >= s.size() - 2:
		_stroke_done()

func _stroke_done() -> void:
	engraving = false
	_carved.append(_cur_line)
	_cur_line = PackedVector2Array()
	Sfx.play("tink", 1.2, -6.0)
	stroke += 1
	prog = 0
	if stroke >= runes[cur].size():
		_rune_done()

func _rune_done() -> void:
	var tol: float = TOL[tier]
	var mean_dev := _dev_sum / maxf(1.0, _dev_len)
	var acc := clampf(1.0 - mean_dev / tol, 0.0, 1.0)
	var total_len := 0.0
	for s in runes[cur]:
		total_len += _length(s)
	var par: float = total_len / PAR[tier] + 0.35 * (runes[cur].size() - 1)
	var tf := clampf(par / maxf(0.01, _rune_t), 0.0, 1.0)
	var sc := clampf(acc * (0.55 + 0.45 * tf) - _slips * 0.08, 0.0, 1.0)
	_scores.append(sc)
	_accs.append(acc)
	_times.append(_rune_t / par)
	var col := Color("#ffd65a") if sc >= 0.85 else (Color("#8fe08a") if sc >= 0.6 else Color("#f3e3c3"))
	popup("%d%%" % roundi(sc * 100.0), _tablet_center() + Vector2(0, -RUNE_HALF - 50), col, 34)
	if sc >= 0.9:
		Sfx.play("perfect", 1.2, -8.0)
	else:
		Sfx.play("good", 1.0, -8.0)
	_next_wait = 0.45

func _end() -> void:
	var t := 0.0
	var a := 0.0
	var sp := 0.0
	for i in _scores.size():
		t += _scores[i]
		a += _accs[i]
		sp += _times[i]
	var n := maxf(1.0, _scores.size())
	finish(t / n, ["Genauigkeit %d%% · Tempo: %d%% der Sollzeit" % [roundi(100.0 * a / n), roundi(100.0 * sp / n)],
		"Abgerutscht: %d×" % _total_slips])

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var c := _tablet_center()
	draw_tex(tex_tablet, c, minf(stage.size.x * 0.62, 700.0))
	if state != "play" or cur >= runes.size():
		return
	var rune: Array = runes[cur]
	# Vorzeichnung
	var ga := 0.75 * _guide_a if tier >= 3 else (0.75 if tier == 1 else 0.5)
	if tier >= 3:
		ga = maxf(ga, 0.0)
	for i in rune.size():
		var s: PackedVector2Array = rune[i]
		if i < stroke:
			continue
		var a := ga if i == stroke else ga * 0.6
		if a > 0.01:
			stage.draw_polyline(s, Color(0.85, 0.9, 1.0, a), TOL[tier] * 1.6, true)
	# gravierte Rillen
	for l in _carved:
		_groove(l)
	if _cur_line.size() > 1:
		_groove(_cur_line)
	for sc in _scratches:
		stage.draw_line(sc[0], sc[1], Color(0.95, 0.85, 0.8, 0.7), 2.0, true)
	# Startpunkt / aktueller Ansatz mit Pfeil
	if _next_wait <= 0.0 and stroke < rune.size():
		var s: PackedVector2Array = rune[stroke]
		var p := s[prog]
		var pulse := 0.5 + 0.5 * sin(play_t * 8.0)
		if not engraving:
			stage.draw_circle(p, 9.0 + 4.0 * pulse, Color(1.0, 0.85, 0.35, 0.85))
			stage.draw_arc(p, 20.0 + 6.0 * pulse, 0, TAU, 32, Color(1.0, 0.85, 0.35, 0.5), 2.0, true)
		var ahead := mini(s.size() - 1, prog + 8)
		if ahead > prog:
			var dir := (s[ahead] - p).normalized()
			var tip := p + dir * 34.0
			stage.draw_line(p + dir * 14.0, tip, Color(1.0, 0.85, 0.35, 0.8), 3.0, true)
			stage.draw_line(tip, tip - dir.rotated(0.5) * 10.0, Color(1.0, 0.85, 0.35, 0.8), 3.0, true)
			stage.draw_line(tip, tip - dir.rotated(-0.5) * 10.0, Color(1.0, 0.85, 0.35, 0.8), 3.0, true)
		# Stichel
		if engraving:
			stage.draw_circle(_last_pos, 4.0, Color(1, 1, 1, 0.9))
			glow(_last_pos, 26.0, Color(1, 0.9, 0.6, 0.5))

func _groove(l: PackedVector2Array) -> void:
	var sh := PackedVector2Array()
	for p in l:
		sh.append(p + Vector2(1.5, 1.5))
	stage.draw_polyline(sh, Color(0.85, 0.85, 0.9, 0.5), 3.0, true)
	stage.draw_polyline(l, Color(0.07, 0.08, 0.12, 0.95), 4.0, true)

# ------------------------------------------------------------------ Test-Bot (fährt die Linie leicht zittrig nach)
func bot(_dt: float) -> void:
	if state != "play" or _next_wait > 0.0 or cur >= runes.size():
		return
	var s: PackedVector2Array = runes[cur][stroke]
	if not engraving:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = s[prog]
		_pointer(e)
		return
	for k in 3:
		var i := mini(s.size() - 1, prog + 6)
		var m := InputEventMouseMotion.new()
		m.position = s[i] + Vector2(randf_range(-3, 3), randf_range(-3, 3))
		_pointer(m)
		if not engraving or _next_wait > 0.0:
			return
		s = runes[cur][stroke]
