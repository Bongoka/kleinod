// Bäume wiegen sich leicht im Wind (oben mehr als unten).
shader_type canvas_item;
uniform float amount = 6.0;
uniform float speed = 1.3;
void vertex() {
	float k = pow(1.0 - UV.y, 2.0);
	float ph = MODEL_MATRIX[3].x * 0.013 + MODEL_MATRIX[3].y * 0.007;
	VERTEX.x += sin(TIME * speed + ph) * amount * k + sin(TIME * speed * 2.3 + ph * 1.7) * amount * 0.3 * k;
}
