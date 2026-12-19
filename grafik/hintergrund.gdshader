shader_type canvas_item;
// Hintergrund: Himmel mit Sonne, Mond und Bauschwolken, ferne Berge und zwei Ketten bewaldeter Hügel passend zum Biom
// (welt_horizont.png). Unter der Oberfläche erst eine Erdwand, dann Höhlenwand aus Fels in der Farbe der Schicht, mit fernen
// Hohlräumen dahinter. Die Lichtkarte (gelaende) gibt Schatten an den Wänden und den Schein von Lava und Kristallen.

uniform sampler2D hinten : filter_nearest;   // W x H der Welt: G = Ader (0-255), B = Unterkante des Himmels (Zelle, /2)
uniform sampler2D biom : filter_nearest;     // W x 2: Zeile 0 = Farbe der Hügel, Zeile 1 = Biom links, rechts (/8), Anteil rechts
uniform sampler2D horizont : filter_linear, repeat_enable;
uniform sampler2D w_fels : filter_linear_mipmap, repeat_enable;
uniform sampler2D w_erde : filter_linear_mipmap, repeat_enable;
uniform sampler2D licht : filter_linear, repeat_disable;
uniform sampler2D licht0 : filter_linear, repeat_disable, hint_default_transparent;   // scharf: 1 = ganz von Fels verdeckt
uniform vec2 kamera = vec2(1024.0, 240.0);   // Bildmitte in Spielpixeln
uniform vec3 umgebung = vec3(1.0);
uniform float tag = 0.25;                    // Tageszeit, 0 = 6 Uhr
uniform int planet = 0;                      // 0 Heimat, 1 Schälmond, 2 Frostling

const float CELL = 2.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; } return s; }

vec3 waldfarbe(int b) {
	if (b == 0) return vec3(0.4, 0.56, 0.66);
	if (b == 1) return vec3(0.56, 0.72, 0.34);
	if (b == 2) return vec3(0.17, 0.46, 0.31);
	if (b == 3) return vec3(0.38, 0.64, 0.33);
	if (b == 4) return vec3(0.74, 0.62, 0.3);
	return vec3(0.88, 0.64, 0.42);
}
float huegel(float x, float seed, float base, float amp) {
	return base + amp * (0.5 * sin(x * 0.0045 + seed) + 0.3 * sin(x * 0.011 + seed * 2.1) + 0.2 * sin(x * 0.023 + seed * 0.7));
}
// Gebirge: gefaltetes Rauschen gibt Grate
float berg(float x) {
	float s = 0.0, a = 0.55, f = 0.0042;
	for (int i = 0; i < 4; i++) { s += a * (1.0 - abs(2.0 * vnoise(vec2(x * f, float(i) * 9.0 + 2.0)) - 1.0)); f *= 2.1; a *= 0.45; }
	return s;
}
float grat(vec2 p) {
	float a = 1.0 - abs(2.0 * vnoise(vec2(p.x * 0.05, p.y * 0.03)) - 1.0);
	return a * 0.65 + 0.35 * (1.0 - abs(2.0 * vnoise(vec2(p.x * 0.14 + 7.0, p.y * 0.09)) - 1.0));
}
vec4 kulisse(int b, float x, float y) {
	// y = Höhe über dem Hügel in Streifentexeln (0 = Boden)
	if (y < -14.0) return vec4(0.5, 0.5, 0.5, 1.0);
	if (y > 144.0) return vec4(0.0);
	vec2 uv = vec2(x / 1024.0, (float(b) * 160.0 + 145.0 - y) / 960.0);
	return textureLod(horizont, uv, 0.0);
}
// Wolke aus Kugeln mit flacher Unterseite: x = Deckung, y = Licht
vec2 wolke(vec2 q, float id) {
	float deck = 0.0, li = 0.0;
	float gr = 0.75 + 0.6 * hash(vec2(id, 1.0));
	q /= gr;
	q += (vec2(vnoise(q * 0.09 + id), vnoise(q * 0.09 + id + 40.0)) - 0.5) * 9.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		vec2 m = vec2((fi - 2.5) * 15.0 + 8.0 * hash(vec2(id, fi)), -9.0 * sin((fi + 0.6) * 0.52) - 9.0 * hash(vec2(id, fi + 9.0)));
		float r = 11.0 + 12.0 * sin((fi + 0.7) * 0.5) * (0.6 + 0.6 * hash(vec2(id, fi + 20.0)));
		vec2 d = (q - m) / r; float l = length(d);
		float k = 1.0 - smoothstep(0.8, 1.02, l);
		li = mix(li, 0.62 - d.y * 0.42 - d.x * 0.18, k * step(deck * 0.3, k));
		deck = max(deck, k);
	}
	deck *= 1.0 - smoothstep(2.0, 9.0, q.y);
	return vec2(deck, li);
}

