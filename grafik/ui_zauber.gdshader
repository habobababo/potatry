shader_type canvas_item;
// Leuchtender Teil der Rahmen (ui_<n>_fenster_glut / _leiste_glut): atmet, ein Schimmer wandert über den Schirm,
// in der Stromzeit zuckt es, in der Sternenzeit funkeln die Punkte einzeln.
uniform sampler2D glut : filter_linear, hint_default_black;
uniform float kraft = 1.0;
uniform int art = 0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec3 g = texture(glut, UV).rgb;
	vec2 p = FRAGCOORD.xy;
	float welle = pow(0.5 + 0.5 * sin(dot(p, vec2(0.006, 0.010)) - TIME * 1.4), 6.0);
	float k = 0.72 + 0.22 * sin(TIME * 1.7 + p.x * 0.01) + welle * 0.9;
	if (art == 2) k = 0.8 + 0.3 * sin(TIME * 5.0 + p.x * 0.05) * sin(TIME * 3.1 + p.y * 0.04);
	if (art == 3) { float z = hash(vec2(floor(TIME * 11.0), floor(p.x / 90.0))); k = 0.75 + 0.2 * sin(TIME * 2.0) + (z > 0.93 ? 1.1 : 0.0); }
	if (art == 5) k = 0.45 + 1.2 * pow(0.5 + 0.5 * sin(TIME * 2.2 + hash(floor(p / 12.0)) * 40.0), 3.0) + welle * 0.6;
	t.rgb += g * k * kraft;
	COLOR = t * COLOR;
}
