class_name DialogBox
extends Control
## Dialogfenster im Stil von Animal Crossing.
## - Sprechblase unten, Text erscheint Buchstabe für Buchstabe, jede Silbe mit Plapper-Stimme.
## - Links steht die Spielerin, rechts die andere Figur, beide in ganzer Größe und einander
##   zugewandt. Wer spricht, ist hell und wackelt beim Reden; die andere Figur wird dunkler und kleiner.
## - Namensschild in der Farbe der Figur, Pfeil ▼ wenn die Zeile fertig ist.
## - Stimmungen (happy, laugh, surprised, angry, sad, think, shy): Symbol am Porträt,
##   eigene Bewegung, Stimme höher/tiefer und schneller/langsamer.
## - Antwortmöglichkeiten, Geschenke, Sprünge im Gespräch (siehe dialogs.gd).
##
## Bedienung: E / Leertaste / Enter / Klick = weiter (während der Text läuft: sofort ganz zeigen).
## Antworten: Pfeiltasten oder W/S, dann bestätigen – oder anklicken.

signal finished
signal line_started(who: String)
signal letter(who: String)

const PORTRAIT := 260.0      # Platz für eine Figur neben der Blase
const BUBBLE_H := 178.0
const BUBBLE_MAX_W := 660.0
const FONT_SIZE := 25
const PAUSE := 0.32          # Länge von "|" im Text (Sekunden)
const FILL := Color("#fcf5e1")
## Stimmung: [Symbol, Farbe, Tonhöhe, Tempo]
const MOODS := {
	"happy": ["♪", Color("#e2a21c"), 1.06, 1.05],
	"laugh": ["♪", Color("#e2a21c"), 1.1, 1.1],
	"surprised": ["!", Color("#e0483a"), 1.15, 1.2],
	"angry": ["!!", Color("#cc2e28"), 0.93, 1.25],
	"sad": ["…", Color("#5a7fb0"), 0.88, 0.75],
	"think": ["?", Color("#5f8a42"), 0.96, 0.85],
	"shy": ["♥", Color("#e06a8a"), 1.04, 0.9],
}

## Wird für Schritte wie {"give": ...} aufgerufen. Gibt einen Hinweistext zurück ("" = nichts anzeigen).
var on_step: Callable
## Platzhalter im Text, z. B. {"player": "Kiesel"} ersetzt {player}.
var vars := {}

var _conv: Dictionary = {}
var _seq: Array = []
var _i := 0
var _who := ""
var _right := ""
var _mood := ""
var _state := "intro"        # intro, typing, wait, choice, banner, outro
var _plain := ""
var _pauses := {}
var _shown := 0
var _total := 0
var _acc := 0.0
var _delay := 0.0
var _cps := 30.0
var _since_letter := 9.0
var _block := 0.0

var _voice: DialogVoice
var _shade: TextureRect
var _bubble: Bubble
var _rich: RichTextLabel
var _tag: PanelContainer
var _tag_label: Label
var _tag_side := "left"
var _left: Portrait
var _right_p: Portrait
var _choices: VBoxContainer
var _choice_btns: Array = []
var _choice_targets: Array = []
var _choice_sel := 0
var _banner: PanelContainer

## conv = Gespräch aus dialogs.gd ({"start": [...], "zweig": [...]}), partner = Figur rechts.
func setup(conv: Dictionary, partner: String, placeholders: Dictionary = {}) -> void:
	_conv = conv
	_right = partner
	vars = placeholders

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_voice = DialogVoice.new()
	add_child(_voice)

	# Unten leicht abdunkeln, damit die Blase vor der Welt steht
	_shade = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.06, 0.04, 0.02, 0.0))
	g.set_color(1, Color(0.06, 0.04, 0.02, 0.42))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	_shade.texture = gt
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)

	_left = Portrait.new()
	_left.side = -1.0
	_left.set_id(DialogCast.PLAYER)
	add_child(_left)
	_right_p = Portrait.new()
	_right_p.side = 1.0
	_right_p.set_id(_right)
	add_child(_right_p)

	_bubble = Bubble.new()
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bubble)
	_rich = RichTextLabel.new()
	_rich.bbcode_enabled = true
	_rich.scroll_active = false
	_rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rich.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING   # Wörter springen nicht in die nächste Zeile
	_rich.add_theme_font_override("normal_font", UI.font_body())
	_rich.add_theme_font_override("bold_font", UI.font_head())
	_rich.add_theme_font_override("italics_font", UI.font_italic())
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		_rich.add_theme_font_size_override(k, FONT_SIZE)
	_rich.add_theme_color_override("default_color", UI.INK)
	_rich.add_theme_constant_override("line_separation", 4)
	_rich.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rich.offset_left = 40
	_rich.offset_top = 30
	_rich.offset_right = -52
	_rich.offset_bottom = -20
	_bubble.add_child(_rich)

	_tag = PanelContainer.new()
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_label = Label.new()
	_tag_label.add_theme_font_override("font", UI.font_head())
	_tag_label.add_theme_font_size_override("font_size", 23)
	_tag_label.add_theme_color_override("font_color", Color("#fffaf0"))
	_tag_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.25))
	_tag_label.add_theme_constant_override("outline_size", 4)
	_tag.add_child(_tag_label)
	add_child(_tag)

	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	add_child(_choices)

	resized.connect(_layout)
	_layout()
	_intro()

