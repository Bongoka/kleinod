class_name ForgeRhythm
extends MiniGame
## Schwert schmieden im Takt.
## Oben läuft die Notenleiste von rechts nach links auf den Schlagring zu (wie bei Trommel-Rhythmusspielen).
## Jede Note gehört zu einer Stelle der Klinge (Angel, Mitte, Spitze). Kommt eine Note näher,
## leuchtet ihre Stelle auf der Klinge auf und ein Ring zieht sich dort zusammen: Wenn der Ring die
## Stelle berührt, muss der Hammer fallen.
## Stufen = Metall: Eisen (90 BPM), Silberstahl (112 BPM), Mondmetall (136 BPM).
## Die Lieder sind fest (gleiche Noten bei jedem Versuch), damit man sie wirklich meistern kann.

const BPMS := [0, 90, 112, 136]
const INTRO_BEATS := 8          # zwei Takte zum Reinhören, der zweite wird eingezählt
const BARS := 16
const ZONE_X := [0.24, 0.52, 0.8]   # Stellen auf der Klinge (Anteil der Klingenbreite)
const ZONE_COL := [Color("#5fb4ff"), Color("#ffd24a"), Color("#ff6a5a")]
const ZONE_KEY := ["A", "S", "D"]
const ZONE_NAME := ["Angel", "Mitte", "Spitze"]
const W_GOOD := 0.09
const W_OK := 0.14
const STRAY_COST := 0.35        # Fehlschlag (kein Ton in der Nähe / falsche Stelle) kostet so viel wie ein Drittel Treffer

var bpm := 90.0
var beat := 0.667
var look := 2.0                 # so viele Sekunden im Voraus sieht man Noten kommen
var w_perfect := 0.045
var notes: Array = []           # {t, z, z2, roll, len, done, val, hits, h1, h2, err}
var _player: AudioStreamPlayer
var _t0 := 0
var _delay := 0.0
var now := -10.0
var _end_t := 0.0
var combo := 0
var max_combo := 0
var strays := 0
var counts := {"perfekt": 0, "gut": 0, "knapp": 0, "daneben": 0}
var _zone_flash := [0.0, 0.0, 0.0]
var _hammer_z := 1
var _hammer_lift := 1.0
var _heat := 1.0
var _sparks: Array[CPUParticles2D] = []
var _lbl_combo: Label
var _lbl_acc: Label
var _lbl_count: Label
var _forged := false

var tex_blade: Texture2D
var tex_anvil: Texture2D
var tex_hammer: Texture2D

func _init() -> void:
	super()
	game_id = "schmieden"
	title = "Schwert schmieden"
	use_countdown = false

func info() -> Array:
	return ["Hämmere im Takt auf die leuchtenden Stellen der glühenden Klinge. Die Noten laufen oben auf den Ring zu; zugleich zieht sich auf der Klinge ein Ring um die Stelle zusammen. Je genauer du triffst, desto besser wird die Klinge. Lange Balken sind Wirbel: so oft schlagen wie möglich.",
		"A / S / D (oder J / K / L, oder ← ↓ →) für Angel / Mitte / Spitze. Oder auf die Stelle klicken/tippen. Doppelnoten: beide Tasten zugleich.",
		"Rhythmusgefühl, Notenlesen, Fingerfertigkeit. Jedes Lied ist fest – lerne es auswendig."]

func tier_names() -> Array:
	return ["", "Eisen", "Silberstahl", "Mondmetall"]

func tier_note(t: int) -> String:
	return ["", "90 Schläge pro Minute, einfache Muster.", "112 Schläge pro Minute, Achtel, Synkopen, Wirbel.", "136 Schläge pro Minute, Sechzehntel, Doppelnoten, Sprünge."][t]

