class_name PourGame
extends MiniGame
## Metall gießen.
## Gussformen fahren nacheinander unter den Tiegel. Gedrückt halten kippt den Tiegel – aber er
## kippt träge, und das flüssige Metall braucht einen Moment, bis es unten ankommt. Man muss also
## loslassen, BEVOR der Füllstrich erreicht ist. Jede Form hat einen Strich; bewertet wird, wie
## genau die Oberfläche am Ende auf dem Strich steht. Übergelaufen = wertlos.
## Der Vorrat im Tiegel ist knapp: was danebengeht, fehlt am Ende.
## Ab Mittel haben die Formen schräge Wände (die Oberfläche steigt nicht gleichmäßig), ab Schwer Stufen und Keile.

const GRAVITY := 1500.0
const MOLD_GAP := 250.0

var molds: Array = []        # {x, h, prof:[[y, w]...], cum:[], cap, line, vol, judged, score, over, cool}
var packets: Array = []      # fallende Metalltropfen {y, v, vol}
var cur := 0                 # Index der Form unter dem Tiegel
var tilt := 0.0
var holding := false
var supply := 0.0
var supply_max := 0.0
var spilled := 0.0
var _move_t := 0.0           # >0 während das Band weiterfährt
var _shift := 0.0            # Band-Versatz in Pixel (wächst beim Weiterfahren)
var _shift_from := 0.0
var _dwell := 0.0
var dwell_max := 4.0
var _time_saved := 0.0
var _rng := RandomNumberGenerator.new()
var _lbl_info: Label
var _lbl_supply: Label
var _next_btn: Button
var _splash: CPUParticles2D
var tex_crucible: Texture2D

func _init() -> void:
	super()
	game_id = "giessen"
	title = "Metall gießen"

func info() -> Array:
	return ["Fülle jede Gussform genau bis zu ihrem Strich. Der Tiegel kippt träge und das Metall braucht einen Moment im Fall – lass früh genug los! Übergelaufene Formen zählen nichts, und der Vorrat im Tiegel ist knapp. Jede Form steht nur kurz unter dem Tiegel; mit → kannst du früher weiterfahren (Zeitbonus).",
		"Leertaste oder Maustaste gedrückt halten = gießen. → / Enter oder „Weiter“ = nächste Form.",
		"Vorausdenken (Verzögerung einplanen), Mengen und Füllhöhen schätzen, Ruhe unter Zeitdruck."]

func tier_note(t: int) -> String:
	return ["", "6 gerade Formen, viel Zeit, großzügiger Vorrat.", "8 Formen, auch schräge Wände; der Tiegel reagiert träger.", "10 Formen mit Stufen und Keilen, knapper Vorrat, wenig Zeit."][t]

func _build() -> void:
	tex_crucible = Data.tex("obj_crucible")
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_info = hud_label(Vector2(24, 60), 18)
	_lbl_supply = hud_label(Vector2(24, 88), 18)
	_next_btn = GrindBench.plaque("Weiter ▶", 20)
	_next_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_next_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_next_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_next_btn.offset_right = -24
	_next_btn.offset_left = -24
	_next_btn.offset_bottom = -24
	_next_btn.offset_top = -24
	_next_btn.pressed.connect(_advance)
	_next_btn.visible = false
	hud.add_child(_next_btn)
	_splash = CPUParticles2D.new()
	_splash.amount = 40
	_splash.lifetime = 0.5
	_splash.emitting = false
	_splash.direction = Vector2(0, -1)
	_splash.spread = 70.0
	_splash.initial_velocity_min = 60.0
	_splash.initial_velocity_max = 200.0
	_splash.gravity = Vector2(0, 700)
	_splash.scale_amount_min = 2.0
	_splash.scale_amount_max = 4.0
	_splash.color = Color(1.0, 0.7, 0.25)
	stage.add_child(_splash)

func _spout() -> Vector2:
	return Vector2(stage.size.x * 0.44, 210.0)

func _belt_y() -> float:
	return stage.size.y - 110.0

func _mold_x(i: int) -> float:
	return _spout().x + (i * MOLD_GAP) - _shift

