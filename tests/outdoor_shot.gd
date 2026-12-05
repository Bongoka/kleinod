extends Node
## Draußen: Bäume fällen (zu schwache Axt, echte Ausbeute) und Erz abbauen (geduldig vs. wuchtig).
## Start: Godot_v4.7.2-stable_win64_console.exe --path . res://tests/outdoor_shot.tscn -- <ordner>

var out := "user://outdoor"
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
	# ---------- Eiche mit Steinaxt: prallt ab
	main._open_node({"kind": "tree", "wood": "eiche"})
	await _sec(0.3)
	var cg: ChopGame = _top()
	for i in 3:
		cg._chop()
		await _sec(0.15)
	await _shot("chop_too_weak")
	print("CHOP weak hp=", cg.hp, " / ", cg.hp_max)
	main._close()
	# ---------- mit Eisenaxt fällen
	Game.s.axe = 2
	main._open_node({"kind": "tree", "wood": "eiche"})
	await _sec(0.3)
	cg = _top()
	var t := 0.0
	var shot_mid := false
	while t < 20.0 and not cg._fell_done:
		cg.bot(0.05)
		await _sec(0.05)
		t += 0.05
		if not shot_mid and cg._fall >= 0.6:
			shot_mid = true
			await _shot("chop_falling")
	await _sec(2.5)
	await _shot("chop_done")
	cg._on_back()
	print("CHOP eiche felled in ", snappedf(t, 0.1), "s hits=", cg.hits, " mats eiche=", Game.s.mats.eiche)
	# ---------- Erz: geduldig (Bot) und wuchtig (immer volle Kraft)
	for mode in ["geduldig", "wuchtig"]:
		var e0: int = int(Game.s.mats.silber)
		var s0: int = Game.s.stones.size()
		main._open_node({"kind": "silber", "zone": "B", "gt": "saphir"})
		await _sec(0.3)
		var mg: MineGame = _top()
		seed(7)
		mg._begin()
		t = 0.0
		var shots := 0
		while t < 240.0 and not mg._done:
			if mode == "geduldig":
				mg.bot(0.05)
			else:
				var at := mg._find_impact()
				if at.x >= 0:
					mg.aim = mg._cell_center(at)
					mg._strike(1.0)
			await _sec(0.05)
			t += 0.05 if mode == "geduldig" else 1.3
			if mode == "geduldig" and shots == 0 and t > 10.0:
				shots = 1
				mg.aim = mg._cell_center(mg._find_impact())
				mg.charging = true
				mg.power = 0.8
				await _sec(0.1)
				await _shot("mine_preview")
				mg.charging = false
				mg.power = 0.0
		await _sec(1.5)
		await _shot("mine_done_" + mode)
		print("MINE ", mode, " zeit~", snappedf(mg.play_t if mode == "geduldig" else t, 0.1), "s erz=", mg.ore, " -> +", int(Game.s.mats.silber) - e0,
			" (nach Weiter) steine=", mg.got.size(), " zersprungen=", mg.broken)
		mg._on_back()
		await _sec(0.2)
		print("   mats silber=", Game.s.mats.silber, " rohsteine +", Game.s.stones.size() - s0)
	print("OUTDOOR done")
	get_tree().quit()

func _top() -> Node:
	return main._layer.get_child(main._layer.get_child_count() - 1)

func _sec(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
