// Drehende Lichtstrahlen hinter einem besonderen Stein.
shader_type canvas_item;
uniform vec4 ray_color : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float rays = 14.0;
uniform float intensity = 0.6;
void fragment() {
	vec2 p = UV - 0.5;
	float a = atan(p.y, p.x) + TIME * 0.25;
	float r = length(p) * 2.0;
	float band = pow(0.5 + 0.5 * sin(a * rays), 6.0);
	float fade = smoothstep(1.0, 0.1, r) * smoothstep(0.0, 0.15, r);
	COLOR = vec4(ray_color.rgb, band * fade * intensity + smoothstep(0.7, 0.0, r) * 0.35 * intensity);
}
