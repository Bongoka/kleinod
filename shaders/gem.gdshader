// Edelstein: rohe Kruste (matt, körnig) wird beim Schleifen zu poliertem Glas mit Funkeln.
// UV.x = 1 bedeutet "an dieser Stelle geschliffen".
// Die Struktur hängt am Stein (dreht sich mit), Licht und Lichtstreifen bleiben fest im Raum.
shader_type canvas_item;

uniform float px_scale = 1.0;      // Pixel pro Stein-Einheit (Struktur bleibt größenunabhängig)
uniform float rot = 0.0;           // aktuelle Drehung des Steins (Bogenmaß)
uniform float sweep = -999.0;      // Position eines Lichtstreifens (Stein-Einheiten, Bildschirmraum)
uniform float sweep_width = 28.0;
uniform float sparkle = 1.0;
uniform float polish_all = 0.0;    // 1 = ganzer Stein poliert (Ergebnis-Ansicht)

varying vec2 lp;   // Koordinate auf dem Stein (dreht mit)
varying vec2 sp;   // Koordinate im Raum (für Licht)

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453) * 2.0 - 1.0;
}
// Gradient-Rauschen: weich, ohne sichtbares Kachelraster.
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
// Runde Funkelpunkte: je Zelle ein Punkt, der zu seiner Zeit kurz aufblitzt.
float glints(vec2 p, float t) {
	vec2 cell = floor(p);
	float best = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 h = hash2(c) * 0.5 + 0.5;
			vec2 pos = c + h;
			float phase = fract(t * (0.25 + h.x * 0.3) + h.y);
			float blink = smoothstep(0.0, 0.12, phase) * smoothstep(0.32, 0.12, phase);
			float d = length(p - pos);
			best = max(best, exp(-d * d * 90.0) * blink);
		}
	}
	return best;
}

void vertex() {
	float c = cos(-rot);
	float s = sin(-rot);
	vec2 v = VERTEX / px_scale;
	sp = v;
	lp = vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void fragment() {
	float cut = smoothstep(0.1, 0.9, clamp(max(UV.x, polish_all), 0.0, 1.0));
	vec3 c = COLOR.rgb;
	// Kruste: matt, ausgewaschen, körnig
	float grain = fbm(lp * 0.045);
	float fine = gnoise(lp * 0.6);
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 rough = mix(c, vec3(lum) * vec3(0.92, 0.9, 0.86), 0.5);
	rough *= 0.62 + 0.55 * grain + 0.12 * (fine - 0.5);
	// Poliert: satte Farbe, leichte innere Tiefe
	vec3 glass = c * (0.92 + 0.16 * fbm(lp * 0.02 + 3.0));
	vec3 col = mix(rough, glass, cut);
	// Funkeln nur auf polierten Flächen
	col += vec3(1.0) * glints(lp * 0.07, TIME) * 1.4 * cut * sparkle;
	// Lichtstreifen fährt einmal über den Stein (Bildschirmraum)
	float d = (sp.x + sp.y) * 0.7071 - sweep;
	col += vec3(1.0, 0.97, 0.88) * exp(-d * d / (sweep_width * sweep_width)) * 0.8 * cut;
	COLOR = vec4(col, COLOR.a);
}