func _build() -> void:
	tex_blade = Data.tex("obj_blade")
	tex_anvil = Data.tex("obj_anvil")
	tex_hammer = Data.tex("obj_hammer")
	_player = AudioStreamPlayer.new()
	_player.volume_db = -3.0
	add_child(_player)
	for i in 3:
		var p := CPUParticles2D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 26
		p.lifetime = 0.55
		p.direction = Vector2(0, -1)
		p.spread = 75.0
		p.initial_velocity_min = 180.0
		p.initial_velocity_max = 520.0
		p.gravity = Vector2(0, 900)
		p.scale_amount_min = 2.0
		p.scale_amount_max = 4.5
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.97, 0.75))
		g.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
		p.color_ramp = g
		stage.add_child(p)
		_sparks.append(p)
	_lbl_combo = hud_label(Vector2(24, 70), 26)
	_lbl_acc = hud_label(Vector2(24, 104), 18)
	_lbl_count = GrindBench.ink_label("", 90, CREAM, true)
	_lbl_count.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
	_lbl_count.add_theme_constant_override("outline_size", 12)
	_lbl_count.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_lbl_count.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_lbl_count.grow_vertical = Control.GROW_DIRECTION_BOTH
	_lbl_count.position.y -= 40
	hud.add_child(_lbl_count)
	var t := hud_label(Vector2(24, 18), 26)
	t.text = title

# ------------------------------------------------------------------ Lied erzeugen
## Rhythmus-Bausteine: Schlagzeitpunkte innerhalb eines Takts (in Schlägen).
const CELLS := [
	[],
	[[0, 1, 2, 3], [0, 2], [0, 1, 2], [0, 2, 3], [0, 1, 3], [0, 1, 1.5, 2, 3], [0, 2, 2.5, 3]],
	[[0, 1, 2, 3], [0, 0.5, 1, 2, 3], [0, 1, 1.5, 2.5, 3], [0, 1.5, 2, 3.5], [0, 0.5, 1, 1.5, 2, 3], [0, 1, 2, 2.5, 3, 3.5], [0, 0.5, 1.5, 2, 3]],
	[[0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5], [0, 0.25, 0.5, 1, 2, 2.5, 3], [0, 0.75, 1.5, 2, 2.75, 3.5], [0, 0.5, 0.75, 1, 1.5, 2, 3, 3.25, 3.5],
		[0, 1, 1.25, 1.5, 2.5, 3, 3.5], [0, 0.5, 1, 1.75, 2.5, 3, 3.25], [0, 0.25, 0.5, 0.75, 1, 2, 3]],
]

func _make_chart() -> void:
	notes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + tier * 31
	var cells: Array = CELLS[tier]
	# vier Grund-Takte, daraus 16 Takte mit Wiederholungen (A A B A' ...), damit das Lied lernbar ist
	var bars := []
	for i in 5:
		bars.append(_make_bar(rng, cells[rng.randi() % cells.size()]))
	var form := [0, 0, 1, 2, 0, 0, 1, 3, 1, 1, 0, 2, 4, 4, 1, 3]
	for b in BARS:
		var bar: Array = bars[form[b]]
		var base := float(INTRO_BEATS + b * 4)
		for n in bar:
			var nn: Dictionary = n.duplicate()
			nn.t = (base + float(n.b)) * beat
			nn.done = false
			nn.val = 0.0
			nn.hits = 0
			nn.h1 = -1.0
			nn.h2 = -1.0
			notes.append(nn)
		# Wirbel am Ende jeder vierten Zeile (ab Silberstahl)
		if tier >= 2 and b % 4 == 3 and b < BARS - 1:
			var last := base + 2.0
			var keep := []
			for n in notes:
				if n.t < last * beat - 0.001 or n.t >= (base + 4.0) * beat:
					keep.append(n)
			notes = keep
			var rl := 2.0 if tier == 2 else 1.5
			notes.append({"t": last * beat, "z": rng.randi() % 3, "z2": -1, "roll": true, "len": rl * beat,
				"done": false, "val": 0.0, "hits": 0, "h1": -1.0, "h2": -1.0})
	notes.sort_custom(func(a, b): return a.t < b.t)
	var last_n: Dictionary = notes[-1]
	_end_t = last_n.t + float(last_n.get("len", 0.0)) + 1.2

