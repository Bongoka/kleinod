shader_type canvas_item;
// Färbt ein Metall-Bild nach Glühfarbe: glow 0 = kaltes graues Eisen, 1 = volle Glühfarbe "heat".
uniform vec4 heat : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform float glow = 1.0;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = dot(t.rgb, vec3(0.3, 0.5, 0.2));
	vec3 cold = vec3(0.34, 0.33, 0.35) * (0.55 + 0.8 * l);
	vec3 hot = heat.rgb * (0.6 + 0.7 * l) + vec3(0.25) * heat.a * l;
	COLOR = vec4(mix(cold, hot, clamp(glow, 0.0, 1.0)), t.a * COLOR.a);
}
