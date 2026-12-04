extends Node
func _ready() -> void:
	var main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	main._panel_grind()
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("SHOT stones=", Game.s.stones.size())
	get_tree().quit()
