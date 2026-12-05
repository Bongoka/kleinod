extends Node
## Hält "Schleifen" gedrückt und macht Bilder in Abständen.
func _ready() -> void:
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.new_game()
	var out: String = OS.get_cmdline_user_args()[0]
	var bench := GrindBench.new()
	bench.setup(Game.s.stones[0])
	add_child(bench)
	bench.alpha = 10.0
	await get_tree().create_timer(0.6).timeout
	bench._btn_grind = true
	for i in 5:
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(out + "/hold_%d.png" % i)
		print("HOLD ", i, " hh=", bench.hh, " minr=", bench.r.min())
	get_tree().quit()