# ------------------------------------------------------------------ Formen
func _make_mold() -> Dictionary:
	var h := _rng.randf_range(90.0, 150.0)
	var kinds := ["rect"]
	if tier >= 2:
		kinds += ["wide_top", "narrow_top"]
	if tier >= 3:
		kinds += ["step", "wedge", "step_in"]
	var k: String = kinds[_rng.randi() % kinds.size()]
	var wb := _rng.randf_range(60.0, 130.0)
	var prof := []     # Breite je Höhe (von unten), 1 px Schritte
	for y in int(h) + 1:
		var f := float(y) / h
		var w := wb
		match k:
			"wide_top": w = lerpf(wb * 0.55, wb * 1.35, f)
			"narrow_top": w = lerpf(wb * 1.3, wb * 0.6, f)
			"step": w = wb * (0.5 if f < 0.45 else 1.3)
			"step_in": w = wb * (1.35 if f < 0.5 else 0.6)
			"wedge": w = lerpf(10.0, wb * 1.5, f)
		prof.append(maxf(8.0, w))
	var cum := [0.0]
	for y in range(1, prof.size()):
		cum.append(cum[-1] + (prof[y] + prof[y - 1]) * 0.5)
	var line := h * _rng.randf_range(0.5, 0.85)
	return {"h": h, "prof": prof, "cum": cum, "cap": cum[-1], "line": line, "vol": 0.0,
		"judged": false, "score": 0.0, "over": false, "kind": k}

func _level(m: Dictionary) -> float:
	var cum: Array = m.cum
	var v: float = m.vol
	if v <= 0.0:
		return 0.0
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] < v:
			lo = mid
		else:
			hi = mid
	var seg: float = cum[hi] - cum[lo]
	return lo + (v - cum[lo]) / maxf(seg, 0.001)

func _vol_at(m: Dictionary, level: float) -> float:
	var cum: Array = m.cum
	var i := clampi(int(level), 0, cum.size() - 2)
	return lerpf(cum[i], cum[i + 1], level - i)

# ------------------------------------------------------------------ Ablauf
func _begin() -> void:
	_rng.randomize()
	molds.clear()
	packets.clear()
	var n: int = [0, 6, 8, 10][tier]
	var need := 0.0
	for i in n:
		var m := _make_mold()
		molds.append(m)
		need += _vol_at(m, m.line)
	supply_max = need * [0.0, 1.45, 1.25, 1.12][tier]
	supply = supply_max
	spilled = 0.0
	cur = 0
	tilt = 0.0
	holding = false
	_shift = -MOLD_GAP * 2.0
	_shift_from = _shift
	_move_t = 0.6
	dwell_max = [0.0, 5.5, 4.2, 3.4][tier]
	_dwell = dwell_max
	_time_saved = 0.0
	_next_btn.visible = true
	_update_hud()

func _on_stop() -> void:
	Sfx.stop_loop("pour_loop")
	_next_btn.visible = false
	holding = false

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo:
		if ev.keycode == KEY_SPACE:
			holding = ev.pressed
			get_viewport().set_input_as_handled()
		elif ev.pressed and ev.keycode in [KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_D]:
			get_viewport().set_input_as_handled()
			_advance()

func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		holding = ev.pressed

func _advance() -> void:
	if state != "play" or _move_t > 0.0 or cur >= molds.size():
		return
	_time_saved += maxf(0.0, _dwell)
	_judge(cur)
	cur += 1
	_shift_from = _shift
	_move_t = 0.55
	_dwell = dwell_max
	Sfx.play("thud", 0.7, -8.0)

func _judge(i: int) -> void:
	var m: Dictionary = molds[i]
	m.judged = true
	var lv := _level(m)
	var tol: float = [0.0, 14.0, 10.0, 7.0][tier]
	var err := absf(lv - m.line)
	if m.over:
		m.score = 0.0
	else:
		m.score = clampf(1.0 - err / (tol * 2.5), 0.0, 1.0)
		if err <= tol * 0.25:
			m.score = 1.0
	var p := Vector2(_mold_x(i), _belt_y() - m.h - 40.0)
	if m.over:
		popup("Übergelaufen!", p, Color("#e0605f"), 24)
	elif m.vol <= 0.0:
		popup("Leer", p, Color("#e0605f"), 24)
	else:
		var txt := "Perfekt!" if m.score >= 1.0 else ("%+d px" % roundi(lv - m.line))
		popup(txt, p, Color("#ffd65a") if m.score >= 0.85 else (Color("#8fe08a") if m.score >= 0.5 else Color("#f3e3c3")), 26)
		if m.score >= 1.0:
			Sfx.play("perfect", 1.3, -10.0)

func _tick(dt: float) -> void:
	# Band
	if _move_t > 0.0:
		_move_t -= dt
		var target := cur * MOLD_GAP
		var f := 1.0 - clampf(_move_t / 0.55, 0.0, 1.0)
		_shift = lerpf(_shift_from, float(target), ease(f, -2.0))
		if _move_t <= 0.0:
			_shift = target
			if cur >= molds.size():
				_end()
				return
	elif cur < molds.size():
		_dwell -= dt
		if _dwell <= 0.0:
			_advance()
	# Tiegel
	var k: float = [0.0, 5.0, 3.6, 2.8][tier]
	var want := 1.0 if (holding and supply > 0.0) else 0.0
	tilt += (want - tilt) * minf(1.0, dt * k)
	var flow := smoothstep(0.28, 1.0, tilt) * 5200.0 * dt
	flow = minf(flow, supply)
	if flow > 0.5:
		supply -= flow
		packets.append({"y": _spout().y + 8.0, "v": 60.0, "vol": flow})
		Sfx.loop("pour_loop", -12.0 + 10.0 * tilt, 0.8 + 0.3 * tilt)
	else:
		Sfx.stop_loop("pour_loop")
	# Tropfen fallen
	var sx := _spout().x
	var keep := []
	for p in packets:
		p.v += GRAVITY * dt
		p.y += p.v * dt
		var hit := _landing(sx)
		var surf: float = hit[1]
		if p.y >= surf:
			_land(hit[0], p.vol, Vector2(sx, surf))
		else:
			keep.append(p)
	packets = keep
	_update_hud()

