class_name SortGame
extends MiniGame
## Erz sortieren.
## Auf dem Förderband rollen Brocken heran und sammeln sich am Sortierplatz. Der vorderste Brocken
## muss mit der richtigen Richtungstaste in die richtige Kiste. Das Band wird immer schneller;
## stauen sich zu viele Brocken, fällt der älteste herunter.
## Mittel: seltenes Mondmetall (Leertaste, in den Beutel). Schwer: Katzengold (sieht nach Mondmetall
## aus, ist aber Schutt) und die Kisten werden zwischendurch umgestellt.

const KINDS := {
	"eisen": {"name": "Eisen", "tex": "ore_eisen"},
	"silber": {"name": "Silber", "tex": "ore_silber"},
	"kohle": {"name": "Kohle", "tex": "ore_kohle"},
	"schutt": {"name": "Schutt", "tex": "ore_stein"},
	"mond": {"name": "Mondmetall", "tex": "ore_mond"},
}
const DIRS := ["links", "oben", "rechts", "unten"]
const QUEUE_MAX := 6

var bins := {"links": "eisen", "oben": "silber", "rechts": "kohle", "unten": "schutt"}
var chunks: Array = []       # wartende {kind, fake, pos, rot, size, t}
var flying: Array = []       # {kind, fake, from, to, t, ok, rot, size}
var spawned := 0
var total := 30
var _spawn_t := 0.0
var correct := 0
var wrong := 0
var lost := 0
var combo := 0
var best_combo := 0
var _react_sum := 0.0
var _react_n := 0
var _front_since := 0.0
var _bin_bump := {}
var _swap_t := 0.0
var _swap_flash := 0.0
var _rng := RandomNumberGenerator.new()
var _lbl_info: Label
var _lbl_combo: Label
var _tex := {}

func _init() -> void:
	super()
	game_id = "sortieren"
	title = "Erz sortieren"

func info() -> Array:
	return ["Sortiere jeden Brocken in die richtige Kiste, bevor sich das Band staut. Immer nur der vorderste Brocken (am Sortierplatz) zählt. Das Band wird schneller. Falsch einsortiert oder heruntergefallen kostet Punkte.",
		"Pfeiltasten oder W A S D = Kiste in dieser Richtung. Leertaste = Mondmetall in den Beutel. Oder auf die Kiste klicken.",
		"Reaktion, schnelles Erkennen, Hand-Auge-Zuordnung unter Druck, auf Schwer: umdenken."]

func tier_note(t: int) -> String:
	return ["", "30 Brocken, vier Sorten.", "40 Brocken, schneller, dazu seltenes Mondmetall (Leertaste).", "50 Brocken, sehr schnell, Katzengold als Falle, die Kisten werden umgestellt."][t]

func _build() -> void:
	for k in KINDS:
		_tex[k] = Data.tex(KINDS[k].tex)
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)
	_lbl_combo = hud_label(Vector2(24, 88), 22)

func _spot() -> Vector2:
	return Vector2(stage.size.x * 0.5, stage.size.y * 0.5)

func _bin_pos(d: String) -> Vector2:
	var c := _spot()
	match d:
		"links": return c + Vector2(-300, 40)
		"rechts": return c + Vector2(300, 40)
		"oben": return c + Vector2(-60, -230)
		"unten": return c + Vector2(0, 250)
	return c

## Band läuft von rechts oben zum Sortierplatz; Warteplätze liegen darauf.
func _queue_pos(i: int) -> Vector2:
	var c := _spot()
	var dir := Vector2(1.0, -0.62).normalized()
	return c + dir * (i * 78.0)

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	bins = {"links": "eisen", "oben": "silber", "rechts": "kohle", "unten": "schutt"}
	chunks.clear()
	flying.clear()
	spawned = 0
	total = [0, 30, 40, 50][tier]
	_spawn_t = 0.3
	correct = 0
	wrong = 0
	lost = 0
	combo = 0
	best_combo = 0
	_react_sum = 0.0
	_react_n = 0
	_swap_t = 0.0
	_swap_flash = 0.0
	_bin_bump.clear()
	_update_hud()

