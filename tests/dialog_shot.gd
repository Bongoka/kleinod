extends Node
## Dialog-Test: läuft zu jeder Figur, führt das Gespräch (klickt sich durch, wählt Antworten)
## und macht Screenshots. Start:
## Godot_v4.7.2-stable_win64_console.exe --path . res://tests/dialog_shot.tscn -- <ordner>

var out := "user://dialog"
var main: Node
var shots := 0

func _ready() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.reset()
	Game.s.flags.intro = true
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _sec(0.8)
	var npcs: NpcLayer = main.npcs
	for n in npcs.npcs:
		print("NPC ", n.id, " bei ", n.pos)
	await _shot("village_overview")
	var seen := {}
	for n in npcs.npcs:
		assert(not seen.has(n.id), "Figur doppelt: " + n.id)
		seen[n.id] = true
	print("Figuren: ", seen.keys(), " Laufgruppe: ", main.world._party_sprites.size())
	for id in ["fuchs", "kroete", "hahn", "eule", "baer", "rabe"]:
		await _talk(id, id == "fuchs")
	# zweites Mal: Plauderei statt Begrüßung
	await _talk("kroete", false)
	print("Stones: ", Game.s.stones.size(), " Fichte: ", Game.s.mats.fichte, " Flags: ", Game.s.flags.keys())
	print("FERTIG")
	get_tree().quit()

func _npc(id: String) -> Dictionary:
	for n in main.npcs.npcs:
		if n.id == id:
			return n
	return {}

func _talk(id: String, detail: bool) -> void:
	var w: World = main.world
	var n := _npc(id)
	w.player.pos = n.pos + Vector2(-1.1, 0.25)
	w.player.trail.clear()
	w._cam.position = w.player.pos * World.TS
	w._cam.reset_smoothing()
	await _sec(0.4)
	if detail:
		await _shot("near_" + id)
	var t0 := Time.get_ticks_usec()
	main.npcs.talk(n)
	print(id, ": Start ", (Time.get_ticks_usec() - t0) / 1000.0, " ms")
	var box: DialogBox = main.npcs._box
	await _sec(1.3)
	await _shot("talk_" + id)
	var guard := 0
	while is_instance_valid(box) and guard < 200:
		guard += 1
		match box._state:
			"typing":
				await _sec(0.15)
			"wait":
				if detail and guard < 40:
					await _shot("line_%s_%d" % [id, guard])
				box._confirm()
				await _sec(0.5)
			"choice":
				await _sec(0.3)
				box._move_choice(1)
				await _sec(0.15)
				await _shot("choice_" + id)
				box._block = 0.0
				box._confirm()
				await _sec(0.5)
			"banner":
				await _sec(0.4)
				await _shot("gift_" + id)
				box._block = 0.0
				box._confirm()
				await _sec(0.3)
			_:
				await _sec(0.1)
	await _sec(0.6)

func _sec(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	shots += 1
	get_viewport().get_texture().get_image().save_png(out.path_join("%02d_%s.png" % [shots, name]))