## Welche Form ist unter dem Ausguss? -> [index oder -1, Höhe der Oberfläche]
func _landing(x: float) -> Array:
	var by := _belt_y()
	for i in molds.size():
		var m: Dictionary = molds[i]
		var mx := _mold_x(i)
		var top_w: float = m.prof[-1]
		if absf(x - mx) <= top_w * 0.5:
			return [i, by - _level(m)]
	return [-1, by]

func _land(i: int, vol: float, pos: Vector2) -> void:
	if i < 0 or molds[i].judged:
		spilled += vol
		if randf() < 0.3:
			_splash.position = pos
			_splash.restart()
			_splash.emitting = true
		return
	var m: Dictionary = molds[i]
	m.vol += vol
	if m.vol > m.cap:
		spilled += m.vol - m.cap
		m.vol = m.cap
		if not m.over:
			m.over = true
			shake(0.25)
			Sfx.play("sizzle", 1.0, -4.0)
		_splash.position = pos
		_splash.restart()
		_splash.emitting = true

func _end() -> void:
	var total := 0.0
	var perfect := 0
	var over := 0
	for m in molds:
		total += m.score
		if m.score >= 1.0:
			perfect += 1
		if m.over:
			over += 1
	var acc := total / maxf(1.0, molds.size())
	var speed := clampf(_time_saved / (dwell_max * molds.size()), 0.0, 1.0)
	var score := acc * (0.88 + 0.12 * speed)
	finish(score, [
		"Genauigkeit %d%% · Zeitbonus +%d%%" % [roundi(acc * 100.0), roundi(speed * 12.0)],
		"Perfekte Formen %d von %d · übergelaufen %d" % [perfect, molds.size(), over],
		"Verschüttet: %d%% des Vorrats" % roundi(100.0 * spilled / maxf(1.0, supply_max)),
	])

func _update_hud() -> void:
	_lbl_info.text = "Form %d von %d" % [mini(cur + 1, molds.size()), molds.size()]
	_lbl_supply.text = "Vorrat %d%%" % roundi(100.0 * supply / maxf(1.0, supply_max))

# ------------------------------------------------------------------ Zeichnen
func _draw_stage() -> void:
	var by := _belt_y()
	# Band
	stage.draw_rect(Rect2(0, by, stage.size.x, 26), Color(0.2, 0.14, 0.1))
	stage.draw_rect(Rect2(0, by, stage.size.x, 4), Color(0.45, 0.33, 0.22))
	var off := fposmod(-_shift, 40.0)
	var x := off
	while x < stage.size.x:
		stage.draw_line(Vector2(x, by + 6), Vector2(x, by + 24), Color(0, 0, 0, 0.35), 2.0)
		x += 40.0
	for i in molds.size():
		var mx := _mold_x(i)
		if mx < -200 or mx > stage.size.x + 200:
			continue
		_draw_mold(molds[i], mx, by, i == cur)
	# Strahl
	var sp := _spout()
	for p in packets:
		var r := clampf(sqrt(p.vol) * 0.9, 2.0, 7.0)
		stage.draw_circle(Vector2(sp.x, p.y), r, Color(1.0, 0.72, 0.25))
	if packets.size() > 1:
		var ys := packets[0].y as float
		var ye := packets[-1].y as float
		var w := clampf(sqrt(packets[-1].vol) * 1.2, 2.0, 9.0)
		stage.draw_line(Vector2(sp.x, minf(ys, ye)), Vector2(sp.x, maxf(ys, ye)), Color(1.0, 0.65, 0.2, 0.85), w)
		glow(Vector2(sp.x, (ys + ye) * 0.5), 60.0, Color(1.0, 0.5, 0.1, 0.25))
	_draw_crucible(sp)
	# Wartezeit-Balken
	if state == "play" and cur < molds.size() and _move_t <= 0.0:
		var f := clampf(_dwell / dwell_max, 0.0, 1.0)
		var bw := 160.0
		var bp := Vector2(sp.x - bw / 2.0, by + 40.0)
		stage.draw_rect(Rect2(bp, Vector2(bw, 8)), Color(0, 0, 0, 0.5))
		stage.draw_rect(Rect2(bp, Vector2(bw * f, 8)), Color(1.0, 0.75, 0.3) if f > 0.3 else Color("#e0605f"))

