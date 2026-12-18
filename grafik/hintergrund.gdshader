shader_type canvas_item;
// Hintergrund im Stil „weich und hell“: heller Himmel mit Bauschwolken, drei Ketten sanfter Hügel
// (Parallaxe), unter der Oberfläche eine ruhige, weiche Höhlenwand mit Manaadern.

uniform sampler2D hinten : filter_nearest;   // W x H der Welt: R = Felsplatte (0-7), G = Ader (0-255), B = Oberfläche (Zelle, /2)
uniform sampler2D biom : filter_linear;      // W x 1: RGB = Farbe der Hügel im Biom, A = Anteil (0 = Standardgrün)
uniform sampler2D muster : filter_nearest;
uniform vec2 kamera = vec2(1024.0, 240.0);   // Bildmitte in Spielpixeln
uniform vec3 umgebung = vec3(1.0);
uniform int planet = 0;                      // 0 Heimat, 1 Schälmond, 2 Frostling

const float CELL = 2.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

// sanfte Hügel: weiches Profil aus mehreren Wellen
float huegel(float x, float seed, float base, float amp) {
	return base + amp * (0.5 * sin(x * 0.0045 + seed) + 0.3 * sin(x * 0.011 + seed * 2.1) + 0.2 * sin(x * 0.023 + seed * 0.7));
}
// weiche Höhlenwand: Ader-Kanal bilinear aus der Weltkarte
float ader(vec2 cp) {
	vec2 q = cp - 0.5; vec2 i = floor(q); vec2 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	vec2 mx = vec2(textureSize(hinten, 0) - ivec2(1));
	float a = texelFetch(hinten, ivec2(clamp(i, vec2(0), mx)), 0).g;
	float b = texelFetch(hinten, ivec2(clamp(i + vec2(1, 0), vec2(0), mx)), 0).g;
	float c = texelFetch(hinten, ivec2(clamp(i + vec2(0, 1), vec2(0), mx)), 0).g;
	float d = texelFetch(hinten, ivec2(clamp(i + vec2(1, 1), vec2(0), mx)), 0).g;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 groesse = vec2(textureSize(hinten, 0));
	vec2 wp = UV * groesse * CELL;                   // Spielpixel
	vec2 cp = wp / CELL;
	vec4 h = texelFetch(hinten, ivec2(clamp(cp, vec2(0), groesse - 1.0)), 0);
	vec4 bt = texture(biom, vec2(cp.x / groesse.x, 0.5));
	float surf = h.b * 255.0 * 2.0;                  // Oberfläche in Zellen
	vec2 px = wp;
	vec3 col;
	float leucht = 0.0;
	if (cp.y < surf + 2.0) {
		// Himmel: heller, warmer Verlauf
		float f = clamp(px.y / 260.0, 0.0, 1.0);
		vec3 top = vec3(0.45, 0.66, 0.98), mid = vec3(0.68, 0.82, 1.0), low = vec3(1.0, 0.88, 0.8);
		if (planet == 1) { top = vec3(0.035, 0.03, 0.09); mid = vec3(0.08, 0.06, 0.17); low = vec3(0.2, 0.15, 0.3); }
		if (planet == 2) { top = vec3(0.42, 0.6, 0.86); mid = vec3(0.68, 0.84, 0.97); low = vec3(0.95, 0.97, 1.0); }
		col = f < 0.55 ? mix(top, mid, f / 0.55) : mix(mid, low, (f - 0.55) / 0.45);
		// Sterne (in der Nacht sichtbar)
		float dark = planet == 1 ? 1.0 : clamp(1.0 - dot(umgebung, vec3(0.33)) * 1.25, 0.0, 1.0);
		vec2 sp = floor((px + kamera * 0.9 * vec2(1.0, 0.0)) / 2.0);
		float st = hash(sp);
		if (st > 0.996 && px.y < 220.0) { col += vec3(0.9, 0.95, 1.0) * dark * (0.6 + 0.4 * sin(TIME * 2.0 + st * 90.0)); leucht = dark; }
		if (planet == 1) {
			// die Heimat steht groß am Himmel
			vec2 hp = (px - vec2(kamera.x * 0.94 + 250.0, 128.0)) / 46.0;
			float hr = length(hp);
			if (hr < 1.12) {
				float land = smoothstep(0.47, 0.53, fbm(hp * 2.2 + 7.0));
				vec3 hc = mix(vec3(0.3, 0.6, 0.95), mix(vec3(0.42, 0.74, 0.36), vec3(0.8, 0.56, 0.34), smoothstep(0.5, 0.62, fbm(hp * 3.0 + 21.0))), land);
				hc = mix(hc, vec3(1.0), smoothstep(0.55, 0.66, fbm(hp * vec2(2.0, 4.5) + vec2(TIME * 0.01, 3.0))) * 0.8);
				hc *= clamp(1.15 - dot(hp, vec2(0.5, 0.6)) * 0.75, 0.25, 1.2);
				col = mix(col, vec3(0.5, 0.78, 1.0), (1.0 - smoothstep(0.98, 1.12, hr)) * 0.45);
				col = mix(col, hc, 1.0 - smoothstep(0.97, 1.0, hr));
			}
		}
		if (planet == 2) {
			// Polarlicht
			float band = fbm(vec2(px.x * 0.006 + TIME * 0.03, 2.0)) * 90.0 + 30.0;
			float a = exp(-pow((px.y - band) / 34.0, 2.0)) * (0.55 + 0.45 * vnoise(vec2(px.x * 0.06, TIME * 0.4)));
			col = mix(col, vec3(0.45, 1.0, 0.82), a * 0.4);
		}
		// Wolken: dicke, weiche Bauschwolken mit schattiger Unterseite
		for (int l = 0; l < (planet == 1 ? 0 : 2); l++) {
			float fl = float(l);
			vec2 cw = vec2(px.x + kamera.x * (0.92 - fl * 0.1) + TIME * (2.0 + fl * 2.0), px.y * 2.2) + vec2(fl * 400.0, 0.0);
			float band = smoothstep(30.0 + fl * 30.0, 70.0 + fl * 30.0, px.y) * (1.0 - smoothstep(110.0 + fl * 30.0, 150.0 + fl * 30.0, px.y));
			float cl = (fbm(cw / 190.0) - 0.47) * band;
			if (cl > 0.0) {
				float lit = (fbm((cw + vec2(0.0, -14.0)) / 190.0) - 0.47) * band;
				vec3 c1 = mix(vec3(1.0, 1.0, 1.0), vec3(0.8, 0.82, 0.96), clamp((lit - cl) * 9.0 + 0.35, 0.0, 1.0));
				col = mix(col, c1, smoothstep(0.0, 0.05, cl) * (0.92 - fl * 0.12));
			}
		}
		// drei Ketten sanfter Hügel, je weiter hinten desto blasser und langsamer
		for (int l = 0; l < 3; l++) {
			float fl = float(l);
			float par = 0.75 - fl * 0.2;
			float x = px.x + kamera.x * par;
			float y = px.y + (kamera.y - 240.0) * par * 0.4;
			float top_y = huegel(x, 1.7 + fl * 5.3, 160.0 + fl * 30.0, 34.0 + fl * 8.0);
			float e = y - top_y;
			if (e > -1.0) {
				vec3 g = l == 0 ? vec3(0.62, 0.72, 0.92) : (l == 1 ? vec3(0.5, 0.74, 0.72) : vec3(0.45, 0.74, 0.45));
				if (planet == 1) g = bt.rgb * (0.5 + fl * 0.2);
				else g = mix(g, bt.rgb * (1.0 + fl * 0.08), bt.a * (0.55 + fl * 0.2));
				g *= 1.0 + 0.1 * smoothstep(8.0, 0.0, e);                // helle Kuppe
				g *= 1.0 - 0.12 * smoothstep(10.0, 80.0, e);
				// runde Baumbüschel auf der vordersten Kette
				float haze = (2.0 - fl) / 2.0 * 0.5;
				vec3 hc = mix(g, col, haze);
				col = mix(col, hc, smoothstep(-1.0, 0.5, e));
			}
			if (l == 2 && planet == 0) {
				float tx = floor(x / 26.0);
				if (hash(vec2(tx, 4.0)) > 0.55) {
					float cx = (tx + 0.5) * 26.0 + (hash(vec2(tx, 5.0)) - 0.5) * 10.0;
					float by = huegel(cx, 1.7 + fl * 5.3, 160.0 + fl * 30.0, 34.0 + fl * 8.0);
					float r = 5.0 + hash(vec2(tx, 6.0)) * 4.0;
					float dd = length(vec2(x - cx, (y - (by - r * 0.7)) * 1.1));
					if (dd < r) col = mix(mix(vec3(0.36, 0.66, 0.38), bt.rgb * 0.85, bt.a * 0.7), mix(vec3(0.55, 0.84, 0.5), bt.rgb * 1.1, bt.a * 0.7), clamp((r - dd) / r + (cx - x) / r * 0.3, 0.0, 1.0) * 0.8);
				}
			}
		}
	} else {
		// Höhlenwand: ruhige, weiche Wolken in sanftem Violett, leuchtende Manaadern
		float deep = clamp((cp.y - surf) / 300.0, 0.0, 1.0);
		col = mix(vec3(0.36, 0.31, 0.5), vec3(0.24, 0.21, 0.36), deep);
		if (planet == 1) col = mix(vec3(0.42, 0.37, 0.33), vec3(0.23, 0.2, 0.24), deep);
		if (planet == 2) col = mix(vec3(0.36, 0.5, 0.68), vec3(0.2, 0.26, 0.44), deep);
		float n = fbm(cp / 40.0) - 0.5;
		col *= 1.0 + n * 0.35;
		float v = ader(cp + vec2(fbm(cp / 9.0), fbm(cp / 9.0 + 7.0)) * 2.0 - 1.0);
		if (cp.y > surf + 14.0) {
			float a = smoothstep(0.9, 0.97, v);
			float beat = 0.8 + 0.2 * sin(TIME * 1.6 + cp.x * 0.03);
			col = mix(col, vec3(0.35, 0.85, 0.9) * beat, a * 0.65);
			leucht = a * 0.7;
		}
		col *= mix(0.82, 1.0, smoothstep(surf, surf + 4.0, cp.y));
	}
	col = mix(col, col / max(umgebung, vec3(0.2)), leucht);
	COLOR = vec4(col, 1.0);
}
