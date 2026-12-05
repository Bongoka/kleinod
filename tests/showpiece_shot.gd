extends Node
## Screenshots der Prunkstücke: perfekter Schliff für jede Zielform.
## Start: Godot_..._console.exe --path . res://tests/showpiece_shot.tscn -- <ausgabeordner>
func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Game.SAVE_PATH = "user://kleinod_test.json"   # echter Spielstand bleibt unberührt
	Game.new_game()
	var keys: Array = Data.SHAPES.keys()
	var types: Array = Data.GEM_TYPES.keys()
	for i in keys.size():
		var st := Game.add_stone(types[i % types.size()], 2)
		st.shape = keys[i]
		var bench := GrindBench.new()
		bench.setup(st)
		add_child(bench)
		await get_tree().process_frame
		var mx := GemEval.max_fit(bench.rough, bench.shape)
		for f in bench.shape.facets:
			var phi: float = f[0] + mx.rot
			var nrm := Vector2.from_angle(deg_to_rad(phi))
			Data.apply_cut(bench.r, bench.mask, fposmod(phi, 360.0), mx.s * 0.99 * f[1] + (mx.t * 0.99).dot(nrm))
		bench._cut_any = true
		bench._spd = 6.0
		bench._finish()
		await get_tree().create_timer(9.0).timeout
		get_viewport().get_texture().get_image().save_png(out.path_join("show_%s.png" % keys[i]))
		print("SHOW ", keys[i], " ", Data.RARITIES[bench.ev.rarity].name)
		bench.queue_free()
		await get_tree().process_frame
	get_tree().quit()