func _interval() -> float:
	var f := float(spawned) / maxf(1.0, total - 1)
	var a: float = [0.0, 1.15, 0.95, 0.8][tier]
	var b: float = [0.0, 0.55, 0.45, 0.36][tier]
	return lerpf(a, b, f)

func _random_kind() -> Dictionary:
	var pool := ["eisen", "silber", "kohle", "schutt"]
	var r := _rng.randf()
	if tier >= 2 and r < 0.1:
		return {"kind": "mond", "fake": false}
	if tier >= 3 and r < 0.2:
		return {"kind": "schutt", "fake": true}   # Katzengold
	return {"kind": pool[_rng.randi() % pool.size()], "fake": false}

func _tick(dt: float) -> void:
	# Nachschub
	if spawned < total:
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_t = _interval()
			spawned += 1
			var k := _random_kind()
			k.pos = _queue_pos(QUEUE_MAX + 2)
			k.rot = _rng.randf() * TAU
			k.size = _rng.randf_range(0.85, 1.15)
			chunks.append(k)
			if chunks.size() > QUEUE_MAX:
				var gone: Dictionary = chunks.pop_front()
				lost += 1
				combo = 0
				_front_since = play_t
				popup("Heruntergefallen!", _spot() + Vector2(0, -80), Color("#e0605f"), 24)
				flying.append({"kind": gone.kind, "fake": gone.fake, "from": gone.pos, "to": gone.pos + Vector2(-40, 400), "t": 0.0, "ok": false, "rot": gone.rot, "size": gone.size})
				Sfx.play("thud", 0.6, -4.0)
				shake(0.2)
			_update_hud()
	# Brocken rücken auf
	for i in chunks.size():
		var target := _queue_pos(i)
		var ch: Dictionary = chunks[i]
		ch.pos = (ch.pos as Vector2).move_toward(target, 900.0 * dt)
		ch.rot += dt * (2.0 if ch.pos.distance_to(target) > 2.0 else 0.0)
	# Flug in die Kisten
	var keep := []
	for f in flying:
		f.t += dt / 0.22
		if f.t < 1.0:
			keep.append(f)
	flying = keep
	for k in _bin_bump.keys():
		_bin_bump[k] = maxf(0.0, _bin_bump[k] - dt * 4.0)
	_swap_flash = maxf(0.0, _swap_flash - dt)
	# Umstellen (Schwer)
	if tier >= 3:
		_swap_t += dt
		if _swap_t > 9.0 and spawned < total:
			_swap_t = 0.0
			_shuffle_bins()
	if spawned >= total and chunks.is_empty() and flying.is_empty():
		_end()

func _shuffle_bins() -> void:
	var kinds: Array = bins.values()
	var old := kinds.duplicate()
	while kinds == old:
		kinds.shuffle()
	var i := 0
	for d in DIRS:
		bins[d] = kinds[i]
		i += 1
	_swap_flash = 1.2
	popup("Kisten umgestellt!", _spot() + Vector2(0, -150), Color("#ffb84a"), 30)
	Sfx.play("alert", 1.0, -4.0)

func _key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var d := ""
	match ev.keycode:
		KEY_LEFT, KEY_A: d = "links"
		KEY_RIGHT, KEY_D: d = "rechts"
		KEY_UP, KEY_W: d = "oben"
		KEY_DOWN, KEY_S: d = "unten"
		KEY_SPACE: d = "beutel"
	if d != "":
		get_viewport().set_input_as_handled()
		_sort(d)

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var best := ""
		var bd := 110.0
		for d in DIRS:
			var dd: float = ev.position.distance_to(_bin_pos(d))
			if dd < bd:
				bd = dd
				best = d
		if tier >= 2 and ev.position.distance_to(_pouch_pos()) < 70.0:
			best = "beutel"
		if best != "":
			_sort(best)

func _pouch_pos() -> Vector2:
	return _spot() + Vector2(150, 150)

