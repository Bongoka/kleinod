extends Node
## Screenshots der Werkstatt-Minispiele: Menü, Anleitung, laufendes Spiel (mit kleinem Bot), Ergebnis.
## Start: Godot_v4.7.2-stable_win64_console.exe --path . res://tests/mini_shot.tscn -- <ordner> [id ...] [tier=2]

var out_dir := "user://mini"
var main: Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.reset()
	Game.s.flags.intro = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _frames(10)
	main._panel_workshop()
	await _seconds(0.6)
	await _shot("00_menu")
	var ids := []
	var tier := 2
	for a in args.slice(1):
		if a.begins_with("tier="):
			tier = int(a.substr(5))
		else:
			ids.append(a)
	if ids.is_empty():
		for m in Minis.LIST:
			if m.script != "":
				ids.append(m.id)
	for id in ids:
		main._open_mini(id)
		await _frames(3)
		var mg: MiniGame = main._layer.get_child(main._layer.get_child_count() - 1)
		await _seconds(0.4)
		await _shot(id + "_1_intro")
		mg.tier = tier
		mg.start()
		var t := 0.0
		var shot_at := [3.0, 7.0]
		var limit := 60.0 if id in ["schmieden", "abschrecken", "braeu"] else (30.0 if mg.cozy else 9.0)
		if mg.cozy:
			shot_at = [3.0, 8.0, 14.0, 20.0, 26.0]
		while t < limit and mg.state != "result":
			if mg.has_method("bot"):
				mg.bot(0.05)
			await _seconds(0.05)
			t += 0.05
			if not shot_at.is_empty() and t >= shot_at[0]:
				shot_at.pop_front()
				await _shot("%s_2_play_%d" % [id, roundi(t)])
		if mg.cozy:
			if mg.has_method("_show_book"):
				mg._show_book()
			await _seconds(0.4)
			await _shot(id + "_4_book")
		elif mg.state == "play":
			mg.finish(0.81, ["(Test: vorzeitig beendet)"])
		await _seconds(0.5)
		await _shot(id + "_3_result")
		print("MINI ", id, " score ", mg.last_score)
		mg._on_back()
		mg._on_back()
		await _frames(3)
	print("MINI done")
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
