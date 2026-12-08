extends Node2D
## Vergleichsbilder der Edelstein-Optik.
##   look_grid: Zeilen = Steinarten, Spalten = Qualität 0 / 0,33 / 0,66 / 1
##   look_big_*: ein Stein groß wie auf der Schleifbank, Qualität 0,3 gegen 1
## Start: Godot_..._console.exe --path . res://tests/gem_look_shot.tscn -- <ausgabeordner>
const SHAPES := ["achteck", "quadrat", "sechseck", "smaragd", "zehneck"]
const QS := [0.0, 0.33, 0.66, 1.0]
var _nodes: Array = []

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://gem_look"
	DirAccess.make_dir_recursive_absolute(out)
	var bg := ColorRect.new()
	bg.color = Color("#2a1d16")
	bg.size = Vector2(1280, 720)
	add_child(bg)
	var types: Array = Data.GEM_TYPES.keys()
	for row in types.size():
		for col in QS.size():
			_gem(types[row], SHAPES[row], 12.0 + row * 20.0, Vector2(190 + col * 300, 76 + row * 142), 60.0, QS[col])
	await get_tree().create_timer(1.0).timeout
	_shot(out + "/look_grid.png")
	for big in [["saphir", "achteck"], ["rubin", "smaragd"], ["opal", "sechseck"]]:
		_clear()
		_gem(big[0], big[1], 20.0, Vector2(330, 360), 210.0, 0.3)
		_gem(big[0], big[1], 20.0, Vector2(950, 360), 210.0, 1.0)
		await get_tree().create_timer(0.8).timeout
		_shot(out + "/look_big_%s.png" % big[0])
	await get_tree().create_timer(1.3).timeout
	_shot(out + "/look_big_later.png")
	print("GEMLOOK ok")
	get_tree().quit()

func _gem(type: String, key: String, rot: float, pos: Vector2, rad_px: float, q: float) -> void:
	var sh: Dictionary = Data.SHAPES[key]
	var g := GemRenderer.new()
	g.configure({"type": type, "shape": key, "grade": 1})
	var rr := GemEval.radial(sh.facets, rot, 100.0)
	var m := 0.0
	for v in rr:
		m = maxf(m, v)
	g.unit_scale = rad_px / m
	g.position = pos
	g.polish_all = 1.0
	g.quality = q
	g.set_stone(Array(rr), Data.GEM_TYPES[type].color)
	add_child(g)
	_nodes.append(g)

func _clear() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()

func _shot(p: String) -> void:
	get_viewport().get_texture().get_image().save_png(p)
