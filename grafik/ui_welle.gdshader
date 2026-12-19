shader_type canvas_item;
render_mode blend_add;
// Lichtwelle beim Aufstieg (scripts/verwandlung.gd): Ring von der Mitte nach außen, dahinter Funkenstaub
uniform vec4 farbe : source_color = vec4(1.0);
uniform float t = 0.0;
uniform float seite = 1.78;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = (UV - 0.5) * vec2(seite, 1.0);
	float w = atan(p.y, p.x);
	float d = length(p) + 0.05 * (vn(vec2(w * 4.0, t * 6.0)) - 0.5);
	float sammeln = smoothstep(0.0, 0.40, t) * (1.0 - smoothstep(0.44, 0.56, t));       // erst zieht sich das Licht zusammen
	float a = sammeln * (exp(-d * 7.0) * 0.9 + 0.35 * pow(vn(vec2(w * 9.0, d * 5.0 + t * 14.0)), 3.0) * smoothstep(1.0, 0.1, d));
	float r = (t - 0.46) * 2.3;
	float ring = t > 0.46 ? exp(-pow((d - r) / 0.07, 2.0)) : 0.0;
	float staub = t > 0.46 ? step(0.985, hash(floor(p * 190.0))) * smoothstep(r, r - 0.5, d) * smoothstep(r - 0.75, r - 0.3, d) : 0.0;
	float blitz = exp(-pow((t - 0.48) / 0.035, 2.0)) * 0.75;
	COLOR = vec4(mix(farbe.rgb, vec3(1.0), ring * 0.5 + blitz), clamp(a + ring * 0.95 + staub * 0.9 + blitz, 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, t)));
}
