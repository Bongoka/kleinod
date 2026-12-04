extends Node
## Screenshots der Schleifbank: roh, gedreht, halb geschliffen.
func _ready() -> void:
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.new_game()
	var out: String = OS.get_cmdline_user_args()[0]
	var bench := GrindBench.new()
	bench.setup(Game.s.stones[0])
	add_child(bench)
	bench.alpha = 0.0
	await get_tree().create_timer(0.8).timeout
	_shot(out + "/gem_a.png")
	bench.alpha = 40.0
	await get_tree().create_timer(0.2).timeout
	_shot(out + "/gem_b.png")
	for i in 360:
		if i % 60 < 30: bench.mask[i] = 1
	bench._gem.set_stone(bench.r, bench._gem.color, bench.mask)
	await get_tree().create_timer(0.2).timeout
	_shot(out + "/gem_c.png")
	print("GEMSHOT ok")
	get_tree().quit()
func _shot(p: String) -> void:
	get_viewport().get_texture().get_image().save_png(p)
