extends Node
## Rauchtest: spielt Schleifen, Heim und einen Kampf automatisch durch und macht Screenshots.
## Start:  Godot_v4.7.2-stable_win64_console.exe --path . res://tests/smoke.tscn -- <ausgabeordner>
## Nutzt einen eigenen Spielstand (kleinod_test.json), der echte bleibt unberührt.

var out_dir := "user://smoke"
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
	await _shot("01_world")
	# Welt: ein paar Schritte nach rechts laufen
	main.world.player.pos = Vector2(30.5, 20.5)
	await _frames(20)
	await _shot("02_forest")
	main.world.player.pos = World.SPAWN
	# Schleiferei
	main._open_building("grind")
	await _frames(5)
	await _shot("03_grind_list")
	var st: Dictionary = Game.s.stones[0]
	main._open_grind(st)
	await _frames(5)
	var bench: GrindBench = main._layer.get_child(main._layer.get_child_count() - 1)
	await _shot("04_bench_start")
	# Naiv schleifen: jede Seite der Zielform kurz anschleifen
	for f in bench.shape.facets:
		bench.alpha = 90.0 - float(f[0])
		bench._btn_grind = true
		await _seconds(0.45)
		bench._btn_grind = false
		await _frames(2)
	await _shot("05_bench_ground")
	bench._finish()
	print("SMOKE grind form ", bench.ev.shape, " size ", bench.ev.size, " total ", bench.ev.total)
	await _seconds(12.0)
	await _shot("06_grind_result")
	var gem: Dictionary = Game.s.gems[0]
	# Heim + Stein einsetzen
	var w := Game.item_by_id(Game.s.equip["otter"].weapon)
	Game.socket_gem(w, gem.id)
	main._panel_home()
	await _frames(5)
	await _shot("07_home")
	# Kampf gegen Wespen
	var result := [""]
	main._fight(Data.roam_encounter("A", 3), func(r): result[0] = r)
	await _frames(5)
	var view: BattleView = main._layer.get_child(main._layer.get_child_count() - 1)
	Engine.time_scale = 3.0
	for i in 4:
		var e = view.b.alive_enemies()
		if not e.is_empty():
			view.b.cmd_attack(i, e[0])
	await _seconds(1.0)
	await _shot("08_battle")
	var t := 0.0
	var eng: BattleEngine = view.b
	while eng.done == "" and t < 40.0 and is_instance_valid(view):
		for i in 4:
			var h = eng.heroes[i]
			if not h.dead and h.cmd.t == "idle" and h.def.role != "Heilerin":
				var e = eng.alive_enemies()
				if not e.is_empty():
					view.b.cmd_attack(i, e[0])
		await _seconds(0.5)
		t += 0.5 * 3.0
	Engine.time_scale = 1.0
	print("SMOKE battle result ", eng.done, " after ", eng.t, "s")
	await _frames(5)
	await _shot("09_battle_end")
	# Boss-Briefing
	main._briefing(main.world.bosses[0])
	await _frames(5)
	await _shot("10_briefing")
	print("SMOKE done")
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