func _make_bar(rng: RandomNumberGenerator, cell: Array) -> Array:
	var out := []
	var z := rng.randi() % 3
	var mode := rng.randi() % 4   # 0 gleich, 1 Pendel, 2 Lauf, 3 frei
	var dir := 1 if rng.randf() < 0.5 else -1
	for i in cell.size():
		if i > 0:
			match mode:
				0:
					if rng.randf() < 0.3:
						z = (z + 1 + rng.randi() % 2) % 3
				1:
					z = 2 - z if z != 1 else (0 if rng.randf() < 0.5 else 2)
				2:
					z += dir
					if z > 2 or z < 0:
						dir = -dir
						z += 2 * dir
				3:
					var step := 1 if tier < 3 else 1 + rng.randi() % 2
					z = clampi(z + (step if rng.randf() < 0.5 else -step), 0, 2)
		var z2 := -1
		if tier == 3 and (float(cell[i]) == 0.0 or float(cell[i]) == 2.0) and rng.randf() < 0.45:
			z2 = (z + 1 + rng.randi() % 2) % 3
		elif tier == 2 and float(cell[i]) == 0.0 and rng.randf() < 0.2:
			z2 = (z + 1 + rng.randi() % 2) % 3
		out.append({"b": cell[i], "z": z, "z2": z2, "roll": false, "len": 0.0})
	return out

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	bpm = BPMS[tier]
	beat = 60.0 / bpm
	look = [0, 2.3, 1.9, 1.55][tier]
	w_perfect = [0, 0.05, 0.045, 0.04][tier]
	_make_chart()
	combo = 0
	max_combo = 0
	strays = 0
	counts = {"perfekt": 0, "gut": 0, "knapp": 0, "daneben": 0}
	_heat = 1.0
	_forged = false
	Sfx.music_off()
	_player.stream = Sfx.stream("forge_%d" % int(bpm))
	_player.volume_db = -3.0
	_player.play()
	_t0 = Time.get_ticks_usec()
	_delay = AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()
	now = -_delay
	_update_hud()

func _on_stop() -> void:
	if _player and _player.playing:
		var tw := create_tween()
		tw.tween_property(_player, "volume_db", -40.0, 0.6)
		tw.tween_callback(_player.stop)
	_lbl_count.text = ""

func _song_time() -> float:
	return (Time.get_ticks_usec() - _t0) / 1000000.0 - _delay

func _tick(dt: float) -> void:
	now = _song_time()
	# Einzählen im zweiten Takt
	var b := floori(now / beat)
	if b >= 4 and b < INTRO_BEATS:
		var txt: String = ["1", "2", "3", "Los!"][b - 4]
		if _lbl_count.text != txt:
			_lbl_count.text = txt
			Sfx.play("tick", 1.0 if b < 7 else 1.5, -4.0, 0.0)
	elif b >= INTRO_BEATS and _lbl_count.text != "":
		_lbl_count.text = ""
	# verpasste Noten
	for n in notes:
		if n.done:
			continue
		if n.t > now + 0.5:
			break
		if n.roll:
			if now > n.t + n.len + 0.05:
				_judge_roll(n)
		elif now > n.t + W_OK:
			_judge(n, -1.0)
	for i in 3:
		_zone_flash[i] = maxf(0.0, _zone_flash[i] - dt * 5.0)
	_hammer_lift = minf(1.0, _hammer_lift + dt * 6.0)
	_heat = maxf(0.35, 1.0 - clampf((now - INTRO_BEATS * beat) / maxf(1.0, _end_t - INTRO_BEATS * beat), 0.0, 1.0) * 0.55)
	if now > _end_t:
		_finish_song()

func _finish_song() -> void:
	var total := 0.0
	var got := 0.0
	for n in notes:
		var w := 2.0 if n.roll else 1.0
		total += w
		got += float(n.val) * w
	var score := clampf((got - strays * STRAY_COST) / maxf(1.0, total), 0.0, 1.0)
	finish(score, [
		"Perfekt %d · Gut %d · Knapp %d · Daneben %d" % [counts.perfekt, counts.gut, counts.knapp, counts.daneben],
		"Größte Kombo: %d von %d · Fehlschläge: %d" % [max_combo, notes.size(), strays],
	])

