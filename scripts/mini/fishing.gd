class_name FishingGame
extends MiniGame
## Angeln am Dorfteich (ruhiges Spiel).
## Auswerfen (halten = weiter), warten, bis der Schwimmer richtig untertaucht (vorher knabbern die
## Fische nur), dann anschlagen und gemütlich einholen. Zieht der Fisch, kurz nachgeben, sonst
## schwimmt er ein Stück zurück. Verlieren kann man nur einen verpassten Biss – dann einfach neu.
## Manche Fische beißen nur morgens, abends oder nachts (echte Uhrzeit). Ab und zu hängt ein
## Rohstein am Haken.

const FISH := [
	{"id": "rotauge", "name": "Rotauge", "w": 30.0, "cm": [12, 28], "str": 0.2, "when": ""},
	{"id": "barsch", "name": "Barsch", "w": 24.0, "cm": [15, 38], "str": 0.35, "when": ""},
	{"id": "karpfen", "name": "Karpfen", "w": 12.0, "cm": [30, 75], "str": 0.55, "when": "", "far": true},
	{"id": "forelle", "name": "Forelle", "w": 14.0, "cm": [25, 50], "str": 0.5, "when": "morgen tag"},
	{"id": "hecht", "name": "Hecht", "w": 5.0, "cm": [50, 115], "str": 0.8, "when": "", "far": true},
	{"id": "wels", "name": "Wels", "w": 7.0, "cm": [80, 165], "str": 0.9, "when": "abend nacht"},
	{"id": "gold", "name": "Goldkarausche", "w": 1.5, "cm": [14, 30], "str": 0.4, "when": ""},
	{"id": "mond", "name": "Mondfisch", "w": 2.5, "cm": [30, 60], "str": 0.6, "when": "nacht"},
	{"id": "boot", "name": "Alter Stiefel", "w": 5.0, "cm": [0, 0], "str": 0.1, "when": ""},
	{"id": "stein", "name": "Rohstein", "w": 5.0, "cm": [0, 0], "str": 0.3, "when": ""},
]
const WHEN_TEXT := {"morgen": "morgens", "tag": "tagsüber", "abend": "abends", "nacht": "nachts"}
const DAY_TEXT := {"morgen": "Morgen – die Forellen sind hungrig.", "tag": "Tag – ruhiges Wasser.",
	"abend": "Abend – die Welse werden munter.", "nacht": "Nacht – im Mondlicht glitzert etwas im Teich."}

var phase := "ready"           # ready | charge | fly | wait | bite | reel | catch | back
var power := 0.0
var bob := Vector2.ZERO        # Schwimmer
var target := Vector2.ZERO     # wo er gelandet ist
var dist := 0.0                # Weite des Wurfs 0..1
var dip := 0.0                 # wie tief der Schwimmer gerade eintaucht (Anzeige)
var _t := 0.0                  # Zeit in der aktuellen Phase
var _wait := 0.0
var _nibbles: Array = []
var fish: Dictionary = {}
var left := 1.0                # Rest-Entfernung beim Einholen
var tension := 0.0
var _pulling := false
var _pull_t := 0.0
var _holding := false
var _slack := 0.0
var _caught_today := 0
var _ripples: Array = []
var _rng := RandomNumberGenerator.new()
var _lbl_day: Label
var _lbl_hint: Label
var _lbl_count: Label
var hour_override := -1        # für Tests

const SHORE := Vector2(700, 600)
const TIP_REST := Vector2(760, 320)
const BUTT := Vector2(1000, 740)

func _init() -> void:
	super()
	game_id = "angeln"
	title = "Angeln am Teich"
	bg_path = "res://assets/bg/pond.jpg"
	cozy = true

func _build() -> void:
	hud_label(Vector2(24, 18), 26).text = title
	_lbl_day = hud_label(Vector2(24, 58), 16)
	_lbl_count = hud_label(Vector2(24, 84), 16)
	_lbl_hint = hud_label(Vector2(24, 670), 20)
	var book := GrindBench.plaque("Fischbuch", 18)
	book.position = Vector2(24, 118)
	book.pressed.connect(_show_book)
	hud.add_child(book)

func _begin() -> void:
	_rng.randomize()
	Sfx.loop("pond_loop", -10.0)
	_to_ready()

func _on_stop() -> void:
	Sfx.stop_loop("pond_loop")
	Sfx.stop_loop("reel_loop")

