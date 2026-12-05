class_name MiniGame
extends Control
## Grundgerüst für die schnellen Werkstatt-Minispiele.
## Ablauf: Anleitung mit Stufenwahl -> kurzer Countdown -> Spiel -> Ergebnis-Zettel
## (Seltenheit, Bestwert, Verlauf der letzten Versuche) -> sofort nochmal mit R oder Enter.
##
## Unterklassen setzen game_id/title/bg_path in _init() und überschreiben:
##   _build()        einmal: Spielfläche aufbauen (Kinder von stage)
##   _begin()        vor jedem Durchgang: alles zurücksetzen
##   _tick(dt)       jedes Frame während state == "play"
##   _key(ev)        Tasten während des Spiels
##   _pointer(ev)    Maus/Touch auf der Spielfläche während des Spiels
##   _draw_stage()   Zeichnen auf stage (wird jedes Frame neu angestoßen)
##   _result_extra(box)  optional: eigene Knöpfe/Zeilen auf dem Ergebnis-Zettel
## und rufen am Ende finish(score 0..1, ["Zeile", ...]).

signal done(score: float, tier: int)
signal closed

var game_id := ""
var title := ""
var bg_path := "res://assets/bg/forge.jpg"
var use_countdown := true
var cozy := false            # ruhiges Spiel: keine Stufen, kein Countdown, keine Wertung, direkt los
var tier := 1
var state := "intro"        # intro | count | play | result
var play_t := 0.0           # Sekunden seit dem Start des Durchgangs
var last_score := 0.0

var stage: Control
var hud: Control             # Anzeigen während des Spiels (Unterklassen hängen hier Labels an)
var _overlay: Control
var _count_t := 0.0
var _count_lbl: Label
var _shake := Juice.Shake.new()

const INK := Color("#3a2817")
const CREAM := Color("#f3e3c3")

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := TextureRect.new()
	if ResourceLoader.exists(bg_path):
		bg.texture = load(bg_path)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.04, 0.03, 0.2 if cozy else 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	stage = Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.draw.connect(_draw_stage)
	stage.gui_input.connect(_on_stage_input)
	add_child(stage)
	var vig := ColorRect.new()
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://shaders/vignette.gdshader")
	vig.material = vm
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	var back := GrindBench.plaque("✕ Zurück", 18)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	back.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	back.offset_right = -16
	back.offset_left = -16
	back.offset_top = 12
	back.pressed.connect(_on_back)
	hud.add_child(back)
	_count_lbl = GrindBench.ink_label("", 120, CREAM, true)
	_count_lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
	_count_lbl.add_theme_constant_override("outline_size", 14)
	_count_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_count_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_count_lbl.grow_vertical = Control.GROW_DIRECTION_BOTH
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(_count_lbl)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_build()
	tier = clampi(int(Game.s.get("mini_tier", {}).get(game_id, 1)), 1, 3)
	if cozy:
		use_countdown = false
		start()
	else:
		show_intro()

# ------------------------------------------------------------------ für Unterklassen
func _build() -> void: pass
func _begin() -> void: pass
func _tick(_dt: float) -> void: pass
func _key(_ev: InputEvent) -> void: pass
func _pointer(_ev: InputEvent) -> void: pass
func _draw_stage() -> void: pass
func _result_extra(_box: VBoxContainer) -> void: pass
func _on_stop() -> void: pass          # Spiel wird abgebrochen oder ist vorbei (Loops stoppen usw.)

## Kurze Beschreibung für die Anleitung: [Text, Steuerung, "Was man übt"]
func info() -> Array:
	return ["", "", ""]

## Namen der drei Stufen (Standard: Leicht/Mittel/Schwer).
func tier_names() -> Array:
	return ["", "Leicht", "Mittel", "Schwer"]

func tier_note(_t: int) -> String:
	return ""

func shake(amount: float) -> void:
	_shake.add(amount)

func tier_name() -> String:
	return tier_names()[tier]

# ------------------------------------------------------------------ Ablauf
func start() -> void:
	_clear_overlay()
	var mt: Dictionary = Game.s.get("mini_tier", {})
	mt[game_id] = tier
	Game.s.mini_tier = mt
	play_t = 0.0
	_begin()
	if use_countdown:
		state = "count"
		_count_t = 1.5
	else:
		state = "play"
	stage.queue_redraw()

## Durchgang beenden: score 0..1, lines = Details für den Zettel.
func finish(score: float, lines: Array) -> void:
	if state != "play":
		return
	state = "result"
	_on_stop()
	last_score = clampf(score, 0.0, 1.0)
	var best_before := Game.mini_best(game_id, tier)
	Game.mini_record(game_id, tier, last_score)
	done.emit(last_score, tier)
	_show_result(lines, best_before)

func _process(dt: float) -> void:
	var off := _shake.update(dt)
	stage.position = off
	match state:
		"count":
			_count_t -= dt
			var n := ceili(_count_t / 0.5)
			_count_lbl.text = str(n) if n > 0 else ""
			if _count_t <= 0.0:
				state = "play"
				_count_lbl.text = "Los!"
				Sfx.play("good", 1.2, -6.0)
				var tw := _count_lbl.create_tween()
				tw.tween_interval(0.35)
				tw.tween_callback(func(): if _count_lbl.text == "Los!": _count_lbl.text = "")
		"play":
			play_t += dt
			_tick(dt)
	stage.queue_redraw()

