extends Node
## Screenshots vom Dorf: normale Ansicht an mehreren Stellen und Übersicht.
## Start: Godot_v4.7.2-stable_win64_console.exe --path . res://tests/village_shot.tscn -- <ordner>

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://village"
	DirAccess.make_dir_recursive_absolute(out)
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.reset()
	Game.s.flags.intro = true
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sec(0.6)
	await _shot(out, "v_spawn")
	var w: World = main.world
	w.active = false
	for p in [Vector2(5, 23), Vector2(8, 14), Vector2(17, 25)]:
		w.player.pos = p
		w._cam.position = p * World.TS
		w._cam.reset_smoothing()
		await _sec(0.4)
		await _shot(out, "v_%d_%d" % [p.x, p.y])
	w._cam.zoom = Vector2(0.62, 0.62)
	w.player.pos = Vector2(12, 20)
	w._cam.position = Vector2(12, 20) * World.TS
	w._cam.reset_smoothing()
	await _sec(0.5)
	await _shot(out, "v_overview")
	get_tree().quit()

func _sec(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