func daytime() -> String:
	var h: int = hour_override if hour_override >= 0 else int(Time.get_time_dict_from_system().hour)
	if h >= 5 and h < 10:
		return "morgen"
	if h >= 10 and h < 17:
		return "tag"
	if h >= 17 and h < 21:
		return "abend"
	return "nacht"

# ------------------------------------------------------------------ Phasen
func _to_ready() -> void:
	phase = "ready"
	_t = 0.0
	power = 0.0
	dip = 0.0
	tension = 0.0
	Sfx.stop_loop("reel_loop")
	_lbl_hint.text = "Maus (oder Leertaste) halten und loslassen zum Auswerfen – länger halten = weiter."
	_lbl_day.text = DAY_TEXT[daytime()]
	_lbl_count.text = "Heute gefangen: %d" % _caught_today

func _press(down: bool) -> void:
	_holding = down
	match phase:
		"ready":
			if down:
				phase = "charge"
				power = 0.0
		"charge":
			if not down:
				_cast()
		"wait":
			if down:
				# zu früh angeschlagen: Fisch erschrickt, es dauert etwas länger
				_wait = _t + _rng.randf_range(3.0, 6.0)
				_plan_nibbles()
				_lbl_hint.text = "Zu früh – da hat nur einer geknabbert. Warte, bis der Schwimmer ganz untertaucht."
				Sfx.play("plop", 0.7, -10.0)
		"bite":
			if down:
				_hook()
		"catch":
			if down:
				_clear_overlay()
				_to_ready()

func _cast() -> void:
	phase = "fly"
	_t = 0.0
	dist = power
	target = Vector2(clampf(760.0 - dist * 220.0 + _rng.randf_range(-130, 130), 380, 1080), lerpf(585.0, 300.0, dist))
	Sfx.play("whoosh", 0.9 + dist * 0.3, -4.0)
	_lbl_hint.text = ""

func _plan_nibbles() -> void:
	_nibbles.clear()
	for i in _rng.randi_range(0, 3):
		_nibbles.append(_rng.randf_range(_t + 1.0, _wait - 0.6))
	_nibbles.sort()

func _land() -> void:
	phase = "wait"
	_t = 0.0
	bob = target
	_wait = _rng.randf_range(3.5, 11.0)
	_plan_nibbles()
	_ripple(bob, 1.0)
	Sfx.play("plop", 1.0, -4.0)
	_lbl_hint.text = "Warten … Wenn der Schwimmer ganz untertaucht: anschlagen!"

func _bite() -> void:
	phase = "bite"
	_t = 0.0
	fish = _pick_fish()
	_ripple(bob, 1.6)
	Sfx.play("splash", 1.0, -2.0)
	popup("!", bob + Vector2(-8, -70), Color("#fff3c4"), 54)
	_lbl_hint.text = "Jetzt! Klicken oder Leertaste!"

func _hook() -> void:
	phase = "reel"
	_t = 0.0
	left = 1.0
	tension = 0.0
	_pulling = false
	_pull_t = _rng.randf_range(0.6, 1.6)
	Sfx.play("snap", 1.6, -12.0)
	shake(0.2)
	_lbl_hint.text = "Angebissen! Halten zum Einholen. Wenn er zieht: kurz loslassen."

func _pick_fish() -> Dictionary:
	var now := daytime()
	var pool := []
	var total := 0.0
	for f in FISH:
		if f.when != "" and not (now in f.when.split(" ")):
			continue
		var w: float = f.w
		if f.get("far", false):
			w *= 0.5 + dist * 1.5
		if f.id == "forelle" and now == "morgen":
			w *= 2.0
		pool.append([f, w])
		total += w
	var x := _rng.randf() * total
	for p in pool:
		x -= p[1]
		if x <= 0.0:
			return p[0]
	return FISH[0]