func _layout() -> void:
	var vs := size
	var bw := clampf(vs.x - 2.0 * PORTRAIT - 80.0, 480.0, BUBBLE_MAX_W)
	var bx := (vs.x - bw) / 2.0
	var by := vs.y - BUBBLE_H - 24.0
	_bubble.position = Vector2(bx, by)
	_bubble.size = Vector2(bw, BUBBLE_H)
	_bubble.pivot_offset = _bubble.size / 2.0
	# Füße unten, jede Figur mittig im freien Platz neben der Blase
	_left.base_pos = Vector2(maxf(bx * 0.5 + 10.0, 150.0), vs.y - 16.0)
	_right_p.base_pos = Vector2(minf(vs.x - bx * 0.5 - 10.0, vs.x - 150.0), vs.y - 16.0)
	_shade.position = Vector2(0, vs.y * 0.45)
	_shade.size = Vector2(vs.x, vs.y * 0.55)
	_place_tag()
	_place_choices()

func _place_tag() -> void:
	_tag.size = _tag.get_combined_minimum_size()
	_tag.pivot_offset = _tag.size / 2.0
	var b := _bubble.position
	if _tag_side == "left":
		_tag.position = Vector2(b.x + 34.0, b.y - _tag.size.y * 0.55)
		_tag.rotation = -0.06
	else:
		_tag.position = Vector2(b.x + _bubble.size.x - _tag.size.x - 34.0, b.y - _tag.size.y * 0.55)
		_tag.rotation = 0.06

func _place_choices() -> void:
	_choices.size = _choices.get_combined_minimum_size()
	var b := _bubble.position
	_choices.position = Vector2(b.x + _bubble.size.x - _choices.size.x - 60.0, b.y - _choices.size.y - 26.0)

# ------------------------------------------------------------- Ablauf
func _intro() -> void:
	_state = "intro"
	_bubble.scale = Vector2(0.3, 0.3)
	_bubble.modulate.a = 0.0
	_tag.modulate.a = 0.0
	_shade.modulate.a = 0.0
	_left.enter = 0.0
	_right_p.enter = 0.0
	Sfx.play("plop", 1.25, -4.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_shade, "modulate:a", 1.0, 0.3)
	tw.tween_property(_bubble, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bubble, "modulate:a", 1.0, 0.15)
	tw.tween_property(_right_p, "enter", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_left, "enter", 1.0, 0.4).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func():
		_tag.modulate.a = 1.0
		_seq = _conv.get("start", [])
		_i = 0
		_next())

