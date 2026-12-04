class_name GemDraw
## Zeichnet einen Edelstein (360 Radien) auf ein beliebiges CanvasItem.
## Wird von der Schleifbank und den kleinen Stein-Symbolen benutzt.

## Punkte des Umrisses. scale = Pixel pro Schleif-Einheit, rot = Drehung in Grad.
static func outline(r: Array, center: Vector2, scale: float, rot_deg: float = 0.0, step: int = 2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rot := deg_to_rad(rot_deg)
	for i in range(0, 360, step):
		var a := deg_to_rad(i) + rot
		pts.append(center + Vector2(cos(a), sin(a)) * r[i] * scale)
	return pts

## Gefüllter Stein mit einfachem Facetten-Glanz.
static func draw_gem(ci: CanvasItem, r: Array, center: Vector2, scale: float, col: Color, rot_deg: float = 0.0,
		glow: bool = false, mask: Array = []) -> void:
	var rot := deg_to_rad(rot_deg)
	var pts := outline(r, center, scale, rot_deg, 2)
	if glow:
		for k in range(3, 0, -1):
			var g := PackedVector2Array()
			for p in pts:
				g.append(center + (p - center) * (1.0 + 0.035 * k))
			ci.draw_colored_polygon(g, Color(1.0, 0.85, 0.47, 0.12))
	ci.draw_colored_polygon(pts, col)
	# Glanz-Keile: hell/dunkel je nach Winkel
	var seg := 10
	for i in range(0, 360, seg):
		var a := deg_to_rad(i) + rot
		var b := deg_to_rad(i + seg) + rot
		var p1: Vector2 = center + Vector2(cos(a), sin(a)) * r[i] * scale
		var p2: Vector2 = center + Vector2(cos(b), sin(b)) * r[(i + seg) % 360] * scale
		var k := sin(deg_to_rad(i) * 2.0 + 0.8)
		var c := Color(1, 1, 1, 0.06 + k * 0.24) if k > 0 else Color(0, 0, 0.16, -k * 0.2)
		ci.draw_colored_polygon(PackedVector2Array([center, p1, p2]), c)
	# Innerer Lichtpunkt
	ci.draw_circle(center + Vector2(-0.25, -0.3) * HT_SCALE(scale), 6.0 * scale, Color(1, 1, 1, 0.35))
	# Frisch geschliffene Kanten hell markieren
	if not mask.is_empty():
		for i in 360:
			var j := (i + 1) % 360
			if mask[i] and mask[j]:
				var a := deg_to_rad(i) + rot
				var b := deg_to_rad(j) + rot
				ci.draw_line(center + Vector2(cos(a), sin(a)) * r[i] * scale,
					center + Vector2(cos(b), sin(b)) * r[j] * scale, Color(1, 1, 1, 0.85), 3.0)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(0.08, 0.12, 0.16, 0.6), 1.4, true)

static func HT_SCALE(scale: float) -> float:
	return Data.HT * scale