func _land_fish() -> void:
	phase = "catch"
	_lbl_hint.text = ""
	_t = 0.0
	Sfx.stop_loop("reel_loop")
	Sfx.play("splash", 1.3, -6.0)
	var cm := 0
	if fish.cm[1] > 0:
		cm = roundi(lerpf(fish.cm[0], fish.cm[1], pow(_rng.randf(), 1.6)))
	var book: Dictionary = Game.s.get("fishbook", {})
	var e: Dictionary = book.get(fish.id, {"n": 0, "best": 0})
	var is_new := int(e.n) == 0
	var prev_best := int(e.best)
	var record := not is_new and cm > int(e.best)
	e.n = int(e.n) + 1
	e.best = maxi(int(e.best), cm)
	book[fish.id] = e
	Game.s.fishbook = book
	if fish.id != "boot":
		_caught_today += 1
	var v := _sheet(520)
	var pic := CenterContainer.new()
	pic.custom_minimum_size = Vector2(0, 190)
	if fish.id == "stein":
		var t: String = Data.GEM_TYPES.keys().pick_random()
		var st := Game.add_stone(t, _rng.randi_range(1, Game.tier()))
		pic.add_child(GemIcon.make(st, 150.0, true))
		v.add_child(pic)
		v.add_child(GrindBench.ink_label("Ein Rohstein am Haken!", 30, INK, true))
		v.add_child(UI.label("Ein %s – er liegt jetzt in der Schleiferei." % Data.GEM_TYPES[t].name, 17, INK, true))
		Sfx.play("perfect", 1.0, -6.0)
	else:
		var tr := UI.tex_rect(Data.tex("fish_" + fish.id if fish.id != "boot" else "obj_boot"), Vector2(340, 180))
		tr.modulate = _fish_tint(fish.id)
		pic.add_child(tr)
		v.add_child(pic)
		v.add_child(GrindBench.ink_label(fish.name, 34, INK, true))
		if cm > 0:
			v.add_child(UI.label("%d cm" % cm, 22, INK, true))
		else:
			v.add_child(UI.label("Na ja. Wenigstens ist der Teich jetzt sauberer.", 16, UI.SOFT, true))
		if is_new:
			v.add_child(GrindBench.ink_label("Neu im Fischbuch!", 20, Color("#a46a10"), true))
			Sfx.play("perfect", 1.0, -6.0)
		elif record:
			v.add_child(GrindBench.ink_label("Größter bisher! (vorher %d cm)" % prev_best, 20, Color("#a46a10"), true))
			Sfx.play("good", 1.1, -6.0)
		else:
			Sfx.play("good", 0.9, -8.0)
	v.add_child(UI.button("Weiter  (Leertaste)", _continue, "good", 18))
	Game.save()

func _continue() -> void:
	_clear_overlay()
	_to_ready()

func _fish_tint(id: String) -> Color:
	return Color(1.25, 1.0, 0.45) if id == "gold" else Color.WHITE