# ------------------------------------------------------------------ Eingabe
func _key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	var z := -1
	match ev.keycode:
		KEY_A, KEY_J, KEY_LEFT: z = 0
		KEY_S, KEY_K, KEY_DOWN: z = 1
		KEY_D, KEY_L, KEY_RIGHT: z = 2
	if z >= 0:
		get_viewport().set_input_as_handled()
		_strike(z)

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var best := -1
		var bd := 140.0
		for i in 3:
			var d: float = ev.position.distance_to(_zone_pos(i))
			if d < bd:
				bd = d
				best = i
		if best >= 0:
			_strike(best)

func _strike(z: int) -> void:
	now = _song_time()
	_hammer_z = z
	_hammer_lift = 0.0
	_zone_flash[z] = 1.0
	# Wirbel aktiv?
	for n in notes:
		if n.roll and not n.done and now >= n.t - 0.05 and now <= n.t + n.len + 0.05:
			n.hits += 1
			_hit_fx(z, 0.6)
			Sfx.play("anvil", [0.8, 1.0, 1.25][z] * 1.05, -6.0, 0.03)
			return
	# passende Note suchen (früheste ungewertete im Fenster mit dieser Stelle)
	var cand: Dictionary = {}
	var wrong := false
	for n in notes:
		if n.done or n.roll:
			continue
		if n.t > now + W_OK:
			break
		if absf(n.t - now) <= W_OK:
			if n.z == z or n.z2 == z:
				cand = n
				break
			wrong = true
	if cand.is_empty():
		strays += 1
		combo = 0
		Sfx.play("anvil_dull", 1.0, -4.0)
		popup("Falsch!" if wrong else "Fehlschlag", _zone_pos(z) + Vector2(0, -90), Color("#e0605f"), 24)
		shake(0.15)
		_update_hud()
		return
	var err: float = now - float(cand.t)
	if cand.z2 >= 0:
		# Doppelnote: beide Stellen müssen fallen
		if cand.z == z:
			cand.h1 = err
		else:
			cand.h2 = err
		Sfx.play("anvil", [0.8, 1.0, 1.25][z], -6.0, 0.0)
		_hit_fx(z, 0.5)
		if cand.h1 > -1.0 and cand.h2 > -1.0:
			_judge(cand, maxf(absf(cand.h1), absf(cand.h2)))
		return
	_judge(cand, absf(err))

func _judge(n: Dictionary, err: float) -> void:
	n.done = true
	var zp := _zone_pos(n.z)
	var hit_pos := Vector2(_hit_x(), _lane_y())
	if err < 0.0:
		n.val = 0.0
		counts.daneben += 1
		combo = 0
		popup("Daneben", hit_pos + Vector2(0, 54), Color("#e0605f"), 22)
	else:
		var label := ""
		var col := Color.WHITE
		if err <= w_perfect:
			n.val = 1.0
			counts.perfekt += 1
			label = "Perfekt!"
			col = Color("#ffd65a")
		elif err <= W_GOOD:
			n.val = 0.72
			counts.gut += 1
			label = "Gut"
			col = Color("#8fe08a")
		else:
			n.val = 0.38
			counts.knapp += 1
			label = "Knapp"
			col = Color("#9cc8ff")
		combo += 1
		max_combo = maxi(max_combo, combo)
		popup(label, hit_pos + Vector2(0, 54), col, 26 if n.val >= 1.0 else 22)
		var p: float = [0.8, 1.0, 1.25][n.z]
		Sfx.play("anvil", p, -2.0 if n.val >= 1.0 else -5.0, 0.0)
		_hit_fx(n.z, n.val)
		if n.z2 >= 0:
			_hit_fx(n.z2, n.val)
		if n.val >= 1.0:
			shake(0.12)
		if combo > 0 and combo % 25 == 0:
			popup("%d Kombo!" % combo, zp + Vector2(0, -130), Color("#ffb84a"), 30)
	_update_hud()

