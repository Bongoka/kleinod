// Blatt direkt vor der Kamera: leicht unscharf (geringe Schärfentiefe), dadurch wirkt die Welt dahinter winzig.
shader_type canvas_item;
uniform float blur = 0.005;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 c = vec4(0.0);
	float tot = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w = 1.0 / (1.0 + float(x * x + y * y));
			c += texture(TEXTURE, clamp(UV + vec2(float(x), float(y)) * blur, vec2(0.0), vec2(1.0))) * w;
			tot += w;
		}
	}
	COLOR = c / tot * tint;
}
