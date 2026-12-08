extends Node
## Spielt die Schleifbank automatisch: ein "guter" Schleifer pro Schwierigkeit, dann Screenshots der Auswertung.
## Start: Godot_..._console.exe --path . res://tests/grind_eval_shot.tscn -- <ausgabeordner>

var out := "user://grind_eval"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Game.new_game()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# Zurück nach dem ersten Schliff: Fortschritt muss bleiben (kein Neuanfang durch Abbrechen).
	var wip := GrindBench.new()
	wip.setup(Game.s.stones[0])
	add_child(wip)
	await get_tree().process_frame
	Data.apply_cut(wip.r, wip.mask, 90.0, 60.0)
	wip._cut_any = true
	wip._cancel()
	var st0: Dictionary = Game.s.stones[0]
	print("WIP has_mask=", st0.has("mask"), " has_R0=", st0.has("R0"), " R_changed=", st0.R != st0.R0)
	wip.queue_free()
	await get_tree().process_frame
	var stones: Array = Game.s.stones.duplicate()
	for idx in stones.size():
		var st: Dictionary = stones[idx]
		var bench := GrindBench.new()
		bench.setup(st)
		add_child(bench)
		await get_tree().create_timer(0.6).timeout
		_shot("%d_a_start" % idx)
		if idx == 0:
			bench._btn_grind = true
			await get_tree().create_timer(1.0).timeout
			_shot("0_a_hold")
			bench._btn_grind = false
			await get_tree().create_timer(0.6).timeout
			_shot("0_a_lifted")
		var shape: Dictionary = bench.shape
		print("RAW rms=", GemEval.shape_fit(bench.r, shape).rms, " quality=", bench._gem.quality)
		var mx := GemEval.max_fit(bench.rough, shape)
		var k := 0.93 - idx * 0.04
		# Facetten direkt schneiden (simuliert eine ruhige Hand mit kleinen Fehlern)
		for fi in shape.facets.size():
			var f: Array = shape.facets[fi]
			var phi: float = f[0] + mx.rot + rng.randfn(0.0, 0.8 + idx)
			var nrm := Vector2.from_angle(deg_to_rad(phi))
			var h: float = (mx.s * k * f[1] + (mx.t * k).dot(nrm)) * (1.0 + rng.randfn(0.0, 0.012 * (idx + 1)))
			if idx == 1 and fi == 0:
				h = Data.max_proj(bench.r, fposmod(phi, 360.0)) - 4.0   # nur angeschliffen: rohe Stellen bleiben
			bench.alpha = 90.0 - phi
			Data.apply_cut(bench.r, bench.mask, fposmod(phi, 360.0), h)
			bench._cut_any = true
		bench.alpha = 37.0
		bench._q_dirty = true
		await get_tree().create_timer(1.2).timeout
		_shot("%d_b_ground" % idx)
		print("LIVE quality=", bench._gem.quality, " rms=", GemEval.shape_fit(bench.r, shape).rms)
		bench._finish_pressed()
		bench._finish_pressed()
		await get_tree().create_timer(5.5).timeout
		_shot("%d_c_form" % idx)
		await get_tree().create_timer(4.0).timeout
		_shot("%d_d_size" % idx)
		await get_tree().create_timer(7.0).timeout
		_shot("%d_e_total" % idx)
		await get_tree().create_timer(5.0).timeout
		_shot("%d_f_result" % idx)
		print("EVAL ", shape.name, " form=", bench.ev.shape, " size=", bench.ev.size, " total=", bench.ev.total, " rarity=", Data.RARITIES[bench.ev.rarity].name, " crust=", bench.ev.crust, " abzug=", bench.ev.crust_penalty)
		bench.queue_free()
		await get_tree().process_frame
	print("GEMS ", Game.s.gems.size(), " STONES ", Game.s.stones.size())
	get_tree().quit()

func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