func _judge_roll(n: Dictionary) -> void:
	n.done = true
	var target := maxf(3.0, n.len * 7.5)
	n.val = clampf(float(n.hits) / target, 0.0, 1.0)
	var hit_pos := Vector2(_hit_x(), _lane_y())
	popup("Wirbel %d×" % n.hits, hit_pos + Vector2(0, 54), Color("#ffb84a") if n.val >= 1.0 else Color("#f3e3c3"), 24)
	if n.val < 0.3:
		combo = 0
	_update_hud()

func _hit_fx(z: int, q: float) -> void:
	var p := _sparks[z]
	p.position = _zone_pos(z)
	p.amount = int(10 + 26 * q)
	p.restart()
	p.emitting = true

func _update_hud() -> void:
	_lbl_combo.text = "Kombo %d" % combo if combo >= 3 else ""
	var judged := 0
	var got := 0.0
	for n in notes:
		if n.done:
			judged += 1
			got += n.val
	_lbl_acc.text = "Treffsicherheit %d%%" % roundi(100.0 * maxf(0.0, got - strays * STRAY_COST) / maxf(1.0, judged)) if judged > 0 else ""

# ------------------------------------------------------------------ Geometrie
func _blade_rect() -> Rect2:
	var w := minf(stage.size.x * 0.66, 860.0)
	var h := w * 0.2
	var c := Vector2(stage.size.x * 0.5, stage.size.y * 0.66)
	return Rect2(c - Vector2(w, h) / 2.0, Vector2(w, h))

func _zone_pos(z: int) -> Vector2:
	var r := _blade_rect()
	return Vector2(r.position.x + r.size.x * ZONE_X[z], r.get_center().y)

func _lane_y() -> float:
	return 190.0

func _hit_x() -> float:
	return 150.0

func _note_x(t: float) -> float:
	var lane_len := stage.size.x - 60.0 - _hit_x()
	return _hit_x() + (t - now) / look * lane_len

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	if state == "intro" and notes.is_empty():
		_draw_forge(false)
		return
	_draw_forge(true)
	_draw_lane()

func _draw_forge(active: bool) -> void:
	var br := _blade_rect()
	draw_tex(tex_anvil, Vector2(br.get_center().x + br.size.x * 0.05, br.end.y + br.size.x * 0.2), br.size.x * 0.78)
	# Glühen unter der Klinge
	glow(br.get_center(), br.size.x * 0.55, Color(1.0, 0.45, 0.1, 0.22 * _heat))
	var heat_col := Color(1.0, 0.75 + 0.25 * _heat, 0.6 + 0.4 * _heat).lerp(Color(0.75, 0.45, 0.4), 1.0 - _heat)
	draw_tex(tex_blade, br.get_center(), br.size.x, 0.0, heat_col)
	if not active:
		return
	# Stellen auf der Klinge
	for z in 3:
		var p := _zone_pos(z)
		var col: Color = ZONE_COL[z]
		var soon := 99.0
		for n in notes:
			if n.done:
				continue
			if n.t - now > beat * 1.2:
				break
			if n.z == z or n.z2 == z:
				soon = minf(soon, n.t - now)
		var lit := 0.0
		if soon < 90.0:
			lit = clampf(1.0 - soon / (beat * 1.2), 0.0, 1.0)
		glow(p, 60.0 + 30.0 * lit, Color(col, 0.18 + 0.55 * lit + 0.5 * _zone_flash[z]))
		stage.draw_arc(p, 26.0, 0, TAU, 32, Color(col, 0.55 + 0.45 * lit), 3.0, true)
		if soon < 90.0 and soon > -0.08:
			var rr := 26.0 + maxf(0.0, soon) / (beat * 1.2) * 120.0
			stage.draw_arc(p, rr, 0, TAU, 48, Color(col, 0.35 + 0.6 * lit), 4.0, true)
		var f := GrindBench.serif(true)
		stage.draw_string_outline(f, p + Vector2(-8, 62), ZONE_KEY[z], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0.1, 0.05, 0.02, 0.85))
		stage.draw_string(f, p + Vector2(-8, 62), ZONE_KEY[z], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CREAM)
	# Hammer
	_draw_hammer(_zone_pos(_hammer_z), ease(_hammer_lift, 0.4))

