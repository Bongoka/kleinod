extends Node
## Misst, wie gleichmäßig die Begleiter dem Spieler folgen (Schritt pro Bild).
func _ready() -> void:
	Game.new_game()
	Game.s.flags.intro = true
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var w: World = main.world
	var center: Vector2 = w.player.pos + Vector2(0, 2)
	var last: Array = []
	var steps: Array = [[], [], [], []]
	for f in 240:
		var a := f / 60.0 * 1.6
		w.player.pos = center + Vector2(cos(a), sin(a)) * 2.0
		w.player.moving = true
		await get_tree().process_frame
		var now: Array = []
		for s in w._party_sprites:
			now.append(s.position)
		if f > 60 and not last.is_empty():
			for i in 4:
				steps[i].append(now[i].distance_to(last[i]))
		last = now
	for i in 4:
		var mx := 0.0
		var mn := 1e9
		var sum := 0.0
		for v in steps[i]:
			mx = maxf(mx, v)
			mn = minf(mn, v)
			sum += v
		print("FOLLOW %d  min %.2f  mittel %.2f  max %.2f px/Bild" % [i, mn, sum / steps[i].size(), mx])
	get_tree().quit()
