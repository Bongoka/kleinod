class_name UI
## Bausteine für die Oberfläche (Farben, Schrift, Theme, Knöpfe, Fenster).
## Alles im Code gebaut, damit der Prototyp schnell änderbar bleibt.

const PAPER := Color("#f1e4c6")
const CARD := Color("#efe0bf")
const INK := Color("#3a2817")       # braune Tinte
const SOFT := Color("#7d6a55")
const LINE := Color("#b9a07a")
const CREAM := Color("#f3e3c3")     # Schrift auf Holz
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

## Buchschrift aus dem System (nichts wird mitgeliefert), wie ein Ladenbuch. Fallback: Godot-Standardschrift.
const SERIF := ["Palatino Linotype", "Book Antiqua", "Georgia", "Times New Roman", "serif"]

static func font_body() -> Font:
	if _font_body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(SERIF)
		f.font_weight = 400
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_body = f
	return _font_body

static func font_head() -> Font:
	if _font_head == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(SERIF)
		f.font_weight = 700
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_head = f
	return _font_head

static var _font_italic: Font

static func font_italic() -> Font:
	if _font_italic == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(SERIF)
		f.font_italic = true
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_italic = f
	return _font_italic

## Pergament als Fläche. margin = wie viel vom Bildrand als Rahmen gilt (klein für schmale Leisten).
static func parchment_box(margin: float = 60.0, pad: int = 34) -> StyleBox:
	var tex := Data.tex("ui_parchment")
	if tex == null:
		return box(PAPER, 6, LINE, 2, pad, 6)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.set_content_margin_all(pad)
	return sb

## Schlichter Papierzettel (für kleine Flächen, wo Rissränder nur stören würden).
static func paper_box(pad: int = 8, border: Color = Color(0.23, 0.16, 0.09, 0.3), bw: int = 1) -> StyleBoxFlat:
	var sb := box(Color(PAPER, 0.94), 3, border, bw, pad, 3)
	sb.shadow_color = Color(0.1, 0.06, 0.02, 0.25)
	return sb

## Holzschild als Fläche (Knöpfe).
static func wood_box(tint: Color = Color(0.62, 0.5, 0.42)) -> StyleBox:
	var tex := Data.tex("ui_plaque")
	var sb: StyleBox
	if tex:
		var st := StyleBoxTexture.new()
		st.texture = tex
		st.texture_margin_left = tex.get_width() * 0.12
		st.texture_margin_right = tex.get_width() * 0.12
		st.texture_margin_top = tex.get_height() * 0.2
		st.texture_margin_bottom = tex.get_height() * 0.2
		st.modulate_color = tint
		sb = st
	else:
		var sf := StyleBoxFlat.new()
		sf.bg_color = Color("#6b4630") * tint
		sf.set_corner_radius_all(5)
		sb = sf
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	return sb

## Mit Tinte umrandet, ohne Fläche (zurückhaltende Knöpfe auf Pergament).
static func ink_box(alpha: float = 0.45) -> StyleBoxFlat:
	var sb := box(Color(INK, 0.04), 3, Color(INK, alpha), 0, 8)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	return sb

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

## Knopf-Stile: Holz (Haupt-Aktion), dunkles Holz, oder nur Tinte auf Pergament ("alt").
static func _btn_styles(style: String) -> Dictionary:
	if style == "alt":
		return {"normal": ink_box(0.45), "hover": ink_box(0.8), "pressed": ink_box(1.0), "disabled": ink_box(0.2), "font": INK}
	var t := Color(0.62, 0.5, 0.42) if style != "dark" else Color(0.42, 0.32, 0.27)
	return {"normal": wood_box(t), "hover": wood_box(t * 1.2), "pressed": wood_box(t * 0.78),
		"disabled": wood_box(t.lerp(Color(0.4, 0.4, 0.4), 0.6)), "font": CREAM}

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	var st := _btn_styles("good")
	for k in ["normal", "hover", "pressed", "disabled"]:
		t.set_stylebox(k, "Button", st[k])
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", CREAM)
	t.set_font("font", "Button", font_head())
	t.set_stylebox("panel", "PanelContainer", parchment_box())
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.4))
	t.set_font("font", "LineEdit", font_italic())
	var le := StyleBoxFlat.new()
	le.bg_color = Color(INK, 0.05)
	le.border_color = Color(INK, 0.4)
	le.border_width_bottom = 2
	le.set_content_margin_all(8)
	t.set_stylebox("normal", "LineEdit", le)
	var lf := le.duplicate()
	lf.border_color = INK
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_font_size("font_size", "LineEdit", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(INK, 0.08)
	sb.set_corner_radius_all(3)
	t.set_stylebox("scroll", "VScrollBar", sb)
	var gr := StyleBoxFlat.new()
	gr.bg_color = Color(INK, 0.4)
	gr.set_corner_radius_all(3)
	t.set_stylebox("grabber", "VScrollBar", gr)
	t.set_stylebox("grabber_highlight", "VScrollBar", gr)
	return t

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

## style: "good" / "warm" / "gold" (Holzschild), "dark" (dunkles Holz), "alt" (nur Tinte)
static func button(text: String, cb: Callable, style: String = "good", font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font_head())
	var st := _btn_styles(style)
	for k in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(k, st[k])
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fc: Color = st.font
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(fc, 0.5))
	if style != "alt":
		b.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.03, 0.85))
		b.add_theme_constant_override("outline_size", 4)
	if cb.is_valid():
		b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	Juice.button(b)
	return b

## Eintrag auf dem Pergament: nur eine feine Tintenlinie, keine Kachel.
static func card(bg: Color = Color(0, 0, 0, 0)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg if bg.a > 0 else Color(INK, 0.05), 3, Color(INK, 0.22), 1, 10))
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
	dim.color = Color(0.08, 0.05, 0.03, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", parchment_box(70.0, 44))
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var outer := vbox(12)
	panel.add_child(outer)
	var head := hbox()
	var tl := label(title, 30, INK, false, true)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if on_close.is_valid():
		var x := button("✕", on_close, "alt", 20)
		for k in ["normal", "hover", "pressed"]:
			x.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		x.add_theme_color_override("font_hover_color", Color(INK, 0.6))
		head.add_child(x)
	outer.add_child(head)
	var rule := ColorRect.new()
	rule.color = Color(INK, 0.3)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(rule)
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
