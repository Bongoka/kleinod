class_name GemEval
## Bewertung eines geschliffenen Steins. Reine Rechnung, keine Grafik.
##
## Form:  Wie genau trifft der Stein die Zielform? Drehung, Lage und Größe spielen keine Rolle.
##        Die Zielform wird so gelegt, dass sie am besten passt (gleiche Fläche, gleicher Schwerpunkt,
##        beste Drehung). Gemessen wird die mittlere Abweichung des Umrisses.
## Größe: Wie groß ist der Stein im Vergleich zum größten Stein dieser Form,
##        der aus genau diesem Rohstein überhaupt herauszuholen gewesen wäre?
##
## Eine Zielform ist eine Liste von Facetten [Richtung in Grad, Abstand von der Mitte].

## So viel mittlere Abweichung (relativ zum Innenradius) bringt die Formwertung auf 0.
const SHAPE_TOL := 0.10
## Abzug für rohe Stellen: Anteil ungeschliffener Umriss × CRUST_K (relativ zur Formwertung).
const CRUST_K := 2.0
## Karat pro Flächeneinheit (nur zur Anzeige).
const CT_PER_AREA := 1.0 / 2400.0

# ---------------------------------------------------------------- Grundbausteine

## Radien (360, einer pro Grad) einer Zielform: gedreht um rot, skaliert mit s, verschoben um t.
## Die Mitte (0,0) muss in der Form liegen.
static func radial(facets: Array, rot: float, s: float, t: Vector2 = Vector2.ZERO) -> PackedFloat32Array:
	var phis := PackedFloat32Array()
	var hs := PackedFloat32Array()
	for f in facets:
		var phi: float = f[0] + rot
		var nrm := Vector2(cos(deg_to_rad(phi)), sin(deg_to_rad(phi)))
		phis.append(phi)
		hs.append(s * f[1] + t.dot(nrm))
	var out := PackedFloat32Array()
	out.resize(360)
	for i in 360:
		var best := 1.0e9
		for k in phis.size():
			var c := cos(deg_to_rad(i - phis[k]))
			if c > 0.02:
				best = minf(best, hs[k] / c)
		out[i] = best
	return out

## Fläche einer Form aus Radien pro Grad.
static func area(r) -> float:
	var a := 0.0
	var dth := deg_to_rad(1.0)
	for i in 360:
		var r0: float = r[i]
		var r1: float = r[(i + 1) % 360]
		a += 0.5 * r0 * r1 * sin(dth)
	return a

