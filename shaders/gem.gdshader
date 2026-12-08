// Edelstein mit Tiefe.
// Rohe Kruste (matt, körnig) wird beim Schleifen zu poliertem Kristall: Man blickt durch die
// Facetten in die Tiefe wie durch das Eis eines gefrorenen Sees. Dort ziehen Farbschleier,
// Risse und Schwebeteilchen in mehreren Schichten langsam dahin. Jede Facette bricht den Blick
// anders (Refraktion), das Licht der Werkstatt spiegelt sich in den Facetten, das Muster der
// Unterseite (Pavillon) funkelt, wenn sich der Stein dreht.
//
// quality (0..1): Wie nah ist der Stein an der Zielform? Mehr Qualität = klarer, tiefer,
// stärkerer Glanz, mehr Feuer (Regenbogen), mehr Funkeln, lebendigere Bewegung im Inneren.
//
// Daten pro Ecke (aus GemRenderer):
//   UV.x = 1: hier geschliffen, 0: rohe Kruste
//   UV.y < 0: Tafel (innere Fläche), -1 - t mit t = 0 Mitte .. 1 Rand der Tafel
//   UV.y >= 0: Krone, 2 * Richtung + 0.001 + t * 0.997 (Richtung der Facette 0..255, t = 0 innen .. 1 außen)
//   UV.y >= 1000: Seitenkante (nur sichtbar, wenn der Stein gekippt ist), 1000 + wie Krone, t = 0 oben .. 1 unten
//
// Fake-3D: Der Stein ist flach gezeichnet, aber Normalen, Spiegelungen und der Blick ins Innere
// werden um "tilt" gekippt. Beim Wackeln wandern Lichter über die Facetten und die Schichten im
// Inneren verschieben sich gegeneinander (Parallaxe) – das liest das Auge als echte Tiefe.
// Die Struktur hängt am Stein (dreht sich mit), Licht und Spiegelungen bleiben fest im Raum.
shader_type canvas_item;

uniform vec4 base_col : source_color = vec4(0.85, 0.27, 0.37, 1.0);
uniform float px_scale = 1.0;      // Pixel pro Stein-Einheit
uniform float rot = 0.0;           // aktuelle Drehung des Steins (Bogenmaß)
uniform float radius = 100.0;      // mittlerer Radius des Steins (Stein-Einheiten)
uniform float facets = 8.0;        // Facettenzahl der Zielform (Muster der Unterseite)
uniform float quality = 0.0;       // 0..1, Nähe zur Zielform
uniform float hue_play = 0.15;     // Farbspiel im Inneren (Opal: hoch)
uniform float sweep = -999.0;      // Lichtstreifen (Stein-Einheiten, Bildschirmraum)
uniform float sweep_width = 28.0;
uniform float sparkle = 1.0;
uniform float polish_all = 0.0;    // 1 = ganzer Stein poliert (fertige Steine)
uniform vec2 tilt = vec2(0.0);     // Neigung (Bogenmaß): wohin die Oberseite kippt (Fake-3D)

varying vec2 lp;   // Koordinate auf dem Stein (dreht mit)
varying vec2 sp;   // Koordinate im Raum (für Licht)

const float TAU_ = 6.28318530718;
const vec2 LIGHT2 = vec2(-0.5524, -0.8336);   // Licht von oben links (Bildschirm)

// ------------------------------------------------------------------ Rauschen
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453) * 2.0 - 1.0;
}
// Zufall ohne sin (keine Muster in Reihen/Spalten)
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
float hash1(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}
float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash2(i), f);
	float b = dot(hash2(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash2(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash2(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}
float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int k = 0; k < 4; k++) {
		v += gnoise(p) * amp;
		p = m * p * 2.03;
		amp *= 0.5;
	}
	return v;
}
float fbm3(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int k = 0; k < 3; k++) {
		v += gnoise(p) * amp;
		p = m * p * 2.03;
		amp *= 0.5;
	}
	return v / 0.875;
}