void fragment() {
	vec2 groesse = vec2(textureSize(hinten, 0));
	vec2 px = UV * groesse * CELL;                   // Spielpixel
	vec2 cp = px / CELL;
	ivec2 ci = ivec2(clamp(cp, vec2(0.0), groesse - 1.0));
	bool verdeckt = textureLod(licht0, cp / groesse, 0.0).r > 0.999;
	float surf = texelFetch(hinten, ci, 0).b * 255.0 * 2.0;                  // Unterkante des Himmels in Zellen
	vec4 bt = texelFetch(biom, ivec2(ci.x, 0), 0);
	vec4 bi = texelFetch(biom, ivec2(ci.x, 1), 0);
	int b0 = int(bi.r * 255.0 + 0.5), b1 = int(bi.g * 255.0 + 0.5);
	vec3 col;
	float leucht = 0.0;
	float zack = (vnoise(vec2(cp.x * 0.16, 1.0)) - 0.5) * 7.0 + (vnoise(vec2(cp.x * 0.7, 5.0)) - 0.5) * 2.6;
	float d = cp.y - surf - 5.0 - zack;              // Tiefe in der Wand, < 0 = Himmel
	if (verdeckt) {
		col = vec3(0.1, 0.08, 0.12);            // dahinter sieht man nichts, also nichts rechnen
	} else if (d < 0.6) {
		float f = clamp((px.y + (240.0 - kamera.y) * 0.25) / 290.0, 0.0, 1.0);
		vec3 top = vec3(0.24, 0.5, 0.86), mid = vec3(0.5, 0.75, 0.97), low = vec3(0.95, 0.93, 0.84);
		if (planet == 1) { top = vec3(0.035, 0.03, 0.09); mid = vec3(0.08, 0.06, 0.17); low = vec3(0.2, 0.15, 0.3); }
		if (planet == 2) { top = vec3(0.3, 0.5, 0.8); mid = vec3(0.6, 0.8, 0.95); low = vec3(0.95, 0.97, 1.0); }
		col = f < 0.5 ? mix(top, mid, f / 0.5) : mix(mid, low, (f - 0.5) / 0.5);
		vec3 dunst = mix(mid, low, 0.55);
		// vier Hügelketten mit Wald, nach vorn größer und satter. Von vorn nach hinten: Was verdeckt ist, wird nicht gerechnet
		vec4 wald = vec4(0.0);
		for (int l = 3; l >= 0 && wald.a < 0.99; l--) {
			float fl = float(l);
			float par = 0.62 - fl * 0.13;
			float x = px.x - kamera.x * par + 3000.0;
			float y = px.y + (kamera.y - 240.0) * par * 0.4;
			float ho = huegel(x, 1.7 + fl * 5.3, 208.0 + fl * 25.0, 26.0 + fl * 3.0);
			float gr = 0.36 + fl * 0.1;
			x += fl * 377.0;
			float h = (ho - y) / gr;
			vec3 w0 = waldfarbe(b0), w1 = waldfarbe(b1);
			vec4 k0 = planet > 0 ? vec4(vec3(0.5), step(h, 0.0)) : kulisse(b0, x / gr, h);
			vec4 k1 = (b1 == b0 || planet > 0) ? k0 : kulisse(b1, x / gr, h);
			float t = smoothstep(0.0, 1.0, bi.b);
			vec4 k = mix(k0, k1, t);
			if (k.a > 0.01) {
				vec3 g = mix(w0, w1, t);
				if (planet > 0) g = bt.rgb * (planet == 1 ? 0.45 + fl * 0.12 : 0.8 + fl * 0.05);
				// Wiese zwischen den Bäumen: Streifen und Büschel statt einer leeren Fläche
				float bod = smoothstep(2.0, -6.0, h);
				g *= mix(0.42 + k.r * 1.08, 0.84 + 0.34 * vnoise(vec2(x * 0.05, y * 0.16)) + 0.16 * vnoise(vec2(x * 0.5, y * 0.9)), bod);
				g = mix(g, dunst, (planet == 1 ? 0.15 : 0.6) - fl * (planet == 1 ? 0.04 : 0.135));
				g = mix(g, dunst, smoothstep(4.0, -34.0, h) * 0.22);
				wald.rgb += g * k.a * (1.0 - wald.a); wald.a += k.a * (1.0 - wald.a);
			}
		}
		if (wald.a < 0.99) {
		float dark = planet == 1 ? 1.0 : clamp(1.0 - dot(umgebung, vec3(0.33)) * 1.25, 0.0, 1.0);
		vec2 fern = vec2(px.x - kamera.x * 0.97, px.y);          // fast fest am Bild
		// Sterne
		vec2 sg = floor(fern / 9.0); vec2 sf = fract(fern / 9.0) - vec2(0.2) - 0.6 * vec2(hash(sg), hash(sg + 3.0));
		float st = hash(sg + 11.0);
		if (st > 0.82) {
			float s1 = (1.0 - smoothstep(0.02, 0.05 + 0.07 * hash(sg + 5.0), length(sf))) * dark * (0.65 + 0.35 * sin(TIME * 2.0 + st * 90.0)) * (1.0 - f);
			col += vec3(0.9, 0.95, 1.0) * s1; leucht = s1;
		}
		if (planet != 1) {
			// Sonne und Mond ziehen von links nach rechts
			float tt = tag / 0.62;
			vec2 so = fern - vec2((tt - 0.5) * 520.0, 175.0 - 135.0 * sin(clamp(tt, 0.0, 1.0) * 3.1416));
			float sl = length(so);
			if (tag < 0.66) {
				col += vec3(1.0, 0.82, 0.5) * exp(-sl / 70.0) * 0.4;
				col = mix(col, vec3(1.0, 0.97, 0.82), 1.0 - smoothstep(15.0, 16.5, sl));
			}
			float mt = (tag - 0.6) / 0.4;
			if (mt > 0.0) {
				vec2 mo = fern - vec2((mt - 0.5) * 460.0, 165.0 - 120.0 * sin(mt * 3.1416));
				float ml = length(mo);
				vec3 mc = vec3(0.94, 0.93, 0.86) * (0.84 + 0.2 * fbm(mo * 0.14 + 5.0));
				col += vec3(0.45, 0.55, 0.9) * exp(-ml / 60.0) * 0.25 * dark;
				float mk = 1.0 - smoothstep(12.5, 14.0, ml);
				col = mix(col, mc, mk); leucht = max(leucht, mk * 0.9 * dark);
			}
		} else {
			// die Heimat steht groß am Himmel
			vec2 hp = (px - vec2(kamera.x * 0.94 + 250.0, 84.0)) / 46.0;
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
			float band = fbm(vec2(px.x * 0.006 + TIME * 0.03, 2.0)) * 90.0 + 30.0;
			float a = exp(-pow((px.y - band) / 34.0, 2.0)) * (0.55 + 0.45 * vnoise(vec2(px.x * 0.06, TIME * 0.4)));
			col = mix(col, vec3(0.45, 1.0, 0.82), a * 0.4);
		}
		// Schleierwolken, dann zwei Reihen Bauschwolken
		if (planet != 1) {
			float sch = fbm(vec2(fern.x * 0.006 + TIME * 0.004, px.y * 0.035));
			col = mix(col, vec3(1.0), smoothstep(0.5, 0.75, sch) * 0.28 * (1.0 - f));
			for (int l = 0; l < 2; l++) {
				float fl = float(l);
				float br = 250.0 - fl * 70.0;
				float x = px.x - kamera.x * (0.9 - fl * 0.12) - TIME * (1.2 + fl * 1.4) + fl * 777.0;
				for (int n = -1; n <= 0; n++) {
					float id = floor(x / br) + float(n) + 0.0;
					if (hash(vec2(id, 60.0 + fl)) < 0.25) continue;
					vec2 m = vec2((id + 0.7 + 0.5 * hash(vec2(id, 61.0))) * br, 52.0 + fl * 46.0 + 46.0 * hash(vec2(id, 62.0 + fl)));
					vec2 wq = (vec2(x, px.y) - m) / (1.25 - fl * 0.45);
					if (abs(wq.x) > 95.0 || wq.y < -70.0 || wq.y > 16.0) continue;
					vec2 w = wolke(wq, id + fl * 50.0);
					vec3 wc = mix(mix(vec3(0.66, 0.74, 0.92), dunst, 0.3), vec3(1.0, 0.99, 0.96), smoothstep(0.3, 0.85, w.y));
					col = mix(col, wc, w.x * (0.95 - fl * 0.3));
				}
			}
		}
		// ferne Berge
		float vy = px.y + (kamera.y - 240.0) * 0.3;
		float bx = px.x - kamera.x * 0.82 + 900.0;
		float bh = 214.0 - 96.0 * berg(bx);
		float be = vy - bh;
		if (be > -1.0) {
			// Flanken: schräg laufende Grate, auf der einen Seite Licht, auf der anderen Schatten
			vec2 fl2 = vec2(bx + (vnoise(vec2(bx * 0.02, 4.0)) - 0.5) * be * 1.1, be);
			float g1 = grat(fl2) - grat(fl2 + vec2(3.0, 1.2));
			vec3 bc = planet == 1 ? vec3(0.24, 0.2, 0.28) : mix(vec3(0.43, 0.54, 0.77), dunst, 0.34);
			float hang = clamp(g1 * 1.5, -0.16, 0.16);
			bc *= 1.0 + hang;
			float grenze = 6.0 + (172.0 - bh) * 0.34 + (grat(vec2(fl2.x * 1.9 + 40.0, be * 0.5)) - 0.55) * 34.0;
			float schnee = smoothstep(1.2, -1.2, be - grenze) * smoothstep(182.0, 160.0, bh);
			if (planet != 1) bc = mix(bc, vec3(0.9, 0.94, 1.0) * (1.0 + hang * 0.6), schnee * 0.78);
			bc = mix(bc, dunst, smoothstep(10.0, 110.0, be) * (planet == 1 ? 0.2 : 0.75));
			col = mix(col, bc, smoothstep(-1.0, 0.4, be)); leucht *= 1.0 - smoothstep(-1.0, 0.4, be);
		}
		}
		col = col * (1.0 - wald.a) + wald.rgb; leucht *= 1.0 - wald.a;
	}
	if (d > 0.0 && !verdeckt) {
		// ---------- Wand
		vec4 l = texture(licht, cp / groesse);
		float hh = cp.y / groesse.y + (vnoise(cp / 30.0) - 0.5) * 0.04;
		vec3 ton = mix(vec3(0.27, 0.22, 0.27), vec3(0.13, 0.2, 0.27), smoothstep(0.46, 0.54, hh));
		ton = mix(ton, vec3(0.2, 0.13, 0.27), smoothstep(0.67, 0.74, hh));
		if (planet == 1) ton = mix(vec3(0.42, 0.37, 0.33), vec3(0.23, 0.2, 0.24), smoothstep(0.2, 0.8, hh));
		if (planet == 2) ton = mix(vec3(0.34, 0.48, 0.66), vec3(0.18, 0.25, 0.44), smoothstep(0.2, 0.8, hh));
		vec2 vers = kamera / CELL;
		vec4 fe = texture(w_fels, (cp - vers * 0.06) / 330.0 + 0.3);
		vec3 wand = ton * (0.9 + (fe.r - 0.5) * 0.8) * (1.0 - fe.b * 0.26);
		// ferne Hohlräume: dahinter noch eine Wand, blasser und langsamer
		vec2 q = cp - vers * 0.16;
		float loch = fbm(q / vec2(64.0, 40.0) + 3.0) + 0.1 * (vnoise(q / 7.0) - 0.5);
		float off = smoothstep(0.5, 0.53, loch) * smoothstep(20.0, 44.0, d);
		vec4 f2 = texture(w_fels, (cp - vers * 0.3) / 520.0);
		vec3 weit = ton * vec3(0.62, 0.66, 0.78) * (0.85 + (f2.r - 0.5) * 0.5) * (1.0 - f2.b * 0.16);
		weit = mix(weit, ton * 1.5, smoothstep(0.53, 0.72, loch) * 0.5);                    // Dunst in der Mitte
		wand *= 1.0 + 0.28 * smoothstep(0.44, 0.5, loch) * (1.0 - off) * smoothstep(20.0, 44.0, d);   // helle Lippe
		col = d > 0.6 ? mix(wand, weit, off) : mix(col, wand, smoothstep(0.0, 0.6, d));
		// Erdwand unter der Oberfläche
		if (planet == 0) {
			vec4 er = texture(w_erde, cp / 300.0);
			vec3 erd = mix(vec3(0.36, 0.23, 0.2), vec3(0.4, 0.32, 0.26), b0 == 5 ? 1.0 : 0.0) * (0.95 + (er.r - 0.5) * 1.5) * (1.0 - er.b * 0.5);
			float es = 1.0 - smoothstep(8.0, 24.0, d + (vnoise(cp / 11.0) - 0.5) * 16.0);
			col = mix(col, erd, es * smoothstep(0.0, 0.6, d));
		}
		// Manaadern
		if (planet == 0 && cp.y > surf + 40.0) {
			float v = texelFetch(hinten, ci, 0).g;
			float a = 1.0 - smoothstep(0.0, 0.055, abs(fbm(cp / 34.0 + 50.0) - 0.47));
			a *= smoothstep(0.6, 0.72, vnoise(cp / 70.0 + 20.0)) * (1.0 - off);
			float beat = 0.7 + 0.3 * sin(TIME * 1.3 + cp.x * 0.05 + cp.y * 0.03);
			a = pow(a, 5.0) * beat * smoothstep(0.35, 0.6, hh);
			col = mix(col, hh < 0.69 ? vec3(0.3, 0.85, 0.88) : vec3(0.72, 0.5, 1.0), a * 0.6);
			leucht = a * 0.6;
		}
		// Schatten an den Wänden, Tageslicht an den Eingängen
		col *= mix(1.22, 0.5, smoothstep(0.08, 0.72, l.r));
		col *= 1.0 + 0.9 * exp(-max(d, 0.0) / 26.0) * (1.0 - l.r) * umgebung;
		vec3 schein = vec3(0.16, 0.8, 0.9) * l.b * 2.0 + vec3(1.0, 0.4, 0.1) * l.a * 1.4;
		col += col * schein * 2.4 + schein * 0.1;
		leucht = max(leucht, clamp(max(l.b, l.a) * 1.5, 0.0, 0.6));
	}
	col = mix(col, col / max(umgebung, vec3(0.2)), clamp(leucht, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
