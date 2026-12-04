class_name GemRenderer
extends Node2D
## Zeichnet einen Edelstein aus 360 Radien mit Facetten-Licht.
## Flache Schliffkanten haben dieselbe Ausrichtung -> gleiche Helligkeit -> sichtbare Facetten.
## Ungeschliffene Bereiche wirken als raue Kruste (Shader), geschliffene als poliertes Glas.

const STEP := 3
const LIGHT := Vector2(-0.55, -0.83)
const SHADER := preload("res://shaders/gem.gdshader")

var r: Array = []
var mask: Array = []
var color := Color.RED
var rot_deg := 0.0
var unit_scale := 1.0          ## Pixel pro Stein-Einheit
var polish_all := 0.0          ## 1 = alles poliert darstellen (fertige Steine)
var edge_glow := 1.0

var _mat: ShaderMaterial
var _lines: Node2D

func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat
	_lines = Node2D.new()
	_lines.draw.connect(_draw_lines)
	add_child(_lines)

func set_stone(radii: Array, col: Color, cut_mask: Array = []) -> void:
	r = radii
	color = col
	mask = cut_mask
	queue_redraw()

func set_sweep(v: float) -> void:
	_mat.set_shader_parameter("sweep", v)

func set_sparkle(v: float) -> void:
	_mat.set_shader_parameter("sparkle", v)

func refresh() -> void:
	queue_redraw()
	_lines.queue_redraw()

func _cut(i: int) -> float:
	if polish_all > 0.0:
		return 1.0
	if mask.is_empty():
		return 0.0
	return float(mask[i % 360])

func _outer() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rot := deg_to_rad(rot_deg)
	for i in range(0, 360, STEP):
		var a := deg_to_rad(i) + rot
		pts.append(Vector2(cos(a), sin(a)) * float(r[i]) * unit_scale)
	return pts

func _draw() -> void:
	if r.is_empty():
		return
	_mat.set_shader_parameter("px_scale", unit_scale)
	_mat.set_shader_parameter("polish_all", polish_all)
	_mat.set_shader_parameter("rot", deg_to_rad(rot_deg))
	var outer := _outer()
	var n := outer.size()
	var dark := color.darkened(0.6)
	var mid := color
	var light := color.lightened(0.55)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var cut_sum := 0.0
	for i in n:
		cut_sum += _cut(i * STEP)
	var table_cut := cut_sum / n
	# Tisch (innere Fläche): leicht heller zur Mitte
	var center_i := 0
	pts.append(Vector2(-0.08, -0.1) * 60.0 * unit_scale)
	cols.append(mid.lerp(light, 0.55))
	uvs.append(Vector2(table_cut, 0))
	for i in n:
		pts.append(outer[i] * 0.55)
		cols.append(mid.lerp(light, 0.18))
		uvs.append(Vector2(table_cut, 0))
	for i in n:
		idx.append_array(PackedInt32Array([center_i, 1 + i, 1 + (i + 1) % n]))
	# Krone: pro Segment zwei Dreiecke, Helligkeit aus Kanten-Normale
	for i in n:
		var j := (i + 1) % n
		var p0 := outer[i]
		var p1 := outer[j]
		var e := p1 - p0
		var nrm := Vector2(e.y, -e.x).normalized()
		if nrm.dot((p0 + p1) * 0.5) < 0:
			nrm = -nrm
		var lam := nrm.dot(LIGHT)
		var s := 0.5 + 0.5 * lam
		var cut := _cut(i * STEP)
		var c_a := dark.lerp(light, clampf(s, 0, 1))
		var c_b := dark.lerp(light, clampf(s * 0.65 + 0.12, 0, 1))
		var base := pts.size()
		pts.append_array(PackedVector2Array([p0 * 0.55, p0, p1, p1 * 0.55]))
		cols.append_array(PackedColorArray([c_b, c_a, c_a, c_b]))
		var uv := Vector2(cut, 0)
		uvs.append_array(PackedVector2Array([uv, uv, uv, uv]))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols, uvs)
	_lines.queue_redraw()

## Kanten: Facettengrenzen, polierte Kanten hell, Umriss dunkel (ohne Shader).
func _draw_lines() -> void:
	if r.is_empty():
		return
	var outer := _outer()
	var n := outer.size()
	var prev_n := Vector2.ZERO
	for i in n + 1:
		var a := outer[i % n]
		var b := outer[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x).normalized()
		if i > 0 and nrm.dot(prev_n) < 0.985 and (_cut(i * STEP) > 0 or polish_all > 0):
			_lines.draw_line(a, a * 0.55, Color(1, 1, 1, 0.22 * edge_glow), 1.2, true)
		prev_n = nrm
	var inner := PackedVector2Array()
	for p in outer:
		inner.append(p * 0.55)
	inner.append(inner[0])
	_lines.draw_polyline(inner, Color(1, 1, 1, 0.18 * edge_glow), 1.2, true)
	for i in n:
		var j := (i + 1) % n
		if _cut(i * STEP) > 0 and _cut(j * STEP) > 0:
			_lines.draw_line(outer[i], outer[j], Color(1, 1, 1, 0.75 * edge_glow), 2.5, true)
	var closed := outer.duplicate()
	closed.append(outer[0])
	_lines.draw_polyline(closed, Color(0.06, 0.05, 0.1, 0.55), 1.6, true)
