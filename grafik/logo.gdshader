shader_type canvas_item;
// Schriftzug: Adern atmen, ab und zu läuft ein Glanz darüber
uniform sampler2D glut : filter_linear_mipmap, hint_default_black;
uniform vec4 mana : source_color = vec4(0.2, 0.87, 0.91, 1.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float g = max(texture(glut, UV).g, texture(glut, UV).b);
	t.rgb += mana.rgb * g * (0.25 + 0.55 * (0.5 + 0.5 * sin(TIME * 1.6 + UV.x * 12.0)));
	float l = fract(TIME * 0.14) * 3.2 - 0.6;
	float d = UV.x + UV.y * 0.22 - l;
	t.rgb += vec3(1.0, 0.95, 0.8) * exp(-pow(d / 0.035, 2.0)) * 0.55 * t.a;
	COLOR = t * COLOR;
}