// ------------------------------------------------------------------ Farbe
vec3 hue_shift(vec3 c, float a) {
	const vec3 k = vec3(0.57735);
	float ca = cos(a);
	return c * ca + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - ca);
}
vec3 spectral(float x) {
	return clamp(abs(fract(x + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}
float luma(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}
vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// ------------------------------------------------------------------ Werkstatt-Licht zum Spiegeln
// R: Richtung der Spiegelung (Bildschirm: x rechts, y unten, z zum Betrachter).
// sharp: Breite der Kanten (klein = scharfe, edle Spiegelungen).
vec3 env(vec3 R, float sharp) {
	float up = -R.y;
	vec3 col = mix(vec3(0.04, 0.03, 0.03), vec3(0.30, 0.24, 0.19), smoothstep(-0.7, 0.9, up));
	// Fenster oben links (mit Sprossen)
	vec2 w = R.xy - vec2(-0.50, -0.72);
	float box = (1.0 - smoothstep(0.24, 0.24 + sharp, abs(w.x))) * (1.0 - smoothstep(0.17, 0.17 + sharp, abs(w.y)));
	float bars = smoothstep(0.012, 0.012 + sharp * 0.4, abs(w.x)) * smoothstep(0.012, 0.012 + sharp * 0.4, abs(w.y));
	col += vec3(1.0, 0.94, 0.82) * box * mix(1.0, bars, 0.85) * 2.4;
	// Kerze unten links: warmer Punkt
	vec2 cd = R.xy - vec2(-0.72, 0.42);
	col += vec3(1.0, 0.58, 0.22) * exp(-dot(cd, cd) * 40.0) * 1.6;
	// kühler Lichtstreifen rechts
	float strip = 1.0 - smoothstep(0.05, 0.05 + sharp * 0.6, abs(R.x - 0.66));
	col += vec3(0.95, 0.93, 0.9) * strip * smoothstep(0.7, -0.1, abs(R.y + 0.1)) * 0.55;
	// sanftes Oberlicht (Tafel)
	col += vec3(0.9, 0.85, 0.8) * exp(-dot(R.xy, R.xy) * 5.0) * 0.12;
	return col;
}

// ------------------------------------------------------------------ Das Innere ("die Seele")
// Lichtnetz wie Sonnenlicht unter Eis/Wasser: Kanten zwischen langsam wandernden Zellen.
float caustic(vec2 p, float t) {
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = hash2(ip + o) * 0.5 + 0.5;
			vec2 pt = o + 0.5 + 0.38 * sin(t + TAU_ * h);
			float d = length(pt - fp);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	float e = f2 - f1;
	return exp(-e * e * 260.0) * 0.85 + exp(-e * e * 40.0) * 0.15;
}

vec3 saturate_c(vec3 c, float k) {
	float l = luma(c);
	return max(mix(vec3(l), c, k), vec3(0.0));
}

// q: Ort auf dem Stein (Radius ~1), shift: Brechung pro Tiefe, Q: Qualität.
// Drei Ebenen: dunkler, satter Grund (tief, stark verschoben) -> Lichtnetz (mittlere Tiefe)
// -> helle Schleier und Bläschen dicht unter der Oberfläche (kaum verschoben). Jede Ebene treibt
// anders, dadurch wirkt der Stein tief.
vec3 interior(vec2 q, vec2 shift, float Q, vec3 c, vec3 deep, vec3 hi) {
	float flow = TIME * mix(0.035, 0.1, Q);
	// --- Grund
	vec2 pd = q * 0.95 + shift * 1.25 + vec2(flow * 0.35, -flow * 0.2);
	vec2 w = vec2(fbm3(pd * 1.3 + vec2(flow, 0.3)), fbm3(pd * 1.3 + vec2(5.2, 1.3) - vec2(flow * 0.7, -flow * 0.4)));
	float f = fbm3(pd * 1.7 + (w - 0.5) * 2.6);
	vec3 col = mix(deep, c, smoothstep(0.28, 0.82, f));
	col = hue_shift(col, (f - 0.5) * hue_play * 3.2 + sin(flow * 3.0 + w.x * 4.0) * hue_play * 0.8);
	// --- Lichtnetz in mittlerer Tiefe (wandert, flackert leise)
	vec2 pc = q * 2.7 + shift * 0.75 + (w - 0.5) * 0.8;
	float ct = TIME * mix(0.12, 0.3, Q);
	float cau = caustic(pc, ct) * 0.7 + caustic(pc * 1.9 + vec2(3.1, 7.7), ct * 1.3) * 0.45;
	cau *= 0.25 + 0.75 * smoothstep(0.32, 0.72, fbm3(q * 1.3 - flow * 0.5 + 3.0));
	vec3 cau_c = hue_shift(hi, sin(TIME * 0.2 + f * 3.0) * (0.15 + hue_play));
	col += cau_c * cau * (0.12 + 0.5 * Q);
	// --- Schleier nahe der Oberfläche: hell, halb durchsichtig, gegenläufig
	vec2 pv = q * 1.5 + shift * 0.22 + vec2(-flow * 0.7, flow * 0.45) + 11.0;
	float v = fbm3(pv + (w.yx - 0.5) * 1.3);
	float veil = smoothstep(0.5, 0.88, v);
	col = mix(col, mix(c, hi, 0.45), veil * (0.16 + 0.14 * Q));
	// --- Opal: Farbspiel in Flecken, die mit der Strömung wandern
	float pf = fbm3(q * 2.2 + shift * 0.5 + (w - 0.5) * 1.8 + vec2(0.0, flow * 0.8));
	vec3 play = spectral(pf * 2.2 + f * 0.8 + flow * 0.5) * mix(c, vec3(1.0), 0.5);
	col = mix(col, play, smoothstep(0.42, 0.7, pf) * clamp(hue_play - 0.3, 0.0, 1.0) * (0.35 + 0.35 * Q));
	// --- Bläschen in zwei Tiefen, steigen ganz langsam
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		vec2 mp = (q + shift * (0.15 + 0.5 * fk)) * (9.0 - 3.0 * fk) + vec2(fk * 7.7, -TIME * 0.06);
		vec2 mc = floor(mp);
		vec2 mh = hash22(mc + fk * 13.0 + 5.1);
		float md = length(fract(mp) - 0.5 - (mh - 0.5) * 0.6);
		float mote = step(0.8, mh.x) * smoothstep(0.07 * mh.y + 0.025, 0.0, md);
		col += mix(hi, vec3(1.0), 0.6) * mote * (0.2 + 0.45 * Q) * (1.0 - fk * 0.45);
	}
	return col;
}

// Funkeln: Sternchen, die an Stellen des Steins aufblitzen. Drehen lässt sie öfter blitzen.
vec3 glints(vec2 p_px, float t, float Q, float dens) {
	float cell = 44.0;
	vec2 p = p_px / cell;
	vec2 cellp = floor(p);
	vec3 best = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cellp + vec2(float(x), float(y));
			vec2 h = hash22(c + 71.7);
			vec2 h2 = hash22(c * 1.37 + 17.31);
			if (h2.x > dens) {
				continue;
			}
			vec2 pos = c + 0.15 + h * 0.7;
			float phase = fract(t * (0.22 + h.x * 0.35) + h.y + rot * (0.15 + 0.25 * h2.y));
			float blink = smoothstep(0.0, 0.08, phase) * smoothstep(0.3, 0.08, phase);
			vec2 d = rot2((p - pos) * cell, rot);           // Pixel, Sterne stehen aufrecht im Raum
			float sz = (1.6 + 2.6 * Q) * (0.6 + 0.6 * h2.y) * blink + 0.001;
			float core = exp(-dot(d, d) / (sz * sz * 0.9));
			float arm = exp(-abs(d.x) / (sz * 3.2)) * exp(-d.y * d.y / (sz * 0.18))
					+ exp(-abs(d.y) / (sz * 3.2)) * exp(-d.x * d.x / (sz * 0.18));
			vec2 dd = rot2(d, 0.785);
			float arm2 = exp(-abs(dd.x) / (sz * 1.6)) * exp(-dd.y * dd.y / (sz * 0.12))
					+ exp(-abs(dd.y) / (sz * 1.6)) * exp(-dd.x * dd.x / (sz * 0.12));
			float v = (core * 1.4 + arm * 0.8 + arm2 * 0.3 * Q) * blink;
			vec3 tint = mix(vec3(1.0), spectral(h.x + t * 0.1), 0.45 * Q * smoothstep(0.2, 0.9, length(d) / (sz * 3.0)));
			best = max(best, tint * v);
		}
	}
	return best;
}