func _on_stage_input(ev: InputEvent) -> void:
	if state == "play":
		_pointer(ev)

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		if state == "play":
			_key(ev)
		return
	var k: int = ev.keycode
	if k == KEY_ESCAPE:
		_on_back()
		get_viewport().set_input_as_handled()
		return
	match state:
		"play":
			_key(ev)
		"result":
			if k in [KEY_R, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				get_viewport().set_input_as_handled()
				start()
		"intro":
			if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				get_viewport().set_input_as_handled()
				start()
			elif k in [KEY_1, KEY_2, KEY_3]:
				tier = k - KEY_0
				show_intro()

func _on_back() -> void:
	if cozy:
		_on_stop()
		Game.save()
		closed.emit()
		return
	if state == "play" or state == "count" or state == "result":
		_on_stop()
		_count_lbl.text = ""
		state = "intro"
		show_intro()
	else:
		_on_stop()
		closed.emit()

# ------------------------------------------------------------------ Zettel (Anleitung / Ergebnis)
func _clear_overlay() -> void:
	for c in _overlay.get_children():
		c.queue_free()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _sheet(width: float) -> VBoxContainer:
	_clear_overlay()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.parchment_box(70.0, 40))
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var v := UI.vbox(8)
	panel.add_child(v)
	panel.modulate.a = 0.0
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.15)
	return v

func show_intro() -> void:
	var v := _sheet(700)
	v.add_child(GrindBench.ink_label(title, 34, INK, true))
	var inf := info()
	var d := UI.label(inf[0], 16, INK, true)
	v.add_child(d)
	v.add_child(UI.label("Steuerung: " + inf[1], 14, UI.SOFT, true))
	v.add_child(UI.label("Übt: " + inf[2], 14, UI.SOFT, true))
	var rule := ColorRect.new()
	rule.color = Color(INK, 0.25)
	rule.custom_minimum_size.y = 1
	v.add_child(rule)
	var row := UI.hbox(8)
	for t in [1, 2, 3]:
		var best := Game.mini_best(game_id, t)
		var txt := "%s\n%s" % [tier_names()[t], ("Bestwert %d%%" % roundi(best * 100.0)) if best >= 0.0 else "noch nie"]
		var b := UI.button(txt, _pick_tier.bind(t), "good" if t == tier else "alt", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	v.add_child(row)
	var note := tier_note(tier)
	if note != "":
		v.add_child(UI.label(note, 14, UI.SOFT, true))
	var hist := Game.mini_hist(game_id, tier)
	if not hist.is_empty():
		v.add_child(_trend_label(hist))
	var go := UI.button("Start  (Enter)", start, "good", 20)
	v.add_child(go)

func _pick_tier(t: int) -> void:
	tier = t
	show_intro()

func _trend_label(hist: Array) -> Label:
	var parts := []
	for x in hist:
		parts.append(str(roundi(float(x) * 100.0)))
	return UI.label("Letzte Versuche: " + " · ".join(parts), 13, UI.SOFT, true)

func _show_result(lines: Array, best_before: float) -> void:
	var v := _sheet(560)
	var ri := Data.rarity_of(last_score)
	var rar: Dictionary = Data.RARITIES[ri]
	v.add_child(GrindBench.ink_label("%s · %s" % [title, tier_name()], 18, UI.SOFT, false, true))
	var big := GrindBench.ink_label("%d%%  %s" % [roundi(last_score * 100.0), rar.name], 40, INK.lerp(rar.color, 0.7), true)
	v.add_child(big)
	big.pivot_offset = Vector2(120, 25)
	Juice.pulse(big, 1.15)
	if best_before < 0.0 or last_score > best_before + 0.0001:
		var nb := GrindBench.ink_label("Neuer Bestwert!" + ("" if best_before < 0.0 else "  (vorher %d%%)" % roundi(best_before * 100.0)), 20, Color("#a46a10"), true)
		v.add_child(nb)
		Sfx.play("perfect", 1.0, -4.0)
	else:
		v.add_child(UI.label("Bestwert: %d%%" % roundi(best_before * 100.0), 15, UI.SOFT))
		Sfx.play("good" if ri >= 2 else "stamp", 1.0, -4.0)
	for l in lines:
		v.add_child(UI.label(str(l), 15, INK, true))
	v.add_child(_trend_label(Game.mini_hist(game_id, tier)))
	_result_extra(v)
	var row := UI.hbox(8)
	var again := UI.button("Nochmal  (R)", start, "good", 18)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(again)
	var other := UI.button("Stufe wählen", show_intro, "alt", 16)
	row.add_child(other)
	v.add_child(row)

# ------------------------------------------------------------------ Zeichen-Helfer
## Beschrifteter Wert oben links (Punkte, Treffer ...). Gibt das Label zurück.
func hud_label(pos: Vector2, size: int = 22) -> Label:
	var l := GrindBench.ink_label("", size, CREAM, true)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.position = pos
	hud.add_child(l)
	return l

func popup(text: String, pos: Vector2, col: Color, size: int = 28) -> void:
	Juice.popup(stage, text, pos, col, size, 50.0, 0.7)

func draw_tex(tex: Texture2D, center: Vector2, width: float, rot: float = 0.0, mod: Color = Color.WHITE) -> void:
	if tex == null:
		return
	var s := width / float(tex.get_width())
	stage.draw_set_transform(center, rot, Vector2(s, s))
	stage.draw_texture(tex, -Vector2(tex.get_size()) / 2.0, mod)
	stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func glow(pos: Vector2, radius: float, col: Color) -> void:
	stage.draw_texture_rect(UI.radial_tex(), Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, col)
