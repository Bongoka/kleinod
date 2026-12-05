extends Node
## Gibt die Umrisse aller Zielformen (aufrecht, wie im Spiel angezeigt) als JSON aus.
## Daraus zeichnet tools/comfy/gem_guides.py die Vorlagen für ComfyUI.
## Start: Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/export_shapes.tscn

func _ready() -> void:
	var out := {}
	for key in Data.SHAPES:
		var vs := GemEval.vertices(Data.SHAPES[key].facets, 0.0, 1.0)
		var pts := []
		for p in vs:
			pts.append([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)])
		out[key] = pts
	print("SHAPES_JSON " + JSON.stringify(out))
	get_tree().quit()
