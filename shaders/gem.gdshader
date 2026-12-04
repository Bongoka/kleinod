// Edelstein: rohe Kruste (matt, körnig) wird beim Schleifen zu poliertem Glas mit Funkeln.
// UV.x = 1 bedeutet "an dieser Stelle geschliffen".
shader_type canvas_item;

uniform float px_scale = 1.0;      // Pixel pro Stein-Einheit (Rauschen bleibt größenunabhängig)
uniform float sweep = -999.0;      // Position eines Lichtstreifens (Stein-Einheiten)
uniform float sweep_width = 28.0;
uniform float sparkle = 1.0;
uniform float polish_all = 0.0;    // 1 = ganzer Stein poliert (Ergebnis-Ansicht)

varying vec2 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	lp = VERTEX / px_scale;
}

void fragment() {
	float cut = clamp(max(UV.x, polish_all), 0.0, 1.0);
	vec3 c = COLOR.rgb;
	float grain = noise(lp * 0.08) * 0.45 + noise(lp * 0.3) * 0.35 + noise(lp * 1.2) * 0.2;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 rough = mix(c, vec3(lum) * vec3(0.95, 0.93, 0.9), 0.45) * (0.5 + 0.6 * grain);
	vec3 col = mix(rough, c, smoothstep(0.15, 0.85, cut));
	float g = pow(noise(lp * 0.06 + vec2(TIME * 0.35, -TIME * 0.22)), 9.0) * 4.0
			+ pow(noise(lp * 0.17 - vec2(TIME * 0.5)), 16.0) * 6.0;
	col += vec3(1.0) * g * cut * sparkle;
	float d = (lp.x + lp.y) * 0.7071 - sweep;
	col += vec3(1.0, 0.97, 0.88) * exp(-d * d / (sweep_width * sweep_width)) * 0.9 * cut;
	COLOR = vec4(col, COLOR.a);
}