static func points(r, center: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 360:
		var a := deg_to_rad(i)
		p.append(center + Vector2(cos(a), sin(a)) * float(r[i]))
	return p

## Schwerpunkt eines geschlossenen Polygons.
static func centroid(p: PackedVector2Array) -> Vector2:
	var a := 0.0
	var c := Vector2.ZERO
	for i in p.size():
		var p0 := p[i]
		var p1 := p[(i + 1) % p.size()]
		var cr := p0.cross(p1)
		a += cr
		c += (p0 + p1) * cr
	if absf(a) < 1e-6:
		return Vector2.ZERO
	return c / (3.0 * a)

## Radien pro Grad um einen anderen Mittelpunkt (Strahl schneidet den Umriss).
static func radial_about(p: PackedVector2Array, c: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(360)
	var n := p.size()
	for j in 360:
		var a := deg_to_rad(j)
		var d := Vector2(cos(a), sin(a))
		var best := 0.0
		for i in n:
			var p0 := p[i] - c
			var e := p[(i + 1) % n] - p[i]
			var den := d.cross(e)
			if absf(den) < 1e-9:
				continue
			var tt := p0.cross(e) / den     # Abstand entlang des Strahls
			var u := p0.cross(d) / den      # Lage auf der Kante (0..1)
			if tt > 0.0 and u >= -0.001 and u <= 1.001 and tt > best:
				best = tt
		out[j] = best
	return out

## Ecken einer Zielform (Facetten müssen nach Richtung sortiert sein).
static func vertices(facets: Array, rot: float, s: float, t: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := facets.size()
	for k in n:
		var a: Array = facets[k]
		var b: Array = facets[(k + 1) % n]
		var n1 := Vector2.from_angle(deg_to_rad(float(a[0]) + rot))
		var n2 := Vector2.from_angle(deg_to_rad(float(b[0]) + rot))
		var h1: float = s * float(a[1]) + t.dot(n1)
		var h2: float = s * float(b[1]) + t.dot(n2)
		var det := n1.x * n2.y - n1.y * n2.x
		out.append(Vector2((h1 * n2.y - n1.y * h2) / det, (n1.x * h2 - h1 * n2.x) / det))
	return out

static func ang_diff(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0

# ---------------------------------------------------------------- Größter möglicher Stein

## Größter Maßstab s, bei dem die Zielform (gedreht um rot, verschoben um t) ganz im Rohstein liegt.
## Für jede Richtung muss eine Facette den Rohstein dort noch "abschneiden".
static func _fit_scale(rough, facets: Array, rot: float, t: Vector2) -> float:
	var k_n := facets.size()
	var nrm: Array = []
	var td := PackedFloat32Array()
	for f in facets:
		var phi := deg_to_rad(float(f[0]) + rot)
		var v := Vector2(cos(phi), sin(phi))
		nrm.append(phi)
		td.append(t.dot(v))
	var s := 1.0e9
	for i in 360:
		var ri: float = rough[i]
		var a := deg_to_rad(i)
		var best := -1.0e9
		for k in k_n:
			var c := cos(a - nrm[k])
			if c > 0.02:
				best = maxf(best, (ri * c - td[k]) / float(facets[k][1]))
		s = minf(s, best)
	# Die Mitte muss in der Form bleiben (sonst kann die Schleifscheibe sie nicht formen).
	for k in k_n:
		if s * float(facets[k][1]) + td[k] <= 1.0:
			return 0.0
	return s

## Sucht Drehung und Lage für den größtmöglichen Stein. Gibt {s, rot, t, area} zurück.
static func max_fit(rough, shape: Dictionary) -> Dictionary:
	var facets: Array = shape.facets
	var sym: float = shape.sym
	var cands: Array = []
	var rot := 0.0
	while rot < sym:
		cands.append([_fit_scale(rough, facets, rot, Vector2.ZERO), rot])
		rot += 3.0
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var best := {"s": 0.0, "rot": 0.0, "t": Vector2.ZERO}
	for c in cands.slice(0, 3):
		var cur := {"s": c[0], "rot": c[1], "t": Vector2.ZERO}
		var step_r := 3.0
		var step_t := 8.0
		while step_t > 0.2:
			var improved := false
			for d in [[step_r, 0, 0], [-step_r, 0, 0], [0, step_t, 0], [0, -step_t, 0], [0, 0, step_t], [0, 0, -step_t]]:
				var nr: float = cur.rot + d[0]
				var nt: Vector2 = cur.t + Vector2(d[1], d[2])
				var ns := _fit_scale(rough, facets, nr, nt)
				if ns > cur.s + 1e-4:
					cur = {"s": ns, "rot": nr, "t": nt}
					improved = true
			if not improved:
				step_r *= 0.5
				step_t *= 0.5
		if cur.s > best.s:
			best = cur
	best["area"] = area(radial(facets, best.rot, best.s, best.t))
	return best

# ---------------------------------------------------------------- Formtreue

## Legt die Zielform bestmöglich über den fertigen Stein.
## Gibt Lage, Drehung, Maßstab, Abweichung pro Grad und pro Facette zurück.
static func shape_fit(r, shape: Dictionary) -> Dictionary:
	var facets: Array = shape.facets
	var sym: float = shape.sym
	var pts := points(r)
	var c := centroid(pts)
	var a_final := area(r)
	var unit_area := area(radial(facets, 0.0, 1.0))
	var s := sqrt(a_final / unit_area)
	var f := radial_about(pts, c)
	var unit := radial(facets, 0.0, 1.0)
	# Beste Drehung: grob in 1°-Schritten, dann fein in 0.1°.
	var best_rot := 0.0
	var best_e := 1.0e18
	var rot := 0.0
	while rot < sym:
		var e := _sq_err(f, unit, s, rot)
		if e < best_e:
			best_e = e
			best_rot = rot
		rot += 1.0
	var lo := best_rot - 1.0
	var hi := best_rot + 1.0
	rot = lo
	while rot <= hi:
		var e := _sq_err(f, unit, s, rot)
		if e < best_e:
			best_e = e
			best_rot = rot
		rot += 0.1
	var t := radial(facets, best_rot, s)
	var dev := PackedFloat32Array()   # Abweichung pro Grad, relativ zum Innenradius: + Überstand, − zu tief
	dev.resize(360)
	var inr := s * _min_d(facets)
	var sum2 := 0.0
	var inter := 0.0
	var uni := 0.0
	for i in 360:
		var d := (f[i] - t[i]) / inr
		dev[i] = d
		sum2 += d * d
		inter += minf(f[i], t[i]) ** 2
		uni += maxf(f[i], t[i]) ** 2
	var rms := sqrt(sum2 / 360.0)
	# Pro Facette: mittlere Abweichung im Winkelbereich, in dem diese Facette die Form bildet.
	var per: Array = []
	for k in facets.size():
		per.append([0.0, 0])
	for i in 360:
		var k := _facet_at(facets, best_rot, s, i)
		per[k][0] += dev[i]
		per[k][1] += 1
	var facet_dev: Array = []
	for k in facets.size():
		facet_dev.append(per[k][0] / maxf(1, per[k][1]))
	return {"center": c, "rot": best_rot, "s": s, "area": a_final, "dev": dev, "rms": rms,
		"iou": inter / maxf(uni, 1e-6), "facet_dev": facet_dev, "target": t}

static func _sq_err(f: PackedFloat32Array, unit: PackedFloat32Array, s: float, rot: float) -> float:
	# unit ist die ungedrehte Form; gedreht um rot: Wert bei i ist unit(i - rot), linear interpoliert.
	var e := 0.0
	for i in 360:
		var x := fposmod(i - rot, 360.0)
		var i0 := int(x)
		var fr := x - i0
		var u := lerpf(unit[i0 % 360], unit[(i0 + 1) % 360], fr) * s
		var d := f[i] - u
		e += d * d
	return e

static func _min_d(facets: Array) -> float:
	var m := 1.0e9
	for f in facets:
		m = minf(m, f[1])
	return m

## Welche Facette bildet in Richtung i (Grad) den Umriss?
static func _facet_at(facets: Array, rot: float, s: float, i: int) -> int:
	var best := 1.0e9
	var bk := 0
	for k in facets.size():
		var c := cos(deg_to_rad(i - (float(facets[k][0]) + rot)))
		if c > 0.02:
			var v: float = s * float(facets[k][1]) / c
			if v < best:
				best = v
				bk = k
	return bk

# ---------------------------------------------------------------- Gesamtbewertung

## Bewertet den fertigen Stein r gegen den Rohstein rough. Alles drin, was die Auswertung braucht.
static func evaluate(r, rough, mask, shape: Dictionary) -> Dictionary:
	var fit := shape_fit(r, shape)
	var mx := max_fit(rough, shape)
	var shape_score := clampf(1.0 - fit.rms / SHAPE_TOL, 0.0, 1.0)
	var size_ratio := clampf(fit.area / maxf(mx.area, 1.0), 0.0, 1.0)
	var crust := 0.0
	if mask != null and not mask.is_empty():
		var n := 0
		for i in 360:
			if int(mask[i]) == 0:
				n += 1
		crust = n / 360.0
	# Rohe, ungeschliffene Stellen kosten Formpunkte: je Prozent Kruste zwei Prozent der Formwertung.
	var shape_raw := shape_score
	shape_score *= maxf(0.0, 1.0 - CRUST_K * crust)
	var total := pow(shape_score, 0.6) * pow(size_ratio, 0.4)
	return {"fit": fit, "max": mx, "shape": shape_score, "shape_raw": shape_raw,
		"crust_penalty": shape_raw - shape_score, "size": size_ratio, "crust": crust,
		"total": total, "ct": fit.area * CT_PER_AREA, "ct_max": mx.area * CT_PER_AREA,
		"rarity": Data.rarity_of(total)}
