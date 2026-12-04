class_name GemIcon
extends Control
## Kleines Stein-Symbol für Listen (Rohstein oder geschliffener Stein).

var r: Array = []
var type := "rubin"
var glow := false

static func make(stone: Dictionary, size: float = 56.0) -> GemIcon:
	var g := GemIcon.new()
	g.r = stone.R
	g.type = stone.type
	g.glow = stone.get("name", "") != ""
	g.custom_minimum_size = Vector2(size, size)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

func _draw() -> void:
	if r.is_empty():
		return
	var sc := minf(size.x, size.y) / 2.0 / 150.0
	GemDraw.draw_gem(self, r, size / 2.0, sc, Data.GEM_TYPES[type].color, 0.0, glow)
