// Weiche Vignette und Farbtönung über dem ganzen Bild.
shader_type canvas_item;
uniform float strength = 0.45;
uniform float softness = 0.55;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= 1.6;
	float v = smoothstep(softness, softness + 0.6, length(uv) * 1.4);
	COLOR = vec4(tint.rgb, v * strength);
}
