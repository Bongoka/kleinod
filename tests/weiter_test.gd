extends Node
var got := false
func _ready() -> void:
	Game.SAVE_PATH = "user://kleinod_test.json"
	Game.new_game()
	var main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	main._open_grind(Game.s.stones[0])
	await get_tree().create_timer(0.5).timeout
	var bench: GrindBench = main._layer.get_child(main._layer.get_child_count() - 1)
	bench.finished.connect(func(_g): got = true)
	bench._finish()
	await get_tree().create_timer(5.0).timeout
	var btn: Button = null
	for b in bench.find_children("*", "Button", true, false):
		if b.text == "Weiter": btn = b
	print("BTN ", btn, " rect ", btn.get_global_rect() if btn else null)
	var p := btn.get_global_rect().get_center()
	for c in main.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(p):
			print("COVER ", c, " ", c.get_class(), " filter=", c.mouse_filter, " parent=", c.get_parent())
	p = get_viewport().get_final_transform() * p
	var hit = get_viewport().gui_get_hovered_control() if false else null
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = get_viewport().get_screen_transform() * get_viewport().get_canvas_transform() * p if false else p
		ev.global_position = ev.position
		get_viewport().push_input(ev)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	print("WEITER finished=", got, " grind_panel=", main._layer.get_child(main._layer.get_child_count()-1).find_children("*","Button",true,false).any(func(b): return b.text == "Schleifen"), " children=", main._layer.get_children())
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
