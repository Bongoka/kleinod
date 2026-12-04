// Treffer-Blitz: Sprite wird kurz weiß. flash = 0..1
shader_type canvas_item;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(t.rgb, flash_color.rgb, flash), t.a);
}
