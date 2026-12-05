extends Node
## Screenshots der ruhigen Spiele: Polieren nach dem Schleifen, Angeln (Biss, Fang-Karten, Nacht).
## Start: Godot_v4.7.2-stable_win64_console.exe --path . res://tests/cozy_shot.tscn -- <ordner>

var out := "user://cozy"
var main: Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.reset()
	Game.s.flags.intro = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sec(0.4)
	# ---------- Polieren
	main._open_grind(Game.s.stones[0])
	await _sec(0.5)
	var bench: GrindBench = main._layer.get_child(main._layer.get_child_count() - 1)
	for phi in range(0, 360, 30):
		Data.apply_cut(bench.r, bench.mask, float(phi), Data.max_proj(bench.r, float(phi)) - 14.0)
	bench._cut_any = true
	bench._gem.set_stone(bench.r, bench._gem.color, bench.mask)
	bench._finish()
	var w := 0.0
	while bench.state != "done" and w < 40.0:
		await _sec(0.25)
		w += 0.25
	await _sec(1.0)
	await _shot("polish_0")
	var pl: PolishLayer = bench.find_children("*", "Node2D", true, false).filter(func(n): return n is PolishLayer)[0]
	var half := pl.smudges.size() / 2
	for i in pl.smudges.size():
		var s: Dictionary = pl.smudges[i]
		var gp: Vector2 = pl.get_global_transform_with_canvas() * s.p
		get_viewport().warp_mouse(gp)
		for k in 40:
			var ev := InputEventMouseMotion.new()
			ev.position = gp + Vector2(sin(k) * 10.0, cos(k) * 10.0)
			ev.relative = Vector2(12, 0)
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
			get_viewport().warp_mouse(ev.position)
			pl._input(ev)
		await get_tree().process_frame
		if i == half:
			await _shot("polish_1")
	await _sec(0.5)
	await _shot("polish_2")
	print("POLISH done=", pl.done, " gloss=", pl.gloss)
	main._close()
	await _sec(0.3)
	# ---------- Angeln
	main._open_mini("angeln")
	await _sec(0.3)
	var mg: FishingGame = main._layer.get_child(main._layer.get_child_count() - 1)
	mg.target = Vector2(640, 400)
	mg._land()
	await _sec(0.5)
	mg._bite()
	await _sec(0.3)
	await _shot("fish_bite")
	mg._hook()
	await _sec(1.0)
	await _shot("fish_reel")
	for id in ["gold", "stein"]:
		for f in FishingGame.FISH:
			if f.id == id:
				mg.fish = f
		mg._land_fish()
		await _sec(0.5)
		await _shot("fish_catch_" + id)
		mg._continue()
	mg.hour_override = 23
	mg._to_ready()
	await _sec(0.3)
	await _shot("fish_night")
	print("COZY done")
	get_tree().quit()

func _sec(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