void vertex() {
	vec2 v = VERTEX / px_scale;
	sp = v;
	lp = rot2(v, -rot);
}

// Dreht v so, wie die Oberseite des Steins gekippt ist (z-Achse wandert Richtung tl).
vec3 tilt_v(vec3 v, vec2 tl) {
	float th = length(tl);
	if (th < 0.0001) {
		return v;
	}
	vec2 d = tl / th;
	float vp = dot(v.xy, d);
	vec2 vperp = v.xy - d * vp;
	float ct = cos(th);
	float st = sin(th);
	return vec3(vperp + d * (vp * ct + v.z * st), -vp * st + v.z * ct);
}

void fragment() {
	float Q = clamp(quality, 0.0, 1.0);
	float cut = smoothstep(0.1, 0.9, clamp(max(UV.x, polish_all), 0.0, 1.0));
	vec3 c = base_col.rgb;
	vec3 light_c = mix(c, vec3(1.0), 0.55);

	// --- Lage der Facette entschlüsseln
	bool table = UV.y < 0.0;
	bool side = UV.y > 999.5;
	float t;
	float nang = 0.0;
	if (table) {
		t = clamp(-UV.y - 1.0, 0.0, 1.0);
	} else {
		float val = side ? UV.y - 1000.0 : UV.y;
		float qa = floor(val * 0.5);
		t = clamp((val - 2.0 * qa - 0.001) / 0.997, 0.0, 1.0);
		nang = qa / 256.0 * TAU_;
	}
	vec2 n2 = vec2(cos(nang), sin(nang));

	// --- 3D-Normale der Fläche (Krone geneigt, Tafel fast flach und leicht gewölbt, Seite senkrecht)
	vec2 qs = sp / radius;
	vec3 N;
	if (table) {
		N = normalize(vec3(qs * 0.22, 1.0));
	} else if (side) {
		N = normalize(vec3(n2, -0.12));
	} else {
		float crown = 0.74;
		N = normalize(vec3(n2 * sin(crown) + qs * 0.04, cos(crown)));
	}
	vec3 Nw = tilt_v(N, tilt);                     // Normale im Raum (gekippt)
	float lam;
	if (table) {
		lam = 0.35 + 2.2 * dot(Nw.xy, LIGHT2);
	} else if (side) {
		lam = dot(Nw.xy, LIGHT2) / max(0.3, length(Nw.xy));
	} else {
		lam = dot(Nw.xy, LIGHT2) / 0.674;
	}
	lam = clamp(lam, -1.0, 1.0);
	float s_l = 0.5 + 0.5 * lam;

	// Facettenfarbe (für die Kruste und als Licht der Facetten)
	vec3 dark = c * 0.4;
	vec3 vc;
	if (table) {
		vc = mix(mix(c, light_c, 0.55), mix(c, light_c, 0.18), t) * (0.85 + 0.3 * s_l);
	} else if (side) {
		vc = mix(dark, c, 0.25 + 0.5 * s_l) * mix(0.95, 0.6, t);
	} else {
		vec3 ca = mix(dark, light_c, s_l);
		vec3 cb = mix(dark, light_c, clamp(s_l * 0.65 + 0.12, 0.0, 1.0));
		vc = mix(cb, ca, t);
	}

	// --- Kruste: matt, ausgewaschen, körnig
	float grain = fbm(lp * 0.045);
	float fine = gnoise(lp * 0.6);
	float lum = luma(vc);
	vec3 rough = mix(vc, vec3(lum) * vec3(0.92, 0.9, 0.86), 0.5);
	rough *= 0.62 + 0.55 * grain + 0.12 * (fine - 0.5);

	vec3 col = rough;
	if (cut > 0.001) {
		vec3 Nl = vec3(rot2(N.xy, -rot), N.z);     // Normale im Stein (dreht mit)
		vec2 q = lp / radius;
		// Blickrichtung im Stein: beim Kippen schaut man schräg hinein -> Parallaxe der Schichten
		vec3 Vg = tilt_v(vec3(0.0, 0.0, 1.0), -tilt);
		vec3 Vl = vec3(rot2(Vg.xy, -rot), Vg.z);

		// --- Palette
		vec3 cs = saturate_c(c, 1.35);
		vec3 deep = cs * cs * 0.42 + vec3(0.0, 0.004, 0.012);
		vec3 hi = mix(hue_shift(cs, 0.1 + 0.25 * hue_play), vec3(1.0), 0.42);
		vec3 mid = cs * 0.92;

		// --- Spiegelung der Werkstatt (mit Farbsäumen = Dispersion)
		vec3 R = reflect(vec3(0.0, 0.0, -1.0), Nw);
		float sharp = mix(0.22, 0.035, Q);
		vec2 perp = vec2(-Nw.y, Nw.x) * (0.05 * Q + 0.01);
		vec3 envc = vec3(env(vec3(R.xy + perp, R.z), sharp).r,
				env(R, sharp).g,
				env(vec3(R.xy - perp, R.z), sharp).b);
		vec3 polished;

		if (side) {
			// --- Seitenkante: Blick schräg durch die Flanke, dunkler und satter, oben ein heller Rundist
			vec2 n2l = rot2(n2, -rot);
			vec3 inside = interior(q * 0.85 - n2l * 0.25, -n2l * (0.4 + 0.6 * t), Q, mid, deep, hi);
			inside *= (0.4 + 0.55 * s_l) * mix(0.9, 0.45, t);
			float murk = pow(1.0 - Q, 1.4) * 0.5;
			inside = mix(inside, saturate_c(inside, 0.45) * 0.8 + c * 0.14 + 0.05, murk);
			polished = inside + envc * mix(0.15, 0.4, Q) * mix(vec3(1.0), light_c, 0.45);
			polished += hi * smoothstep(0.12, 0.0, t) * (0.25 + 0.35 * Q);           // Rundist
			polished += hi * smoothstep(0.75, 1.0, t) * 0.12 * Q;                     // untere Kante
		} else {
			// --- Brechung: Blick in die Tiefe, jede Facette zeigt einen anderen Ausschnitt
			vec3 T = refract(-Vl, Nl, 1.0 / 1.65);
			vec2 shift = T.xy / max(0.2, -T.z);

			vec3 inside = interior(q, shift, Q, mid, deep, hi);

			// --- Licht von der Unterseite (Pavillon): Keile, die beim Drehen und Kippen aufleuchten
			vec2 qb = q + shift * 0.22;
			float ang = atan(qb.y, qb.x);
			float rr = length(qb);
			float n_w = max(facets, 5.0) * 2.0;
			float seg = ang / TAU_ * n_w;
			float id = floor(seg);
			float fr = fract(seg);
			float wa = (id + 0.5) / n_w * TAU_ + rot;              // Keilrichtung im Raum
			vec2 lt = LIGHT2 - tilt * 1.6;                          // Kippen verschiebt, wo das Licht einfällt
			float la = atan(lt.y, lt.x);
			float face = pow(0.5 + 0.5 * cos((wa - la) * 2.0), 3.0);
			float half_ = step(0.5, fract(fr + (rr - 0.5) * 0.35));
			float arrow = mix(0.55, 1.0, half_) * face;
			float scint = 0.6 + 0.4 * sin(TIME * (0.7 + hash1(id) * 1.3) + hash1(id + 3.1) * 6.0);
			float brill = arrow * scint * smoothstep(0.04, 0.5, rr);
			float lines = smoothstep(0.035, 0.0, abs(fr - 0.5) * rr) * 0.25 + smoothstep(0.03, 0.0, min(fr, 1.0 - fr) * rr) * 0.35;
			inside *= mix(0.72, 0.42, Q) + mix(0.4, 1.35, Q) * brill;
			inside += hi * lines * brill * (0.2 + 0.5 * Q);
			// Feuer: schmale Regenbogen-Splitter an den Keilkanten, die beim Drehen aufblitzen
			float sliver = smoothstep(0.09, 0.0, abs(fr - 0.5 - 0.12 * sin(id * 2.7)) * (0.4 + rr));
			inside += spectral(id * 0.137 + rr * 0.6 + rot * 0.4 + dot(tilt, vec2(2.0, 1.3)) + TIME * 0.03) * sliver * pow(brill, 3.0) * 0.8 * Q * Q;

			// --- Herzschlag: leises Leuchten aus der Mitte
			float beat = 0.6 + 0.4 * sin(TIME * 1.15);
			inside += hi * exp(-dot(q, q) * 2.6) * beat * (0.05 + 0.35 * Q * Q);

			// --- Schimmer: ein irisierender Schleier zieht langsam durch den Stein
			vec2 sd = vec2(cos(TIME * 0.19), sin(TIME * 0.19));
			float band = dot(q + shift * 0.3, sd) - sin(TIME * 0.33) * 0.9;
			float sh = exp(-band * band * 14.0);
			vec3 sh_c = mix(hi, spectral(dot(q, vec2(0.7, 0.3)) * 0.8 + TIME * 0.04) * mix(vec3(1.0), hi, 0.4), 0.15 + 0.7 * hue_play * Q);
			inside += sh_c * sh * (0.05 + 0.16 * Q);

			// --- Facetten-Licht (Facetten bleiben deutlich lesbar), Dicke am Rand
			float facet_l = table ? (0.9 + 0.28 * s_l) : (0.58 + 0.62 * s_l);
			inside *= facet_l;
			if (!table) {
				inside *= mix(1.0, 0.72, t * t);
			}

			// --- Trübung: ungenauer Schliff = milchig, perfekter Schliff = klar wie Eis
			// Kontrast und Sättigung wachsen mit der Qualität (tiefe Töne dunkler, helle leuchtender)
			inside = mix(inside, inside * inside * 1.75, 0.42 * Q);
			float murk = pow(1.0 - Q, 1.4) * 0.5;
			inside = mix(inside, saturate_c(inside, 0.45) * 0.8 + c * 0.18 + 0.07, murk);

			float fres = 1.0 - max(Nw.z, 0.0);
			float refl_w = table ? mix(0.10, 0.22, Q) : mix(0.18, 0.5, Q) * (0.7 + fres);
			polished = inside + envc * refl_w * mix(vec3(1.0), light_c, 0.45);

			// innere Totalreflexion: heller Saum am Außenrand
			if (!table) {
				polished += hi * smoothstep(0.82, 1.0, t) * (0.08 + 0.3 * Q);
			} else {
				polished += hi * smoothstep(0.85, 1.0, t) * 0.08 * Q;
			}
		}

		// Glanzlicht
		vec3 L = normalize(vec3(LIGHT2, 1.0));
		vec3 H = normalize(L + vec3(0.0, 0.0, 1.0));
		polished += vec3(1.0, 0.97, 0.9) * pow(max(dot(Nw, H), 0.0), mix(18.0, 60.0, Q)) * mix(0.15, 0.45, Q);

		// Funkeln
		float dens = mix(0.08, 0.8, Q) * clamp(sparkle * 1.2, 0.0, 1.0);
		polished += glints(lp * px_scale, TIME, Q, dens) * (0.6 + 0.6 * sparkle) * (0.55 + 0.6 * Q);

		col = mix(rough, polished, cut);
	}

	// Lichtstreifen fährt einmal über den Stein (Bildschirmraum)
	float dsw = (sp.x + sp.y) * 0.7071 - sweep;
	col += vec3(1.0, 0.97, 0.88) * exp(-dsw * dsw / (sweep_width * sweep_width)) * 0.85 * cut;

	// Überstrahlte Stellen brennen zu Weiß aus statt zu kippen (z. B. Gelb auf Grün)
	float peak = max(col.r, max(col.g, col.b));
	col = mix(col, vec3(peak), clamp((peak - 0.95) * 0.9, 0.0, 0.85));

	COLOR = vec4(col * COLOR.rgb, COLOR.a);
}
