class_name GemIcon
extends Control
## Kleines Stein-Symbol für Listen. Nutzt denselben Renderer wie die Schleifbank.

var stone: Dictionary
var spin := false
var glow := false            ## goldener Schein hinter Meisterstücken
var _gem: GemRenderer
var _t := 0.0
const TILT := Vector2(0.06, -0.2)

static func make(st: Dictionary, size: float = 56.0, spinning: bool = false) -> GemIcon:
	var g := GemIcon.new()
	g.stone = st
	g.spin = spinning
	g.custom_minimum_size = Vector2(size, size)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _ready() -> void:
	_gem = GemRenderer.new()
	var finished := stone.has("q")
	_gem.polish_all = 1.0 if finished else 0.0
	_gem.configure(stone)
	_gem.tilt = TILT          # Fake-3D: leicht von vorn-oben gesehen
	_gem.set_stone(stone.R, Data.GEM_TYPES[stone.type].color)
	var sp := 0.6 if finished else 0.0
	if stone.get("glanz", false):
		sp = 1.0             # nach dem Schleifen mit dem Tuch poliert
	_gem.set_sparkle(float(stone.get("sparkle", sp)))
	add_child(_gem)
	resized.connect(_layout)
	_layout()
	set_process(spin)

func _layout() -> void:
	if _gem:
		_gem.position = size / 2.0
		_gem.unit_scale = minf(size.x, size.y) / 2.0 / 135.0
		_gem.refresh()

func _process(dt: float) -> void:
	_t += dt
	_gem.rot_deg = sin(_t * 0.8) * 12.0
	_gem.tilt = TILT + Vector2(sin(_t * 0.9), cos(_t * 0.7)) * 0.09
	_gem.refresh()

func _draw() -> void:
	if glow or stone.get("name", "") != "":
		var c := size / 2.0
		for k in 4:
			draw_circle(c, minf(size.x, size.y) * (0.5 - k * 0.06), Color(1, 0.85, 0.45, 0.07))