func _outro() -> void:
	if _state == "outro":
		return
	_state = "outro"
	_left.talking = false
	_right_p.talking = false
	Sfx.play("whoosh", 1.4, -12.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bubble, "scale", Vector2(0.7, 0.7), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_bubble, "modulate:a", 0.0, 0.18)
	tw.tween_property(_tag, "modulate:a", 0.0, 0.12)
	tw.tween_property(_choices, "modulate:a", 0.0, 0.12)
	tw.tween_property(_left, "enter", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_right_p, "enter", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_shade, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(func():
		finished.emit()
		queue_free())

## Nächster Schritt des Gesprächs.
func _next() -> void:
	while true:
		if _i >= _seq.size():
			_outro()
			return
		var st = _seq[_i]
		_i += 1
		if st is Array:
			_say(st[0], st[1], st[2] if st.size() > 2 else "")
			return
		if st.has("choice"):
			_show_choices(st.choice)
			return
		if st.has("goto"):
			_seq = _conv.get(st.goto, [])
			_i = 0
			continue
		if st.has("end"):
			_outro()
			return
		if on_step.is_valid():
			var txt: String = on_step.call(st)
			if txt != "":
				_show_banner(txt)
				return

func _side_of(who: String) -> Portrait:
	return _left if who == DialogCast.PLAYER else _right_p

func _say(who: String, text: String, mood: String) -> void:
	_who = who
	if who != DialogCast.PLAYER and who != _right:
		_right = who
		_right_p.swap_to(who)
	var p := _side_of(who)
	_left.active = p == _left
	_right_p.active = p == _right_p
	_left.talking = false
	_right_p.talking = false
	_mood = mood if MOODS.has(mood) else ""
	p.set_mood(_mood)
	_bubble.tail_side = -1.0 if p == _left else 1.0
	_bubble.arrow = false
	_bubble.arrow_col = DialogCast.get_def(who).color
	_set_tag(who, "left" if p == _left else "right")
	_voice.use(who)
	var v: Dictionary = DialogCast.get_def(who).voice
	_cps = v.speed * (MOODS[_mood][3] if _mood != "" else 1.0)
	_prepare(text)
	_shown = 0
	_rich.visible_characters = 0
	_acc = 0.0
	_delay = 0.08 + _pauses.get(0, 0.0)
	_since_letter = 9.0
	_state = "typing"
	line_started.emit(who)

func _set_tag(who: String, side: String) -> void:
	var changed := _tag_label.text != DialogCast.display_name(who) or _tag_side != side
	_tag_label.text = DialogCast.display_name(who)
	var sb := StyleBoxFlat.new()
	sb.bg_color = DialogCast.get_def(who).color
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 4
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0, 0, 0.22)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	_tag.add_theme_stylebox_override("panel", sb)
	_tag_side = side
	_place_tag()
	if changed:
		_tag.scale = Vector2(0.6, 0.6)
		create_tween().tween_property(_tag, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Text vorbereiten: Platzhalter, *Hervorhebung*, ~Welle~, Pausen "|".
func _prepare(text: String) -> void:
	for k in vars:
		text = text.replace("{%s}" % k, str(vars[k]))
	var col: String = (DialogCast.get_def(_who).color as Color).darkened(0.1).to_html(false)
	text = RegEx.create_from_string("\\*([^*]+)\\*").sub(text, "[color=#%s]$1[/color]" % col, true)
	text = RegEx.create_from_string("~([^~]+)~").sub(text, "[wave amp=30 freq=6]$1[/wave]", true)
	var out := ""
	var plain := ""
	var in_tag := false
	_pauses = {}
	for ch in text:
		if in_tag:
			out += ch
			if ch == "]":
				in_tag = false
			continue
		if ch == "[":
			in_tag = true
			out += ch
			continue
		if ch == "|":
			_pauses[plain.length()] = _pauses.get(plain.length(), 0.0) + PAUSE
			continue
		out += ch
		plain += ch
	_plain = plain
	_total = plain.length()
	_rich.text = out

func _process(dt: float) -> void:
	_block = maxf(0.0, _block - dt)
	_since_letter += dt
	if _state == "typing":
		_acc += dt
		while _state == "typing" and _acc >= _delay:
			_acc -= _delay
			_reveal()
		_side_of(_who).talking = _since_letter < 0.16

func _reveal() -> void:
	_shown += 1
	_rich.visible_characters = _shown
	var ch := _plain[_shown - 1]
	if ch.to_lower() != ch.to_upper() or ch.is_valid_int():
		_voice.say(ch, MOODS[_mood][2] if _mood != "" else 1.0)
		_side_of(_who).bump = 1.0
		_since_letter = 0.0
		letter.emit(_who)
	if _shown >= _total:
		_line_done()
		return
	var d := 1.0 / _cps
	var nxt := _plain[_shown]
	if ".!?".contains(ch) and not ".!?".contains(nxt):
		d += 0.22
	elif ",;:".contains(ch):
		d += 0.1
	elif ch == "…":
		d += 0.28
	d += _pauses.get(_shown, 0.0)
	_delay = d

func _line_done() -> void:
	_state = "wait"
	_rich.visible_characters = -1
	_bubble.arrow = true
	_left.talking = false
	_right_p.talking = false

# ------------------------------------------------------------- Eingabe
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				_confirm()
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				_move_choice(-1)
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				_move_choice(1)
				get_viewport().set_input_as_handled()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _state != "choice":
			_confirm()
		accept_event()

func _confirm() -> void:
	if _block > 0.0:
		return
	match _state:
		"typing":
			_shown = _total
			_line_done()
			_block = 0.12
		"wait":
			Sfx.play("click", 1.4, -12.0)
			_next()
		"choice":
			_pick_choice(_choice_sel)
		"banner":
			_hide_banner()
			_next()

# ------------------------------------------------------------- Antworten
func _show_choices(opts: Array) -> void:
	_state = "choice"
	_bubble.arrow = false
	_left.active = true
	_right_p.active = false
	_left.set_mood("think")
	for c in _choices.get_children():
		c.queue_free()
	_choice_btns.clear()
	_choice_targets.clear()
	for k in opts.size():
		var b := Button.new()
		b.text = str(opts[k][0])
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", UI.font_body())
		b.add_theme_font_size_override("font_size", 22)
		for st in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(st, UI.INK)
		b.mouse_entered.connect(_hover_choice.bind(k))
		b.pressed.connect(_pick_choice.bind(k))
		_choices.add_child(b)
		_choice_btns.append(b)
		_choice_targets.append(str(opts[k][1]))
	_choice_sel = 0
	_refresh_choices()
	_place_choices.call_deferred()
	_choices.modulate.a = 1.0
	for k in _choice_btns.size():
		var b: Button = _choice_btns[k]
		b.modulate.a = 0.0
		var tw := b.create_tween()
		tw.tween_interval(0.06 * k)
		tw.tween_property(b, "modulate:a", 1.0, 0.15)
	Sfx.play("reveal", 1.3, -10.0)
	_block = 0.15

func _choice_style(sel: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#f6d77e") if sel else FILL
	sb.set_corner_radius_all(22)
	sb.border_color = Color(UI.INK, 0.75 if sel else 0.35)
	sb.set_border_width_all(3 if sel else 2)
	sb.content_margin_left = 30 if sel else 22
	sb.content_margin_right = 26
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.2)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	return sb

func _refresh_choices() -> void:
	for k in _choice_btns.size():
		var b: Button = _choice_btns[k]
		var sb := _choice_style(k == _choice_sel)
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
	_place_choices.call_deferred()

func _hover_choice(k: int) -> void:
	if _state == "choice" and k != _choice_sel:
		_choice_sel = k
		Sfx.play("hover", 1.2, -8.0)
		_refresh_choices()

func _move_choice(d: int) -> void:
	if _state != "choice" or _choice_btns.is_empty():
		return
	_choice_sel = posmod(_choice_sel + d, _choice_btns.size())
	Sfx.play("hover", 1.2, -8.0)
	_refresh_choices()

func _pick_choice(k: int) -> void:
	if _state != "choice" or _block > 0.0:
		return
	Sfx.play("click", 1.1, -4.0)
	_state = "busy"
	var target: String = _choice_targets[k]
	var b: Button = _choice_btns[k]
	b.pivot_offset = b.size / 2.0
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.07)
	tw.tween_property(_choices, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func():
		for c in _choices.get_children():
			c.queue_free()
		_choice_btns.clear()
		_seq = _conv.get(target, [])
		_i = 0
		_next())