func _sort(d: String) -> void:
	if chunks.is_empty():
		return
	var ch: Dictionary = chunks[0]
	if ch.pos.distance_to(_queue_pos(0)) > 30.0:
		return   # noch nicht am Sortierplatz
	chunks.pop_front()
	var want := "beutel" if ch.kind == "mond" else ""
	if want == "":
		for k in bins:
			if bins[k] == ch.kind:
				want = k
	var ok := d == want
	var to := _pouch_pos() if d == "beutel" else _bin_pos(d)
	flying.append({"kind": ch.kind, "fake": ch.fake, "from": ch.pos, "to": to, "t": 0.0, "ok": ok, "rot": ch.rot, "size": ch.size})
	_bin_bump[d] = 1.0
	if ok:
		correct += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		Sfx.play("thud", 1.0 + minf(combo, 20) * 0.02, -6.0)
		if ch.kind == "mond":
			Sfx.play("collect", 1.0, -6.0)
			popup("Mondmetall!", to + Vector2(0, -50), Color("#ffd65a"), 24)
		if combo % 10 == 0:
			popup("%d in Folge!" % combo, _spot() + Vector2(0, -120), Color("#ffb84a"), 28)
		_react_sum += play_t - _front_since
		_react_n += 1
	else:
		wrong += 1
		combo = 0
		Sfx.play("anvil_dull", 1.3, -4.0)
		var real: String = "Katzengold = Schutt" if ch.fake else ("gehört in den Beutel" if ch.kind == "mond" else "das war " + KINDS[ch.kind].name)
		popup("Falsch! " + real, to + Vector2(0, -60), Color("#e0605f"), 20)
		shake(0.15)
	_front_since = play_t
	_update_hud()

func _end() -> void:
	var score := clampf((correct - 0.5 * wrong) / float(total), 0.0, 1.0)
	finish(score, ["Richtig %d · Falsch %d · Heruntergefallen %d" % [correct, wrong, lost],
		"Längste Serie %d · im Schnitt %.2f s pro Brocken" % [best_combo, _react_sum / maxf(1.0, _react_n)]])

func _update_hud() -> void:
	_lbl_info.text = "Brocken %d von %d" % [spawned, total]
	_lbl_combo.text = "Serie %d" % combo if combo >= 5 else ""

# ------------------------------------------------------------------ Zeichnen
func _draw_chunk(kind: String, fake: bool, pos: Vector2, rot: float, size: float, alpha: float = 1.0) -> void:
	var tex: Texture2D = _tex[kind] if not fake else _tex["schutt"]
	var mod := Color(1, 1, 1, alpha)
	if fake:
		mod = Color(1.25, 1.05, 0.45, alpha)   # Katzengold: gelblich glänzender Schutt
	draw_tex(tex, pos, 78.0 * size, rot * 0.15, mod)
	if fake:
		glow(pos + Vector2(-10, -8), 22.0, Color(1.0, 0.9, 0.4, 0.5 * alpha))

