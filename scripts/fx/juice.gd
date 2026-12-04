class_name Juice
## Kleine Helfer für Spielgefühl: Bildschirmwackeln, Hitstop, Popups, Knopf-Feedback.

## Kurzes Einfrieren bei wuchtigen Treffern (Zeit läuft dann kurz sehr langsam).
static func hitstop(tree: SceneTree, duration: float = 0.06, scale: float = 0.05) -> void:
	Engine.time_scale = scale
	await tree.create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0

## Schwebender Text, der aufploppt, steigt und verblasst.
static func popup(parent: Node, text: String, pos: Vector2, color: Color, size: int = 28, rise: float = 60.0, dur: float = 0.9) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.14, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.z_index = 50
	parent.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size / 2.0
	l.position = pos - l.size / 2.0
	l.scale = Vector2(0.3, 0.3)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.25, 1.25), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.12)
	tw.parallel().tween_property(l, "position:y", l.position.y - rise, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.tween_callback(l.queue_free)
	return l

## Knopf bekommt Hover-Wachsen, Druck-Stauchen und Klick-Ton.
static func button(b: BaseButton, sound: String = "click") -> void:
	b.resized.connect(func(): b.pivot_offset = b.size / 2.0)
	b.mouse_entered.connect(func():
		if b.disabled:
			return
		Sfx.play("hover", 1.0, -6.0)
		b.create_tween().tween_property(b, "scale", Vector2(1.05, 1.05), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.mouse_exited.connect(func():
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.15))
	b.button_down.connect(func():
		b.create_tween().tween_property(b, "scale", Vector2(0.93, 0.93), 0.06))
	b.button_up.connect(func():
		b.create_tween().tween_property(b, "scale", Vector2(1.05, 1.05), 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))
	if sound != "":
		b.pressed.connect(func(): Sfx.play(sound))

## Element sanft einblenden und von unten hereinschieben.
static func appear(c: CanvasItem, delay: float = 0.0, from_y: float = 30.0) -> void:
	c.modulate.a = 0.0
	var tw := c.create_tween()
	if c is Control:
		var ctrl := c as Control
		var target := ctrl.position
		ctrl.position.y += from_y
		tw.tween_property(ctrl, "position", target, 0.35).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(ctrl, "modulate:a", 1.0, 0.25).set_delay(delay)
	else:
		tw.tween_property(c, "modulate:a", 1.0, 0.25).set_delay(delay)

## Kurz größer werden und zurückfedern (z. B. Zähler, wenn sich etwas ändert).
static func pulse(c: Control, amount: float = 1.2) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(amount, amount), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Wackel-Zustand: add(trauma) bei Treffern, offset() jedes Frame abfragen.
class Shake:
	var trauma := 0.0
	var strength := 18.0
	var _t := 0.0

	func add(amount: float) -> void:
		trauma = minf(1.0, trauma + amount)

	func update(dt: float) -> Vector2:
		_t += dt * 40.0
		trauma = maxf(0.0, trauma - dt * 1.6)
		var s := trauma * trauma * strength
		return Vector2(sin(_t * 1.3) * cos(_t * 0.7), cos(_t * 1.1) * sin(_t * 0.9)) * s
