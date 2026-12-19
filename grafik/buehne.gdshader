shader_type canvas_item;
// Lebendiges Szenenbild: Die Nähe (tiefe.r) verschiebt das Bild gegen den Blick, Leuchtendes (tiefe.g) atmet.
uniform sampler2D bild : filter_linear_mipmap, repeat_disable;
uniform sampler2D tiefe : filter_linear, repeat_disable;
uniform vec2 blick = vec2(0.0);
uniform vec2 groesse = vec2(1600.0, 900.0);
uniform float zoom = 1.05;
uniform float leucht = 1.0;
void fragment() {
	float s = groesse.x / groesse.y, b = 16.0 / 9.0;
	vec2 uv = (UV - 0.5) / zoom;
	uv *= s > b ? vec2(1.0, b / s) : vec2(s / b, 1.0);       // deckend füllen
	uv += 0.5;
	vec2 q = uv;
	for (int i = 0; i < 4; i++) q = uv - blick * (texture(tiefe, q).r - 0.25);
	vec3 c = texture(bild, q).rgb;
	float g = texture(tiefe, q).g;
	float puls = 0.5 + 0.5 * sin(TIME * 1.5 + q.x * 14.0 + q.y * 9.0);
	c += c * g * (puls * 0.65 - 0.12) * leucht;
	COLOR = vec4(c, 1.0) * COLOR;
}