func _draw_stage() -> void:
	var f := GrindBench.serif(true)
	# Band
	var a := _queue_pos(0) - Vector2(1.0, -0.62).normalized() * 40.0
	var b := _queue_pos(QUEUE_MAX + 3)
	stage.draw_line(a, b, Color(0.18, 0.12, 0.08), 70.0)
	stage.draw_line(a, b, Color(0.32, 0.23, 0.16), 58.0)
	var dirv := (b - a).normalized()
	var off := fposmod(play_t * 120.0, 30.0)
	var ln := a.distance_to(b)
	var x := off
	while x < ln:
		var p := a + dirv * x
		var n := dirv.orthogonal() * 28.0
		stage.draw_line(p - n, p + n, Color(0, 0, 0, 0.25), 2.0)
		x += 30.0
	# Stau-Warnung: Plätze auf dem Band
	for i in QUEUE_MAX:
		var qp := _queue_pos(i)
		var full := i < chunks.size()
		var warn := chunks.size() >= QUEUE_MAX - 1 and i == QUEUE_MAX - 1
		stage.draw_arc(qp, 34.0, 0, TAU, 24, Color("#e0605f") if warn else Color(1, 1, 1, 0.12 if not full else 0.05), 2.0, true)
	# Sortierplatz
	stage.draw_arc(_spot(), 46.0, 0, TAU, 40, Color(1.0, 0.85, 0.4, 0.8), 3.0, true)
	# Kisten
	for d in DIRS:
		var bp := _bin_pos(d)
		var bump: float = _bin_bump.get(d, 0.0)
		var r := Rect2(bp - Vector2(80, 50), Vector2(160, 100)).grow(bump * 6.0)
		stage.draw_rect(r, Color(0.42, 0.28, 0.16))
		stage.draw_rect(r, Color(0.2, 0.12, 0.06), false, 4.0)
		stage.draw_line(r.position + Vector2(0, 33), r.position + Vector2(r.size.x, 33), Color(0.2, 0.12, 0.06), 2.0)
		stage.draw_line(r.position + Vector2(0, 66), r.position + Vector2(r.size.x, 66), Color(0.2, 0.12, 0.06), 2.0)
		var kind: String = bins[d]
		draw_tex(_tex[kind], bp + Vector2(0, -6), 56.0, 0.0, Color(1, 1, 1, 0.95))
		var key: String = {"links": "← A", "oben": "↑ W", "rechts": "→ D", "unten": "↓ S"}[d]
		var lab: String = KINDS[kind].name + "   " + key
		var col := CREAM if _swap_flash <= 0.0 else CREAM.lerp(Color("#ffb84a"), _swap_flash)
		stage.draw_string_outline(f, bp + Vector2(-76, 72), lab, HORIZONTAL_ALIGNMENT_LEFT, 152, 18, 6, Color(0.1, 0.05, 0.02, 0.9))
		stage.draw_string(f, bp + Vector2(-76, 72), lab, HORIZONTAL_ALIGNMENT_LEFT, 152, 18, col)
	if tier >= 2:
		var pp := _pouch_pos()
		stage.draw_circle(pp, 40.0 + _bin_bump.get("beutel", 0.0) * 6.0, Color(0.5, 0.36, 0.5))
		stage.draw_arc(pp, 40.0, 0, TAU, 32, Color(0.25, 0.15, 0.25), 3.0, true)
		draw_tex(_tex["mond"], pp, 44.0, 0.0, Color(1, 1, 1, 0.9))
		stage.draw_string_outline(f, pp + Vector2(-60, 62), "Beutel  Leertaste", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(0.1, 0.05, 0.02, 0.9))
		stage.draw_string(f, pp + Vector2(-60, 62), "Beutel  Leertaste", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CREAM)
	# Brocken (hinten zuerst)
	for i in range(chunks.size() - 1, -1, -1):
		var ch: Dictionary = chunks[i]
		_draw_chunk(ch.kind, ch.fake, ch.pos, ch.rot, ch.size * (1.15 if i == 0 else 1.0))
	for fl in flying:
		var t: float = fl.t
		var p: Vector2 = (fl.from as Vector2).lerp(fl.to, t) + Vector2(0, -sin(t * PI) * 60.0)
		_draw_chunk(fl.kind, fl.fake, p, fl.rot + t * 6.0, fl.size * (1.0 - 0.3 * t), 1.0 - t * 0.3)
		if not fl.ok and t > 0.6:
			stage.draw_string_outline(f, fl.to + Vector2(-10, 10), "✗", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0.1, 0.05, 0.02, 0.9))
			stage.draw_string(f, fl.to + Vector2(-10, 10), "✗", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#e0605f"))

# ------------------------------------------------------------------ Test-Bot (sortiert mit Reaktionszeit, manchmal falsch)
var _bot_wait := 0.0
func bot(dt: float) -> void:
	if state != "play" or chunks.is_empty():
		return
	_bot_wait -= dt
	if _bot_wait > 0.0:
		return
	_bot_wait = 0.4
	var ch: Dictionary = chunks[0]
	var d := "beutel" if ch.kind == "mond" else ""
	for k in bins:
		if bins[k] == ch.kind:
			d = k
	if randf() < 0.1:
		d = DIRS.pick_random()
	_sort(d)