func _draw_mold(m: Dictionary, mx: float, by: float, active: bool) -> void:
	var prof: Array = m.prof
	var h: float = m.h
	var wall := 14.0
	# Sandkörper der Form
	var outer_w: float = 0.0
	for w in prof:
		outer_w = maxf(outer_w, w)
	outer_w += wall * 2.0
	var body := Rect2(mx - outer_w / 2.0, by - h - 8.0, outer_w, h + 8.0)
	stage.draw_rect(body, Color(0.42, 0.3, 0.2))
	stage.draw_rect(body, Color(0.2, 0.13, 0.08), false, 2.0)
	# Hohlraum
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for y in range(0, prof.size(), 3):
		var w: float = prof[y]
		left.append(Vector2(mx - w / 2.0, by - y))
		right.append(Vector2(mx + w / 2.0, by - y))
	var cav := left.duplicate()
	right.reverse()
	cav.append_array(right)
	stage.draw_colored_polygon(cav, Color(0.12, 0.08, 0.05))
	# Metall
	var lv := _level(m)
	if lv > 0.5:
		var mp := PackedVector2Array()
		var mr := PackedVector2Array()
		var y := 0
		while y < int(lv):
			var w: float = prof[y]
			mp.append(Vector2(mx - w / 2.0, by - y))
			mr.append(Vector2(mx + w / 2.0, by - y))
			y += 2
		var wt: float = prof[clampi(int(lv), 0, prof.size() - 1)]
		mp.append(Vector2(mx - wt / 2.0, by - lv))
		mr.append(Vector2(mx + wt / 2.0, by - lv))
		mr.reverse()
		mp.append_array(mr)
		var hot := Color(1.0, 0.62, 0.18) if not m.judged else Color(0.95, 0.5, 0.2).lerp(Color(0.5, 0.53, 0.6), 0.8)
		if mp.size() >= 3:
			stage.draw_colored_polygon(mp, hot)
		stage.draw_line(Vector2(mx - wt / 2.0, by - lv), Vector2(mx + wt / 2.0, by - lv), Color(1.0, 0.95, 0.7), 2.0)
	# Füllstrich (Kerben an beiden Seiten und gestrichelt innen)
	var ly: float = by - m.line
	var lw: float = prof[clampi(int(m.line), 0, prof.size() - 1)]
	var col := Color(0.95, 0.92, 0.85) if active else Color(0.95, 0.92, 0.85, 0.6)
	stage.draw_line(Vector2(mx - lw / 2.0 - 12.0, ly), Vector2(mx - lw / 2.0 + 4.0, ly), col, 3.0)
	stage.draw_line(Vector2(mx + lw / 2.0 - 4.0, ly), Vector2(mx + lw / 2.0 + 12.0, ly), col, 3.0)
	if tier < 3:
		stage.draw_dashed_line(Vector2(mx - lw / 2.0, ly), Vector2(mx + lw / 2.0, ly), Color(col, 0.35), 1.0, 5.0)
	if m.judged:
		var f := GrindBench.serif(true)
		var t := "✗" if m.over or m.score <= 0.0 else "%d%%" % roundi(m.score * 100.0)
		stage.draw_string_outline(f, Vector2(mx - 22, by + 58), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0.1, 0.05, 0.02, 0.9))
		stage.draw_string(f, Vector2(mx - 22, by + 58), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CREAM)

func _draw_crucible(sp: Vector2) -> void:
	if tex_crucible == null:
		return
	var w := 230.0
	var s := w / float(tex_crucible.get_width())
	var spout_local := Vector2(tex_crucible.get_width() * 0.47, -tex_crucible.get_height() * 0.27)  # Ausguss rechts oben (von der Bildmitte)
	var rot := tilt * 0.75
	stage.draw_set_transform(sp, rot, Vector2(s, s))
	stage.draw_texture(tex_crucible, -Vector2(tex_crucible.get_size()) / 2.0 - spout_local)
	stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	glow(sp + Vector2(-w * 0.45, -10), 120.0, Color(1.0, 0.55, 0.15, 0.18 + 0.2 * supply / maxf(1.0, supply_max)))

# ------------------------------------------------------------------ Test-Bot
var _bot_t := 0.0
func bot(_dt: float) -> void:
	if state != "play" or cur >= molds.size() or _move_t > 0.0:
		holding = false
		return
	var m: Dictionary = molds[cur]
	holding = _level(m) < m.line * 0.7
	if _level(m) > m.line * 0.98 and packets.is_empty():
		_advance()
