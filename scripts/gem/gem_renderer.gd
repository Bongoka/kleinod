class_name GemRenderer
extends Node2D
## Zeichnet einen Edelstein aus 360 Radien mit Facetten-Licht.
## Flache Schliffkanten haben dieselbe Ausrichtung -> gleiche Helligkeit -> sichtbare Facetten.
## Ungeschliffene Bereiche wirken als raue Kruste (Shader), geschliffene als Kristall mit Tiefe.
## quality (0..1) sagt, wie nah der Stein an der Zielform ist: je näher, desto klarer, tiefer und
## funkelnder wird er (Shader und Schein hinter dem Stein).

const STEP := 3
const LIGHT := Vector2(-0.55, -0.83)
const SHADER := preload("res://shaders/gem.gdshader")
## Fake-3D: Höhe der Tafel über dem Rundist und Tiefe der Flanke (relativ zum mittleren Radius).
const TABLE_H := 0.2
const SIDE_D := 0.3
const SIDE_IN := 0.97

var r: Array = []
var mask: Array = []
var color := Color.RED
var rot_deg := 0.0
var unit_scale := 1.0          ## Pixel pro Stein-Einheit
var polish_all := 0.0          ## 1 = alles poliert darstellen (fertige Steine)
var edge_glow := 1.0
var quality := 0.0             ## 0..1: Nähe zur Zielform (Glanz, Tiefe, Feuer)
var facet_n := 8               ## Facettenzahl der Zielform (Muster im Inneren)
var hue_play := 0.08           ## Farbspiel im Inneren (Opal hoch)
## Fake-3D: wohin die Oberseite kippt (Bogenmaß, etwa bis 0,3). Kippt Umriss, Licht und Blick ins Innere.
## Nur für fertige Steine – beim Schleifen bleibt der Stein flach, damit Winkel lesbar bleiben.
var tilt := Vector2.ZERO

var _mat: ShaderMaterial
var _lines: Node2D
var _halo: Node2D
var _mean_r := 100.0
var _cut_frac := 0.0

func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat
	_halo = Node2D.new()
	_halo.show_behind_parent = true
	var hm := CanvasItemMaterial.new()
	hm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo.material = hm
	_halo.draw.connect(_draw_halo)
	add_child(_halo)
	_lines = Node2D.new()
	_lines.draw.connect(_draw_lines)
	add_child(_lines)

## Steinart und Zielform übernehmen; fertige Steine bekommen ihre Qualität aus der Bewertung.
func configure(st: Dictionary) -> void:
	hue_play = 1.0 if st.get("type", "") == "opal" else 0.08
	var sh: Dictionary = Data.shape_of(st) if st.has("grade") else {}
	if sh.has("facets"):
		facet_n = sh.facets.size()
	if st.has("q"):
		quality = quality_of(st)

## Sichtbare Qualität aus der Formabweichung (rms relativ zum Innenradius) und dem Anteil roher Stellen.
## Wächst sanft: grob geschliffen ~0.3, ordentlich ~0.6, nahezu perfekt ~1.
static func quality_from(rms: float, crust: float) -> float:
	var q := pow(clampf(1.0 - rms / 0.2, 0.0, 1.0), 1.5)
	return q * pow(clampf(1.0 - crust, 0.0, 1.0), 0.7)

## Qualität eines fertigen Steins (gespeichert als "vq"; ältere Spielstände: aus der Formwertung).
static func quality_of(gem: Dictionary) -> float:
	var q: float
	if gem.has("vq"):
		q = float(gem.vq)
	else:
		q = quality_from((1.0 - float(gem.get("s", 0.0))) * GemEval.SHAPE_TOL, 0.0)
		q = minf(1.0, q + 0.05 * int(gem.get("rarity", 0)))
	if gem.get("glanz", false):
		q = minf(1.0, q + 0.08)
	return q

func set_quality(v: float) -> void:
	quality = v
	_mat.set_shader_parameter("quality", v)
	_halo.queue_redraw()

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

## Punkt in Höhe z (Pixel, + zum Betrachter) so zeichnen, wie er beim gekippten Stein erscheint.
func _proj(p: Vector2, z: float) -> Vector2:
	var th := tilt.length()
	if th < 0.0001:
		return p
	var d := tilt / th
	var along := p.dot(d)
	return p - d * along * (1.0 - cos(th)) + d * z * sin(th)

