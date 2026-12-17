shader_type canvas_item;
// Hintergrund: Dämmerhimmel mit Wolken und Sternen, drei Ebenen Basaltberge (Parallaxe),
// unter der Oberfläche die Höhlenwand mit Platten und Manaadern.

uniform sampler2D hinten : filter_nearest;   // 1024 x 512: R = Felsplatte (0-7), G = Ader (0-255), B = Oberfläche (Zelle, /2)
uniform sampler2D muster : filter_nearest;
uniform vec2 kamera = vec2(1024.0, 240.0);   // Bildmitte in Spielpixeln
uniform vec3 umgebung = vec3(1.0);

const float CELL = 2.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

// Basaltberge: Säulen der Breite w, Höhe aus weichem Profil + Säulenstufen
float berg(float x, float w, float seed, float base, float amp) {
	float col = floor(x / w);
	float prof = base + amp * (0.55 * sin(col * w * 0.006 + seed) + 0.3 * sin(col * w * 0.017 + seed * 2.1) + 0.15 * sin(col * w * 0.041 + seed * 0.7));
	return prof + amp * 0.12 * (hash(vec2(col, seed)) - 0.5) + (fract(x / w) - 0.5) * (hash(vec2(col, seed + 3.0)) - 0.5) * w * 0.6;
}

void fragment() {
	vec2 wp = UV * vec2(2048.0, 1024.0);           // Spielpixel
	vec2 cp = wp / CELL;
	vec4 h = texelFetch(hinten, ivec2(clamp(cp, vec2(0), vec2(1023, 511))), 0);
	float surf = h.b * 255.0 * 2.0;                  // Oberfläche in Zellen
	vec2 px = floor(wp);                              // ein Bildpunkt = ein Spielpixel
	vec3 col;
	float leucht = 0.0;
	if (cp.y < surf - 1.0) {
		// Himmel: Verlauf mit feinem Dithering
		float f = clamp(px.y / 250.0, 0.0, 1.0);
		vec3 top = vec3(0.33, 0.28, 0.61), mid = vec3(0.66, 0.41, 0.62), low = vec3(0.95, 0.67, 0.55);
		col = f < 0.5 ? mix(top, mid, f * 2.0) : mix(mid, low, f * 2.0 - 1.0);
		col += (hash(px) - 0.5) * 0.018;
		// Sterne (in der Nacht sichtbar)
		float dark = clamp(1.0 - dot(umgebung, vec3(0.33)) * 1.25, 0.0, 1.0);
		vec2 sp = floor((px + kamera * 0.9 * vec2(1.0, 0.0)) / 2.0);
		float st = hash(sp);
		if (st > 0.996 && px.y < 220.0) { col += vec3(0.9, 0.95, 1.0) * dark * (0.6 + 0.4 * sin(TIME * 2.0 + st * 90.0)); leucht = dark; }
		// drei Bergketten, je weiter hinten desto blasser und langsamer
		for (int l = 0; l < 3; l++) {
			float fl = float(l);
			float par = 0.75 - fl * 0.2;                 // so stark folgen sie der Kamera
			float x = px.x + kamera.x * par;
			float y = px.y + (kamera.y - 240.0) * par * 0.4;
			float w = 8.0 + fl * 4.0;
			float top_y = berg(x, w, 1.7 + fl * 5.3, 150.0 + fl * 34.0, 46.0 + fl * 10.0);
			if (y > top_y) {
				vec3 rock = mix(vec3(0.42, 0.32, 0.52), vec3(0.16, 0.13, 0.22), fl / 2.0);
				float fx = fract(x / w);
				rock *= fx < 0.3 ? 1.16 : (fx > 0.78 ? 0.8 : 1.0);
				if (y - top_y < 1.5) rock = mix(rock, vec3(0.78, 0.66, 0.82), 0.6 - fl * 0.15);
				if (fract((y + floor(x / w) * 7.0) / 23.0) < 0.05) rock *= 0.84;
				float haze = (2.0 - fl) / 2.0 * 0.62;
				col = mix(rock, col, haze * clamp(1.0 - (y - top_y) / 400.0, 0.4, 1.0));
				// leuchtende Kristalle in der nächsten Kette
				if (l == 2 && hash(vec2(floor(x / w), 9.0)) > 0.93 && y - top_y < 6.0 && abs(fx - 0.5) < 0.18) { col = mix(col, vec3(0.3, 0.9, 0.95), 0.75); leucht = 0.7; }
			}
		}
		// Wolken: weiche Bänder, langsam ziehend, mit Lichtkante unten
		vec2 cw = vec2(px.x + kamera.x * 0.88 + TIME * 3.0, px.y * 2.6);
		float cl = fbm(floor(cw / 3.0) * 3.0 / 160.0) - 0.52 + px.y / 900.0;
		float band = smoothstep(40.0, 70.0, px.y) * (1.0 - smoothstep(120.0, 160.0, px.y));
		if (cl * band > 0.05) {
			float lit = fbm(floor((cw + vec2(0, -9)) / 3.0) * 3.0 / 160.0) - 0.52 + px.y / 900.0;
			vec3 c1 = mix(vec3(0.98, 0.78, 0.74), vec3(0.73, 0.55, 0.74), clamp((lit - cl) * 6.0 + 0.5, 0.0, 1.0));
			col = mix(col, c1, smoothstep(0.05, 0.12, cl * band) * 0.85);
		}
	} else {
		// Höhlenwand: große Platten aus der Weltkarte, feines Muster, Manaadern
		vec4 n0 = texelFetch(muster, ivec2(int(px.x) & 127, int(px.y) & 127), 0);
		vec2 j = (vec2(n0.r, n0.b) - 0.5) * 1.4;
		vec4 hj = texelFetch(hinten, ivec2(clamp(cp + j, vec2(0), vec2(1023, 511))), 0);
		float r = hj.r * 255.0;
		float deep = clamp((cp.y - surf) / 300.0, 0.0, 1.0);
		col = mix(vec3(0.19, 0.16, 0.23), vec3(0.1, 0.085, 0.13), deep);
		vec4 d = texelFetch(muster, ivec2(256 + (int(px.x * 2.0) & 127), int(px.y * 2.0) & 127), 0);
		col *= r < 0.5 ? 0.58 : (r > 6.5 ? 1.14 : 0.9 + r * 0.025);
		col *= 1.0 + (d.r - 0.5) * 0.9;
		float v = hj.g;
		if (v > 0.93 && cp.y > surf + 14.0) {
			float a = clamp((v - 0.93) / 0.07, 0.0, 1.0);
			float beat = 0.75 + 0.25 * sin(TIME * 1.6 + cp.x * 0.03);
			col = mix(col, vec3(0.12, 0.62, 0.68) * beat, a * 0.85);
			leucht = a * 0.8;
		}
		if (cp.y < surf + 2.0) col *= 0.75;
	}
	col = mix(col, col / max(umgebung, vec3(0.2)), leucht);
	COLOR = vec4(col, 1.0);
}