## Hammer: Drehpunkt am Griffende rechts der Stelle; beim Schlag liegt er waagerecht, der Kopf auf der Stelle.
func _draw_hammer(target: Vector2, lift: float) -> void:
	if tex_hammer == null:
		return
	var s := 230.0 / float(tex_hammer.get_height())
	var length := 230.0 * 0.86
	var pivot := target + Vector2(length, -22.0)
	var rot := -PI / 2.0 + 1.05 * lift
	stage.draw_set_transform(pivot, rot, Vector2(s, s))
	stage.draw_texture(tex_hammer, Vector2(-tex_hammer.get_width() / 2.0, -tex_hammer.get_height()))
	stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_lane() -> void:
	var y := _lane_y()
	var x0 := _hit_x()
	var x1 := stage.size.x - 40.0
	stage.draw_rect(Rect2(x0 - 60, y - 44, x1 - x0 + 80, 88), Color(0.08, 0.05, 0.03, 0.6))
	stage.draw_line(Vector2(x0 - 60, y - 44), Vector2(x1 + 20, y - 44), Color(CREAM, 0.25), 1.0)
	stage.draw_line(Vector2(x0 - 60, y + 44), Vector2(x1 + 20, y + 44), Color(CREAM, 0.25), 1.0)
	# Taktstriche
	var b0 := floori((now - 0.5) / beat)
	var b1 := ceili((now + look) / beat)
	for b in range(maxi(0, b0), b1 + 1):
		var x := _note_x(b * beat)
		if x < x0 - 50 or x > x1:
			continue
		var bar := b % 4 == 0
		stage.draw_line(Vector2(x, y - (40 if bar else 22)), Vector2(x, y + (40 if bar else 22)), Color(CREAM, 0.35 if bar else 0.12), 2.0 if bar else 1.0)
	# Fortschritt
	var prog := clampf(now / _end_t, 0.0, 1.0)
	stage.draw_rect(Rect2(x0 - 60, y + 46, (x1 - x0 + 80) * prog, 4), Color(1.0, 0.6, 0.2, 0.7))
	# Schlagring
	var beat_pulse := 1.0 - fposmod(now, beat) / beat
	stage.draw_circle(Vector2(x0, y), 34.0, Color(0.1, 0.06, 0.03, 0.8))
	stage.draw_arc(Vector2(x0, y), 34.0 + 4.0 * beat_pulse, 0, TAU, 40, Color(CREAM, 0.6 + 0.3 * beat_pulse), 3.0, true)
	# Noten (hinten zuerst)
	var f := GrindBench.serif(true)
	for i in range(notes.size() - 1, -1, -1):
		var n: Dictionary = notes[i]
		if n.done and not n.roll:
			continue
		var x := _note_x(n.t)
		if x > x1 + 40:
			continue
		if n.roll:
			var xe := _note_x(n.t + n.len)
			if xe < x0 - 40:
				continue
			var col: Color = ZONE_COL[n.z]
			var xa := maxf(x, x0)
			if xe > xa:
				stage.draw_rect(Rect2(xa, y - 20, xe - xa, 40), Color(col, 0.75 if not n.done else 0.3))
			stage.draw_circle(Vector2(xa, y), 24.0, col)
			stage.draw_string(f, Vector2(xa + 30, y + 8), "Wirbel! %d" % n.hits if now >= n.t else "Wirbel", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.15, 0.08, 0.03))
			continue
		if x < x0 - 60:
			continue
		if n.z2 >= 0:
			_note_disc(Vector2(x, y - 14), n.z, f, 22.0)
			_note_disc(Vector2(x, y + 14), n.z2, f, 22.0)
		else:
			_note_disc(Vector2(x, y), n.z, f, 28.0)