func _draw() -> void:
	if r.is_empty():
		return
	var outer := _outer()
	var n := outer.size()
	var mean := 0.0
	for v in r:
		mean += float(v)
	_mean_r = maxf(1.0, mean / r.size())
	var zt := TABLE_H * _mean_r * unit_scale
	var zs := -SIDE_D * _mean_r * unit_scale
	var th := tilt.length()
	var tdir := tilt / th if th > 0.0001 else Vector2.ZERO
	_mat.set_shader_parameter("tilt", tilt)
	_mat.set_shader_parameter("px_scale", unit_scale)
	_mat.set_shader_parameter("polish_all", polish_all)
	_mat.set_shader_parameter("rot", deg_to_rad(rot_deg))
	_mat.set_shader_parameter("base_col", color)
	_mat.set_shader_parameter("radius", _mean_r)
	_mat.set_shader_parameter("quality", quality)
	_mat.set_shader_parameter("facets", float(facet_n))
	_mat.set_shader_parameter("hue_play", hue_play)
	# Farbe kommt aus dem Shader; die Ecken tragen nur Lage-Daten (UV, siehe gem.gdshader).
	var white := Color.WHITE
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var cut_sum := 0.0
	for i in n:
		cut_sum += _cut(i * STEP)
	var table_cut := cut_sum / n
	_cut_frac = table_cut
	# Flanke: nur beim Kippen sichtbar (die Seiten, die vom Kipp-Ziel weg zeigen). Zuerst zeichnen,
	# Krone und Tafel liegen darüber.
	if th > 0.005:
		for i in n:
			var p0 := outer[i]
			var p1 := outer[(i + 1) % n]
			var nrm := _seg_normal(p0, p1)
			if nrm.dot(tdir) > -0.02:
				continue
			var qa := posmod(roundi(fposmod(nrm.angle(), TAU) / TAU * 256.0), 256)
			var cut := _cut(i * STEP)
			var base := pts.size()
			pts.append_array(PackedVector2Array([_proj(p0, 0.0), _proj(p1, 0.0), _proj(p1 * SIDE_IN, zs), _proj(p0 * SIDE_IN, zs)]))
			cols.append_array(PackedColorArray([white, white, white, white]))
			var v_top := 1000.0 + 2.0 * qa + 0.001
			var v_bot := v_top + 0.997
			uvs.append_array(PackedVector2Array([Vector2(cut, v_top), Vector2(cut, v_top), Vector2(cut, v_bot), Vector2(cut, v_bot)]))
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	# Tafel (innere Fläche): Fächer um eine leicht versetzte Mitte, t = 0 Mitte .. 1 Rand
	var center_i := pts.size()
	pts.append(_proj(Vector2(-0.048, -0.06) * _mean_r * unit_scale, zt))
	cols.append(white)
	uvs.append(Vector2(table_cut, -1.0))
	for i in n:
		pts.append(_proj(outer[i] * 0.55, zt))
		cols.append(white)
		uvs.append(Vector2(table_cut, -1.998))
	for i in n:
		idx.append_array(PackedInt32Array([center_i, center_i + 1 + i, center_i + 1 + (i + 1) % n]))
	# Krone: pro Segment zwei Dreiecke. Die Richtung der Kanten-Normale geht als Zahl an den Shader
	# (flache Schliffkanten -> gleiche Richtung -> gleiche Spiegelung -> sichtbare Facetten).
	for i in n:
		var j := (i + 1) % n
		var p0 := outer[i]
		var p1 := outer[j]
		var nrm := _seg_normal(p0, p1)
		var qa := posmod(roundi(fposmod(nrm.angle(), TAU) / TAU * 256.0), 256)
		var cut := _cut(i * STEP)
		var base := pts.size()
		pts.append_array(PackedVector2Array([_proj(p0 * 0.55, zt), _proj(p0, 0.0), _proj(p1, 0.0), _proj(p1 * 0.55, zt)]))
		cols.append_array(PackedColorArray([white, white, white, white]))
		var v_in := 2.0 * qa + 0.001
		var v_out := v_in + 0.997
		uvs.append_array(PackedVector2Array([Vector2(cut, v_in), Vector2(cut, v_out), Vector2(cut, v_out), Vector2(cut, v_in)]))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols, uvs)
	_lines.queue_redraw()
	_halo.queue_redraw()

