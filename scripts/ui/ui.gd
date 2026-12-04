class_name UI
## Bausteine für die Oberfläche (Farben, Schrift, Theme, Knöpfe, Fenster).
## Alles im Code gebaut, damit der Prototyp schnell änderbar bleibt.

const PAPER := Color("#f3efe4")
const CARD := Color("#fbf8f0")
const INK := Color("#2c3340")
const SOFT := Color("#7a7f8a")
const LINE := Color("#ddd5c4")
const GOOD := Color("#5aa68b")
const WARM := Color("#e9b86e")
const WARM_DARK := Color("#d9902f")
const SKY := Color("#8db8dc")
const ROSE := Color("#e0605f")
const GOLD := Color("#f2c14e")
const EVIL := Color("#b026ff")
const NIGHT := Color("#1d1a26")

static var _font_body: Font
static var _font_head: Font

## Systemschrift (nichts wird mitgeliefert). Fallback: Godot-Standardschrift.
static func font_body() -> Font:
	if _font_body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Nunito", "Segoe UI", "Arial"])
		f.font_weight = 600
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_body = f
	return _font_body

static func font_head() -> Font:
	if _font_head == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Fredoka", "Segoe UI Black", "Segoe UI", "Arial"])
		f.font_weight = 800
		_font_head = f
	return _font_head

static func box(bg: Color, radius: int = 14, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad: int = 10, shadow: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	sb.set_content_margin_all(pad)
	if shadow > 0:
		sb.shadow_color = Color(0.1, 0.08, 0.05, 0.28)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow * 0.5)
	sb.anti_aliasing = true
	return sb

## Knopf-Stil: flache Farbe mit "Lippe" unten, beim Drücken flacher.
static func _btn_box(c: Color, pressed: bool = false) -> StyleBoxFlat:
	var sb := box(c, 16, c.darkened(0.25), 0, 12)
	sb.border_width_bottom = 2 if pressed else 5
	sb.border_color = c.darkened(0.28)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	return sb

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	_style_button(t, "Button", GOOD, Color.WHITE)
	t.set_stylebox("panel", "PanelContainer", box(CARD, 20, LINE, 2, 14, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_stylebox("normal", "LineEdit", box(Color.WHITE, 12, LINE, 2, 10))
	t.set_stylebox("focus", "LineEdit", box(Color.WHITE, 12, GOLD, 3, 10))
	t.set_font_size("font_size", "LineEdit", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.15)
	sb.set_corner_radius_all(6)
	t.set_stylebox("scroll", "VScrollBar", sb)
	var gr := StyleBoxFlat.new()
	gr.bg_color = Color(0.3, 0.3, 0.35, 0.5)
	gr.set_corner_radius_all(6)
	t.set_stylebox("grabber", "VScrollBar", gr)
	return t

static func _style_button(t: Theme, type: String, c: Color, fc: Color) -> void:
	t.set_stylebox("normal", type, _btn_box(c))
	t.set_stylebox("hover", type, _btn_box(c.lightened(0.1)))
	t.set_stylebox("pressed", type, _btn_box(c.darkened(0.08), true))
	t.set_stylebox("disabled", type, _btn_box(c.lerp(Color(0.75, 0.75, 0.75), 0.6)))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, type, fc)
	t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.7))

static func label(text: String, size: int = 18, color: Color = INK, wrap: bool = false, head: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if head:
		l.add_theme_font_override("font", font_head())
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
	return l

## style: "good" (grün), "alt" (hell), "warm" (orange), "gold", "dark"
static func button(text: String, cb: Callable, style: String = "good", font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font_head())
	var c := GOOD
	var fc := Color.WHITE
	match style:
		"alt":
			c = Color("#ece5d6")
			fc = INK
		"warm":
			c = WARM
			fc = Color("#3a2a10")
		"gold":
			c = GOLD
			fc = Color("#3a2a10")
		"dark":
			c = Color("#3b3646")
	b.add_theme_stylebox_override("normal", _btn_box(c))
	b.add_theme_stylebox_override("hover", _btn_box(c.lightened(0.1)))
	b.add_theme_stylebox_override("pressed", _btn_box(c.darkened(0.08), true))
	b.add_theme_stylebox_override("disabled", _btn_box(c.lerp(Color(0.8, 0.8, 0.8), 0.6)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, fc)
	if cb.is_valid():
		b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	Juice.button(b)
	return b

static func card(bg: Color = CARD) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, 18, LINE, 2, 12, 4))
	return p

static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func tex_rect(tex: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static var _radial: GradientTexture2D

## Weicher runder Verlauf (für Schatten, Glühen, Lichtpunkte).
static func radial_tex() -> GradientTexture2D:
	if _radial == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_radial = t
	return _radial

## Fenster über dem Spiel, mittig, mit Abdunkeln und Einschwebe-Animation.
## Gibt {"root": Control, "body": VBoxContainer, "panel": PanelContainer} zurück.
static func sheet(title: String, on_close: Callable, width: float = 640.0) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.05, 0.09, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box(CARD, 24, Color("#e8dfcc"), 3, 22, 18))
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var outer := vbox(12)
	panel.add_child(outer)
	var head := hbox()
	var tl := label(title, 30, INK, false, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if on_close.is_valid():
		head.add_child(button("✕", on_close, "alt", 18))
	outer.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var body := vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.resized.connect(func():
		scroll.custom_minimum_size.y = minf(body.size.y, 720.0 * 0.78 - 110.0))
	# Einschweben
	dim.modulate.a = 0.0
	dim.create_tween().tween_property(dim, "modulate:a", 1.0, 0.25)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.92, 0.92)
	panel.resized.connect(func(): panel.pivot_offset = panel.size / 2.0)
	var tw := panel.create_tween().set_parallel()
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("whoosh", 1.1, -8.0)
	return {"root": root, "body": body, "panel": panel}