# ------------------------------------------------------------- Geschenk-Hinweis
func _show_banner(text: String) -> void:
	_state = "banner"
	_bubble.arrow = true
	_left.active = true
	_left.set_mood("happy")
	_right_p.active = false
	_banner = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fff6d8")
	sb.set_corner_radius_all(16)
	sb.border_color = UI.GOLD.darkened(0.25)
	sb.set_border_width_all(4)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	_banner.add_theme_stylebox_override("panel", sb)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UI.font_head())
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", UI.INK)
	_banner.add_child(l)
	add_child(_banner)
	_banner.size = _banner.get_combined_minimum_size()
	_banner.pivot_offset = _banner.size / 2.0
	_banner.position = Vector2((size.x - _banner.size.x) / 2.0, _bubble.position.y - _banner.size.y - 40.0)
	_banner.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	Sfx.play("collect", 1.0, -2.0)
	_block = 0.35

func _hide_banner() -> void:
	if _banner:
		var b := _banner
		_banner = null
		var tw := b.create_tween()
		tw.tween_property(b, "modulate:a", 0.0, 0.15)
		tw.tween_callback(b.queue_free)


# ============================================================= Figur
## Ganzkörperbild ohne Rahmen, steht mit den Füßen unten. Die rechte Figur ist gespiegelt,
## damit sich beide anschauen. base_pos = Fußpunkt (Mitte unten).
class Portrait extends Control:
	const H := 340.0          # Höhe einer mittelgroßen Figur auf dem Bildschirm
	var base_pos := Vector2.ZERO
	var side := -1.0          # -1 = links, 1 = rechts (kommt von dieser Seite herein)
	var enter := 1.0          # 0 = draußen, 1 = da
	var active := false
	var talking := false
	var bump := 0.0           # kurzes Stauchen bei jeder Silbe
	var mood := ""
	var _act := 0.0
	var _t := 0.0
	var _jump := 0.0
	var _shake := 0.0
	var _droop := 0.0
	var _pic: TextureRect
	var _shadow: TextureRect

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shadow = TextureRect.new()
		_shadow.texture = UI.radial_tex()
		_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_shadow.stretch_mode = TextureRect.STRETCH_SCALE
		_shadow.modulate = Color(0.08, 0.06, 0.03, 0.5)
		_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_shadow)
		_pic = TextureRect.new()
		_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_pic)

	func set_id(id: String) -> void:
		var t := DialogCast.full(id)
		_pic.texture = t
		var h := H * float(DialogCast.get_def(id).get("full_h", 66.0)) / 66.0
		var w := h * (float(t.get_width()) / t.get_height() if t else 1.0)
		size = Vector2(w, h)
		_pic.size = size
		_pic.flip_h = side > 0.0
		pivot_offset = Vector2(w / 2.0, h)
		var sw := w * 0.8
		_shadow.size = Vector2(sw, sw * 0.22)
		_shadow.position = Vector2((w - sw) / 2.0, h - sw * 0.13)

	## Andere Figur kommt ins Bild (z. B. wenn sich jemand einmischt).
	func swap_to(id: String) -> void:
		var tw := create_tween()
		tw.tween_property(self, "enter", 0.0, 0.18)
		tw.tween_callback(set_id.bind(id))
		tw.tween_property(self, "enter", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func set_mood(m: String) -> void:
		mood = m
		match m:
			"surprised":
				var tw := create_tween()
				tw.tween_property(self, "_jump", -40.0, 0.1).set_ease(Tween.EASE_OUT)
				tw.tween_property(self, "_jump", 0.0, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			"angry":
				_shake = 1.0
		if m != "" and DialogBox.MOODS.has(m):
			_pop_icon(DialogBox.MOODS[m][0], DialogBox.MOODS[m][1])

	func _pop_icon(text: String, col: Color) -> void:
		var l := Label.new()
		l.text = text
		l.add_theme_font_override("font", UI.font_head())
		l.add_theme_font_size_override("font_size", 56)
		l.add_theme_color_override("font_color", col)
		l.add_theme_color_override("font_outline_color", Color("#fffaf0"))
		l.add_theme_constant_override("outline_size", 12)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		l.reset_size()
		l.pivot_offset = l.size / 2.0
		# über dem Kopf, zur Mitte des Bildschirms hin versetzt
		l.position = Vector2(size.x * (0.5 - side * 0.28) - l.size.x * 0.5, -l.size.y * 0.35)
		l.scale = Vector2(0.2, 0.2)
		l.rotation = -0.18 * side
		var tw := l.create_tween()
		tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(l, "scale", Vector2.ONE, 0.12)
		tw.tween_interval(0.9)
		tw.tween_property(l, "position:y", l.position.y - 20.0, 0.4)
		tw.parallel().tween_property(l, "modulate:a", 0.0, 0.4)
		tw.tween_callback(l.queue_free)

	func _process(dt: float) -> void:
		_t += dt
		_act = move_toward(_act, 1.0 if active else 0.0, dt * 6.0)
		bump = move_toward(bump, 0.0, dt * 7.0)
		_shake = move_toward(_shake, 0.0, dt * 1.6)
		var sc := lerpf(0.9, 1.0, _act)
		var rot := 0.0
		var hop := 0.0
		if talking:
			rot = sin(_t * 15.0) * 0.035
			if mood == "laugh":
				hop = -absf(sin(_t * 12.0)) * 12.0
			elif mood == "happy":
				hop = -absf(sin(_t * 9.0)) * 5.0
		else:
			rot = sin(_t * 1.6) * 0.01      # leises Wiegen im Stehen
		if mood == "think" and active:
			rot += 0.06 * side           # Kopf schief, vom Gegenüber weg
		if mood == "sad" and active:
			_droop = move_toward(_droop, 10.0, dt * 40.0)
		else:
			_droop = move_toward(_droop, 0.0, dt * 40.0)
		var breathe := 1.0 + sin(_t * 2.2) * 0.012
		scale = Vector2(sc * (1.0 - bump * 0.03), sc * (1.0 + bump * 0.06) * breathe)
		rotation = rot + sin(_t * 70.0) * _shake * 0.04
		var tint := Color(0.86, 0.9, 1.0) if mood == "sad" and active else Color.WHITE
		_pic.modulate = tint.lerp(Color(0.52, 0.52, 0.6), (1.0 - _act) * 0.85)
		modulate.a = clampf(enter * 1.5, 0.0, 1.0)
		var away := (1.0 - enter) * 420.0 * side
		position = base_pos - Vector2(size.x / 2.0, size.y) + Vector2(away + sin(_t * 60.0) * _shake * 6.0, hop + _jump + _droop * 0.5)
		z_index = 1 if active else 0


# ============================================================= Sprechblase
class Bubble extends Control:
	var tail_side := -1.0     # -1 = Schwanz zeigt nach links, 1 = nach rechts
	var arrow := false
	var arrow_col := Color.WHITE
	var _tail := -1.0
	var _t := 0.0

	func _process(dt: float) -> void:
		_t += dt
		_tail = move_toward(_tail, tail_side, dt * 9.0)
		queue_redraw()

	func _shape(off: Vector2 = Vector2.ZERO) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var c := size / 2.0
		var n := 5.0
		for i in 96:
			var a := TAU * i / 96.0
			var ca := cos(a)
			var sa := sin(a)
			var w := 1.0 + 0.006 * sin(a * 5.0 + _t * 2.2) + 0.004 * sin(a * 9.0 - _t * 1.4)
			var x := signf(ca) * pow(absf(ca), 2.0 / n) * (c.x + 4.0) * w
			var y := signf(sa) * pow(absf(sa), 2.0 / n) * (c.y + 4.0) * w
			pts.append(c + Vector2(x, y) + off)
		return pts

	func _draw() -> void:
		var ink := Color(UI.INK, 0.85)
		draw_colored_polygon(_shape(Vector2(0, 7)), Color(0, 0, 0, 0.2))
		var body := _shape()
		draw_colored_polygon(body, DialogBox.FILL)
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, ink, 3.5, true)
		# Schwanz zum sprechenden Porträt
		var k := absf(_tail)
		if k > 0.05:
			var s := signf(_tail)
			var h := size.y
			var bx := 8.0 if s < 0 else size.x - 8.0
			var b1 := Vector2(bx, h * 0.46)
			var b2 := Vector2(bx, h * 0.74)
			var tip := Vector2(bx + s * 34.0 * k, h * 0.7 + 6.0 * k)
			draw_colored_polygon(PackedVector2Array([b1, tip, b2]), DialogBox.FILL)
			draw_polyline(PackedVector2Array([b1 + Vector2(-s * 1.5, 0), tip, b2 + Vector2(-s * 1.5, 0)]), ink, 3.5, true)
		if arrow:
			var p := Vector2(size.x - 44.0, size.y - 28.0 + sin(_t * 6.0) * 4.0)
			var tri := PackedVector2Array([p + Vector2(-11, -8), p + Vector2(11, -8), p + Vector2(0, 7)])
			draw_colored_polygon(tri, arrow_col)
			var tc := tri.duplicate()
			tc.append(tri[0])
			draw_polyline(tc, Color(UI.INK, 0.6), 2.0, true)
