class_name UI
## Kleine Bausteine für die Oberfläche (Farben, Theme, Knöpfe, Fenster).
## Die Oberfläche wird im Code gebaut, damit der Prototyp schnell änderbar bleibt.

const PAPER := Color("#e8f0ec")
const CARD := Color("#f6faf7")
const INK := Color("#27384a")
const SOFT := Color("#6c8290")
const LINE := Color("#c9d9d2")
const GOOD := Color("#5aa68b")
const WARM := Color("#e9b86e")
const WARM_DARK := Color("#d9902f")
const SKY := Color("#8db8dc")
const ROSE := Color("#e0605f")
const EVIL := Color("#b026ff")

static func box(bg: Color, radius: int = 14, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	sb.set_content_margin_all(pad)
	return sb

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.6))
	t.set_stylebox("normal", "Button", box(GOOD))
	t.set_stylebox("hover", "Button", box(GOOD.lightened(0.1)))
	t.set_stylebox("pressed", "Button", box(GOOD.darkened(0.15)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", box(GOOD.lerp(LINE, 0.6)))
	t.set_stylebox("panel", "PanelContainer", box(CARD, 18, LINE, 2, 12))
	t.set_color("font_color", "LineEdit", INK)
	t.set_stylebox("normal", "LineEdit", box(PAPER, 12, LINE, 2, 8))
	t.set_stylebox("focus", "LineEdit", box(PAPER, 12, SKY, 2, 8))
	return t

static func label(text: String, size: int = 18, color: Color = INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
	return l

## style: "good" (grün), "alt" (Umriss), "warm" (orange)
static func button(text: String, cb: Callable, style: String = "good", font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	if style == "alt":
		b.add_theme_stylebox_override("normal", box(Color(0, 0, 0, 0), 14, LINE, 2))
		b.add_theme_stylebox_override("hover", box(Color(0, 0, 0, 0.04), 14, LINE, 2))
		b.add_theme_stylebox_override("pressed", box(Color(0, 0, 0, 0.08), 14, LINE, 2))
		b.add_theme_stylebox_override("disabled", box(Color(0, 0, 0, 0), 14, LINE, 2))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, INK)
		b.add_theme_color_override("font_disabled_color", SOFT)
	elif style == "warm":
		b.add_theme_stylebox_override("normal", box(WARM))
		b.add_theme_stylebox_override("hover", box(WARM.lightened(0.1)))
		b.add_theme_stylebox_override("pressed", box(WARM_DARK))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color("#33270f"))
	if cb.is_valid():
		b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b

static func card() -> PanelContainer:
	return PanelContainer.new()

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

## Fenster über dem Spiel. full = ganzer Bildschirm, sonst zentriertes Fenster.
## Gibt {"root": Control, "body": VBoxContainer} zurück.
static func sheet(title: String, on_close: Callable, full: bool = false) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = PAPER if full else Color(0.04, 0.08, 0.1, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10 if full else 22)
	root.add_child(margin)
	var panel := PanelContainer.new()
	if full:
		panel.add_theme_stylebox_override("panel", box(PAPER, 0, Color(0, 0, 0, 0), 0, 6))
	else:
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	margin.add_child(panel)
	var outer := vbox(10)
	panel.add_child(outer)
	var head := hbox()
	var tl := label(title, 24)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(tl)
	if on_close.is_valid():
		head.add_child(button("Schließen", on_close, "alt", 16))
	outer.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not full:
		scroll.custom_minimum_size.y = 120
	outer.add_child(scroll)
	var body := vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	if not full:
		# Fensterhöhe an Inhalt anpassen (max. 85 % des Bildschirms)
		body.resized.connect(func():
			var vh := root.get_viewport_rect().size.y
			scroll.custom_minimum_size.y = minf(body.size.y, vh * 0.85 - 120))
	return {"root": root, "body": body}