func _seg_normal(p0: Vector2, p1: Vector2) -> Vector2:
	var e := p1 - p0
	var nrm := Vector2(e.y, -e.x).normalized()
	if nrm.dot((p0 + p1) * 0.5) < 0:
		nrm = -nrm
	return nrm

## Weicher Schein hinter guten Steinen (additiv), wächst mit der Qualität.
func _draw_halo() -> void:
	if r.is_empty():
		return
	var cut := maxf(_cut_frac, polish_all)
	var a := quality * quality * cut * 0.42
	if a < 0.01:
		return
	var rad := UI.radial_tex()
	var rr := _mean_r * unit_scale
	var glow := color.lerp(Color.WHITE, 0.25)
	_halo.draw_texture_rect(rad, Rect2(Vector2(-rr, -rr) * 1.75, Vector2(rr, rr) * 3.5), false, Color(glow, a * 0.55))
	_halo.draw_texture_rect(rad, Rect2(Vector2(-rr, -rr) * 1.2, Vector2(rr, rr) * 2.4), false, Color(glow, a * 0.5))

func _edge_cut(i: int, n: int) -> bool:
	return _cut(i * STEP) > 0 and _cut(((i + 1) % n) * STEP) > 0

## Kanten: Facettengrenzen, polierte Kanten hell, Umriss dunkel (ohne Shader).
func _draw_lines() -> void:
	if r.is_empty():
		return
	var eg := edge_glow * (0.7 + 0.6 * quality)
	var flat := _outer()
	var n := flat.size()
	var zt := TABLE_H * _mean_r * unit_scale
	var zs := -SIDE_D * _mean_r * unit_scale
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for p in flat:
		outer.append(_proj(p, 0.0))
		inner.append(_proj(p * 0.55, zt))
	# Unterkante der sichtbaren Flanke (dunkel) und der Rundist darüber (hell)
	var th := tilt.length()
	if th > 0.005:
		var tdir := tilt / th
		for i in n:
			var p0 := flat[i]
			var p1 := flat[(i + 1) % n]
			if _seg_normal(p0, p1).dot(tdir) <= -0.02:
				_lines.draw_line(_proj(p0 * SIDE_IN, zs), _proj(p1 * SIDE_IN, zs), Color(0.06, 0.05, 0.1, 0.6), 1.6, true)
	var prev_n := Vector2.ZERO
	for i in n + 1:
		var a := outer[i % n]
		var b := outer[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x).normalized()
		if i > 0 and nrm.dot(prev_n) < 0.985 and (_cut(i * STEP) > 0 or polish_all > 0):
			_lines.draw_line(a, inner[i % n], Color(1, 1, 1, 0.22 * eg), 1.2, true)
		prev_n = nrm
	inner.append(inner[0])
	_lines.draw_polyline(inner, Color(1, 1, 1, 0.18 * eg), 1.2, true)
	# Polierte Außenkante: zusammenhängende Stücke als eine Linie (sonst wirkt sie gestrichelt)
	var edge_col := Color(1, 1, 1, 0.6 * eg)
	var start := -1
	for i in n:
		if not _edge_cut(i, n):
			start = i
			break
	if start == -1:
		var loop := outer.duplicate()
		loop.append(outer[0])
		_lines.draw_polyline(loop, edge_col, 2.2, true)
	else:
		var run := PackedVector2Array()
		for k in range(1, n + 1):
			var i := (start + k) % n
			if _edge_cut(i, n):
				if run.is_empty():
					run.append(outer[i])
				run.append(outer[(i + 1) % n])
			elif run.size() > 1:
				_lines.draw_polyline(run, edge_col, 2.2, true)
				run = PackedVector2Array()
		if run.size() > 1:
			_lines.draw_polyline(run, edge_col, 2.2, true)
	var closed := outer.duplicate()
	closed.append(outer[0])
	_lines.draw_polyline(closed, Color(0.06, 0.05, 0.1, 0.55), 1.6, true)