func _note_disc(p: Vector2, z: int, f: Font, r: float) -> void:
	var col: Color = ZONE_COL[z]
	stage.draw_circle(p + Vector2(0, 3), r, Color(0, 0, 0, 0.35))
	stage.draw_circle(p, r, col)
	stage.draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.35, Color(1, 1, 1, 0.35))
	stage.draw_arc(p, r, 0, TAU, 32, col.darkened(0.5), 2.0, true)
	stage.draw_string(f, p + Vector2(-r * 0.32, r * 0.32), ZONE_KEY[z], HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.95), Color(0.15, 0.08, 0.03))

# ------------------------------------------------------------------ Ergebnis: echte Waffe schmieden
const METAL_OF := ["", "eisen", "silber", "mond"]
const METAL_COST := [0, 0, 2, 3]
var _fire_wood := ""

func _result_extra(box: VBoxContainer) -> void:
	var metal: String = METAL_OF[tier]
	var cost: int = METAL_COST[tier]
	var q := Game.forge_quality(last_score)
	# Holz im Schmiedefeuer: besseres Holz brennt heißer und hebt die Güte (verbraucht 1 Stück)
	_fire_wood = Game.best_wood()
	if _fire_wood != "":
		q = minf(1.0, q + float(Data.WOODS[_fire_wood].fire))
	var head := "Daraus eine Waffe schmieden (%s, Güte %d%%)" % [Data.METALS[metal].name, roundi(q * 100.0)]
	if _fire_wood != "":
		head += " · Feuer: %s +%d%%" % [Data.WOODS[_fire_wood].name, roundi(float(Data.WOODS[_fire_wood].fire) * 100.0)]
	else:
		head += " · ohne Holz im Feuer (Holz gibt mehr Güte)"
	if cost > 0:
		head += " · kostet %d %s, du hast %d" % [cost, Data.METALS[metal].name, int(Game.s.mats[metal])]
	box.add_child(UI.label(head, 15, INK, true))
	var can := int(Game.s.mats[metal]) >= cost
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for h in Data.HERO_DEFS:
		var cur: Dictionary = Game.gear(h.id).w
		var txt := "%s: %s  (jetzt %d%% %s)" % [h.name, Data.WEAPONS[h.weapon].name, roundi(float(cur.q) * 100.0), Data.METALS[cur.metal].name]
		var b := UI.button(txt, Callable(), "alt", 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not can or _forged
		b.pressed.connect(_forge_for.bind(h.id, metal, cost, q, grid))
		grid.add_child(b)
	box.add_child(grid)
	if not can:
		box.add_child(UI.label("Silberstahl und Mondmetall gibt es als Kampfbeute. Üben kostet nichts.", 13, UI.SOFT, true))

func _forge_for(hero_id: String, metal: String, cost: int, q: float, grid: GridContainer) -> void:
	if _forged:
		return
	_forged = true
	if _fire_wood != "" and int(Game.s.mats.get(_fire_wood, 0)) > 0:
		Game.s.mats[_fire_wood] = int(Game.s.mats[_fire_wood]) - 1
	Game.forge_weapon(hero_id, metal, cost, q)
	for b in grid.get_children():
		(b as Button).disabled = true
	Sfx.play("collect")
	popup("Geschmiedet!", stage.size / 2.0, Color("#ffd65a"), 40)

# ------------------------------------------------------------------ Test-Bot (schlägt jede Note, sobald sie fällig ist)
func bot(_dt: float) -> void:
	if state != "play":
		return
	now = _song_time()
	for n in notes:
		if n.done or n.t > now:
			continue
		if n.roll:
			if now < n.t + n.len:
				_strike(n.z)
			continue
		_strike(n.z)
		if n.z2 >= 0 and not n.done:
			_strike(n.z2)
