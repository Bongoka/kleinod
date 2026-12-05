extends Node
## Rechentest der Bewertung: simuliert verschiedene Schleifer auf zufälligen Rohsteinen.
## Start: Godot_..._console.exe --headless --path . res://tests/eval_test.tscn

func _cut_shape(rough: Array, shape: Dictionary, rot: float, s: float, t: Vector2, depth_err: Array, ang_err: Array) -> Array:
	var r := rough.duplicate()
	var mask := []
	mask.resize(360)
	mask.fill(0)
	var i := 0
	for f in shape.facets:
		var phi: float = f[0] + rot + ang_err[i]
		var nrm := Vector2(cos(deg_to_rad(phi)), sin(deg_to_rad(phi)))
		var h: float = (s * f[1] + t.dot(nrm)) * (1.0 + depth_err[i])
		Data.apply_cut(r, mask, fposmod(phi, 360.0), h)
		i += 1
	return [r, mask]

func _run(label: String, rough: Array, shape: Dictionary, mx: Dictionary, scale_k: float, dsig: float, asig: float, rng: RandomNumberGenerator) -> void:
	var de := []
	var ae := []
	for f in shape.facets:
		de.append(rng.randfn(0.0, dsig))
		ae.append(rng.randfn(0.0, asig))
	var rot: float = mx.rot + (rng.randf_range(-20, 20) if scale_k < 0.8 else 0.0)
	var res := _cut_shape(rough, shape, rot, mx.s * scale_k, mx.t * scale_k, de, ae)
	var t0 := Time.get_ticks_msec()
	var ev := GemEval.evaluate(res[0], rough, res[1], shape)
	print("  %-34s form %5.1f%%  groesse %5.1f%%  gesamt %5.1f%%  %-12s rms %.4f iou %.4f  (%d ms)" % [label, ev.shape * 100, ev.size * 100, ev.total * 100, Data.RARITIES[ev.rarity].name, ev.fit.rms, ev.fit.iou, Time.get_ticks_msec() - t0])

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for grade in [1, 2, 3]:
		for n in 2:
			var g := Data.gen_rough(grade, 1000 + grade * 31 + n * 7)
			var shape: Dictionary = Data.SHAPES[g.shape]
			var t0 := Time.get_ticks_msec()
			var mx := GemEval.max_fit(g.R, shape)
			print("%s  Rohstein %d: max s=%.1f rot=%.1f t=%s  (%d ms)" % [shape.name, n, mx.s, mx.rot, mx.t, Time.get_ticks_msec() - t0])
			var ev0 := GemEval.evaluate(g.R, g.R, [], shape)
			print("  %-34s form %5.1f%%  groesse %5.1f%%  gesamt %5.1f%%" % ["unberuehrt", ev0.shape * 100, ev0.size * 100, ev0.total * 100])
			_run("perfekt", g.R, shape, mx, 1.0, 0.0, 0.0, rng)
			_run("perfekt, 90% Masstab", g.R, shape, mx, 0.9, 0.0, 0.0, rng)
			_run("perfekt, 75%, gedreht", g.R, shape, mx, 0.75, 0.0, 0.0, rng)
			_run("perfekt, 75% Masstab", g.R, shape, mx, 0.75, 0.0, 0.0, rng)
			_run("Meister (Tiefe 1%, Winkel 0.7)", g.R, shape, mx, 0.95, 0.01, 0.7, rng)
			_run("gut (Tiefe 2.5%, Winkel 2)", g.R, shape, mx, 0.9, 0.025, 2.0, rng)
			_run("mittel (Tiefe 5%, Winkel 4)", g.R, shape, mx, 0.85, 0.05, 4.0, rng)
			_run("schlampig (Tiefe 10%, Winkel 8)", g.R, shape, mx, 0.8, 0.1, 8.0, rng)
	get_tree().quit()