# ------------------------------------------------------------------ Eingabe
func _pointer(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_press(ev.pressed)

func _key(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo and ev.keycode == KEY_SPACE:
		_press(ev.pressed)

# ------------------------------------------------------------------ Ablauf je Frame
func _tick(dt: float) -> void:
	_t += dt
	for r in _ripples:
		r.t += dt
	_ripples = _ripples.filter(func(r): return r.t < 2.0)
	match phase:
		"charge":
			power = minf(1.0, power + dt / 1.4)
		"fly":
			var k := minf(1.0, _t / 0.65)
			bob = TIP_REST.lerp(target, k) + Vector2(0, -sin(k * PI) * 160.0)
			if k >= 1.0:
				_land()
		"wait":
			dip = move_toward(dip, 0.0, dt * 2.0)
			if not _nibbles.is_empty() and _t >= _nibbles[0]:
				_nibbles.pop_front()
				dip = 0.35
				_ripple(bob, 0.5)
				Sfx.play("plop", 1.7, -16.0)
			if _t >= _wait:
				_bite()
		"bite":
			dip = 1.0
			if fmod(_t, 0.45) < dt:
				_ripple(bob, 0.8)
			if _t > 1.5:
				_lbl_hint.text = "Weggeschwommen … macht nichts, einfach nochmal auswerfen."
				phase = "back"
				_t = 0.0
		"back":
			dip = 0.0
			bob = bob.lerp(SHORE, minf(1.0, dt * 4.0))
			if _t > 0.9:
				var h := _lbl_hint.text
				_to_ready()
				_lbl_hint.text = h
		"reel":
			_tick_reel(dt)

func _tick_reel(dt: float) -> void:
	var strg: float = fish.str
	_pull_t -= dt
	if _pull_t <= 0.0:
		_pulling = not _pulling
		_pull_t = _rng.randf_range(0.7, 1.4 + strg) if _pulling else _rng.randf_range(1.0, 2.6 - strg)
		if _pulling:
			_ripple(bob, 0.9)
			Sfx.play("splash", 1.5, -14.0)
	_slack = maxf(0.0, _slack - dt)
	if _holding and _slack <= 0.0:
		Sfx.loop("reel_loop", -8.0, 0.8 if _pulling else 1.0)
		left -= dt * (0.05 if _pulling else 0.2 - strg * 0.06)
		if _pulling:
			tension += dt * (0.45 + strg * 0.7)
	else:
		Sfx.stop_loop("reel_loop")
		if _pulling:
			left = minf(1.0, left + dt * 0.03 * strg)
	if not (_holding and _pulling):
		tension = maxf(0.0, tension - dt * 0.7)
	if tension >= 1.0:
		# zu fest gezogen: die Leine gibt nach, der Fisch schwimmt ein Stück zurück
		tension = 0.35
		left = minf(1.0, left + 0.15)
		_slack = 0.8
		Sfx.play("splash", 1.2, -8.0)
		popup("Nachgeben!", bob + Vector2(-60, -60), Color("#ffd6a0"), 26)
		shake(0.15)
	dip = 0.5 + (0.3 * sin(_t * 18.0) if _pulling else 0.0)
	var wob := Vector2(sin(_t * 2.3) * 40.0 + (sin(_t * 11.0) * 18.0 if _pulling else 0.0), 0)
	bob = SHORE.lerp(target, left) + wob * left
	if fmod(_t, 0.6) < dt:
		_ripple(bob, 0.4)
	if left <= 0.02:
		_land_fish()

func _ripple(p: Vector2, s: float) -> void:
	_ripples.append({"pos": p, "t": 0.0, "s": s})

# ------------------------------------------------------------------ Fischbuch
func _show_book() -> void:
	var v := _sheet(700)
	v.add_child(GrindBench.ink_label("Fischbuch", 30, INK, true))
	var book: Dictionary = Game.s.get("fishbook", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	var have := 0
	for f in FISH:
		var e: Dictionary = book.get(f.id, {})
		var known := int(e.get("n", 0)) > 0
		if known:
			have += 1
		var row := UI.hbox(8)
		var tex := Data.tex("obj_boot" if f.id == "boot" else ("ore_stein" if f.id == "stein" else "fish_" + f.id))
		var tr := UI.tex_rect(tex, Vector2(92, 46))
		tr.modulate = _fish_tint(f.id) if known else Color(0.1, 0.07, 0.05, 0.55)
		row.add_child(tr)
		var info := UI.vbox(0)
		info.add_child(UI.label(f.name if known else "???", 16, INK))
		var sub := ""
		if known:
			sub = "%d× gefangen" % int(e.n)
			if int(e.get("best", 0)) > 0:
				sub += " · größter %d cm" % int(e.best)
		else:
			var parts := []
			for w in String(f.when).split(" ", false):
				parts.append(WHEN_TEXT[w])
			sub = ("beißt nur " + " und ".join(parts)) if not parts.is_empty() else ("weit draußen" if f.get("far", false) else "noch nicht gefangen")
		info.add_child(UI.label(sub, 12, UI.SOFT))
		row.add_child(info)
		grid.add_child(row)
	v.add_child(grid)
	v.add_child(UI.label("Gefangen: %d von %d" % [have, FISH.size()], 15, INK, true))
	v.add_child(UI.button("Zurück zum Teich", _clear_overlay, "good", 18))

# ------------------------------------------------------------------ Zeichnen
func _tip() -> Vector2:
	var tip := TIP_REST
	if phase == "charge":
		tip = TIP_REST.lerp(Vector2(1120, 300), power * 0.6)
	elif phase == "reel":
		tip += Vector2(-20, 40) * (0.4 + (0.6 if _pulling else 0.0)) + Vector2(0, tension * 50.0)
	elif phase == "bite":
		tip += Vector2(0, 18)
	return tip

func _draw_stage() -> void:
	var c := stage
	var night := daytime() == "nacht"
	if night:
		c.draw_rect(Rect2(Vector2.ZERO, stage.size), Color(0.03, 0.06, 0.2, 0.6))
	elif daytime() == "abend":
		c.draw_rect(Rect2(Vector2.ZERO, stage.size), Color(0.5, 0.22, 0.05, 0.1))
	for r in _ripples:
		var k: float = r.t / 2.0
		c.draw_arc(r.pos, 6.0 + k * 60.0 * r.s, 0, TAU, 40, Color(1, 1, 1, 0.55 * (1.0 - k)), 2.0, true)
	var tip := _tip()
	# Fischschatten beim Einholen
	if phase == "reel":
		var sh := bob + Vector2(sin(_t * 3.0) * 20.0, 26)
		c.draw_set_transform(sh, 0.0, Vector2(1.0 + fish.str * 0.8, 0.35))
		c.draw_circle(Vector2.ZERO, 34, Color(0.05, 0.08, 0.1, 0.35))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Schnur
	if phase in ["fly", "wait", "bite", "reel", "back"]:
		var taut := 1.0 if phase in ["reel", "bite"] else 0.0
		var mid := (tip + bob) / 2.0 + Vector2(0, lerpf(60.0, 8.0, taut))
		var pts := PackedVector2Array()
		for i in 17:
			var u := i / 16.0
			pts.append(tip.lerp(mid, u).lerp(mid.lerp(bob, u), u))
		c.draw_polyline(pts, Color(1, 1, 1, 0.6) if tension < 0.7 else Color(1, 0.6, 0.5, 0.8), 1.5, true)
	# Schwimmer
	if phase in ["fly", "wait", "bite", "reel", "back"]:
		var under := clampf(dip, 0.0, 1.0)
		var bp := bob + Vector2(0, under * 10.0 + (sin(play_t * 2.2) * 2.0 if phase == "wait" else 0.0))
		if phase == "fly":
			bp = bob
		var vis := 1.0 - under * 0.85
		c.draw_circle(bp + Vector2(0, 4), 9, Color(0.1, 0.2, 0.25, 0.25))
		if vis > 0.05:
			c.draw_rect(Rect2(bp + Vector2(-1.5, -26 * vis), Vector2(3, 18 * vis)), Color("#3a2817"))
			c.draw_circle(bp + Vector2(0, -6 * vis), 9 * maxf(vis, 0.4), Color("#e8443a"))
			c.draw_rect(Rect2(bp + Vector2(-9, -2), Vector2(18, 4)), Color("#f8f1e4"))
	# Rute
	var seg := 10
	var ctrl := (BUTT + tip) / 2.0 + Vector2(30, 30) * (1.0 + (tension if phase == "reel" else 0.0))
	var prev := BUTT
	for i in range(1, seg + 1):
		var u := float(i) / seg
		var p := BUTT.lerp(ctrl, u).lerp(ctrl.lerp(tip, u), u)
		c.draw_line(prev, p, Color("#5a3a1e").lerp(Color("#8a6a3e"), u), lerpf(14.0, 3.5, u), true)
		prev = p
	var reel_p := BUTT.lerp(tip, 0.12)
	c.draw_circle(reel_p, 16, Color("#2d2a26"))
	c.draw_circle(reel_p, 11, Color("#8d8a80"))
	var ang := -play_t * (14.0 if (phase == "reel" and _holding) else 0.0)
	c.draw_line(reel_p, reel_p + Vector2(cos(ang), sin(ang)) * 14.0, Color("#2d2a26"), 3.0)
	# Wurfkraft
	if phase == "charge":
		var r := Rect2(880, 560, 220, 16)
		c.draw_rect(r.grow(3), Color(0.1, 0.06, 0.03, 0.7))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x * power, r.size.y)), Color("#e3c27a"))
		c.draw_string(UI.font_head(), r.position + Vector2(0, -8), "Weite", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CREAM)
	# Spannung
	if phase == "reel":
		var r2 := Rect2(880, 560, 220, 16)
		c.draw_rect(r2.grow(3), Color(0.1, 0.06, 0.03, 0.7))
		c.draw_rect(Rect2(r2.position, Vector2(r2.size.x * tension, r2.size.y)), Color("#7fbf7a").lerp(Color("#e0573e"), tension))
		c.draw_string(UI.font_head(), r2.position + Vector2(0, -8), "Spannung" + ("  – er zieht!" if _pulling else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CREAM)
		var r3 := Rect2(880, 600, 220, 8)
		c.draw_rect(r3, Color(0.1, 0.06, 0.03, 0.6))
		c.draw_rect(Rect2(r3.position, Vector2(r3.size.x * (1.0 - left), r3.size.y)), Color("#9cc8e0"))

# ------------------------------------------------------------------ Test-Bot
func bot(_dt: float) -> void:
	match phase:
		"ready":
			_press(true)
		"charge":
			if power > 0.6:
				_press(false)
		"bite":
			if _t > 0.3:
				_press(true)
				_press(false)
		"reel":
			_press(tension < 0.6 or not _pulling)
		"catch":
			if _t > 1.2:
				_press(true)
				_press(false)
