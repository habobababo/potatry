shader_type canvas_item;
// Gelände: Die Zellen werden als weiche Fläche gezeichnet (Belegung der Nachbarzellen geglättet überblendet, dazu ein
// leichtes Wackeln gegen Treppen). Fels, Erde und Platten kommen aus großen Flächen (welt_*.png, 256 Zellen je Kachel),
// alles andere aus gelaende_muster.png. Die Lichtkarte dunkelt das Innere des Gesteins ab und streut den Schein von Lava
// und Kristallen. Unter freiem Himmel wächst eine dicke Grasnarbe, in Höhlen Moos in der Farbe der Schicht.
// Zellen-Byte wie in world.gd: Bits 0-6 Material, Bit 7 = gewachsen (fest im Gelände).

uniform sampler2DArray zellen : filter_nearest;   // R8, W x H in Lagen zu 128 Zeilen
uniform sampler2D relief : filter_nearest;   // R = Körnung 0-3, B >= 128 nahe der Oberfläche (Wert = Grasart des Bioms)
uniform sampler2D farben : filter_nearest;   // 128 x 16: Zeilen 0-13 Töne, 14 Akzent, 15 Info (Muster*16, Leuchten, Art, 255 - 64*Merkmale)
uniform sampler2D muster : filter_nearest;   // 512 x 512, 16 Kacheln zu 128 (= 32 Zellen)
uniform sampler2D w_fels : filter_linear_mipmap, repeat_enable;
uniform sampler2D w_fels2 : filter_linear_mipmap, repeat_enable;   // mittlere Tiefe
uniform sampler2D w_fels3 : filter_linear_mipmap, repeat_enable;   // ganz unten
uniform sampler2D w_laub : filter_linear_mipmap, repeat_enable;    // Blätter, 128 Zellen je Kachel
uniform sampler2D w_erde : filter_linear_mipmap, repeat_enable;
uniform sampler2D w_platten : filter_linear_mipmap, repeat_enable;
uniform sampler2D licht0 : filter_linear, repeat_disable;   // Lichtkarte scharf
uniform sampler2D licht : filter_linear, repeat_disable;    // Lichtkarte weich
uniform vec3 umgebung = vec3(1.0);           // Farbe des CanvasModulate: Leuchtendes wird davon ausgenommen
uniform int planet = 0;
uniform int W = 1024;
uniform int H = 512;
uniform int tief = 0;                         // 1 = fünf Schichten (Welten ab Kartenversion 4)
uniform vec4 grenzen = vec4(600.0, 1250.0, 1900.0, 2550.0);

// Anteil der Schichten 1 bis 4 an dieser Höhe, weich über die harte Grenze
vec4 lagen(float y) { return smoothstep(grenzen - 10.0, grenzen + 10.0, vec4(y)); }

// Grasfarben je Biom (Blau-Kanal des Reliefs): 255 Wiese, 230 Dschungel, 205 Bambus, 180 Savanne, 155 Wüste, 130 Eis
void grasfarbe(float b, out vec3 g0, out vec3 g1) {
	int k = int(b * 255.0 + 0.5);
	if (k >= 243) { g0 = vec3(0.2, 0.46, 0.2); g1 = vec3(0.56, 0.8, 0.3); }
	else if (k >= 218) { g0 = vec3(0.07, 0.32, 0.2); g1 = vec3(0.25, 0.64, 0.28); }
	else if (k >= 193) { g0 = vec3(0.34, 0.52, 0.18); g1 = vec3(0.72, 0.86, 0.36); }
	else if (k >= 168) { g0 = vec3(0.58, 0.42, 0.16); g1 = vec3(0.93, 0.78, 0.36); }
	else if (k >= 143) { g0 = vec3(0.56, 0.46, 0.22); g1 = vec3(0.82, 0.74, 0.4); }
	else { g0 = vec3(0.62, 0.76, 0.9); g1 = vec3(0.97, 0.99, 1.0); }
}

// Relief: reicht nur bis unter die Oberfläche, tiefer wiederholt sich die Körnung, und Gras gibt es dort keins
vec4 rel(ivec2 c) {
	int rh = textureSize(relief, 0).y;
	c = clamp(c, ivec2(0), ivec2(W, H) - 1);
	return c.y < rh ? texelFetch(relief, c, 0) : vec4(texelFetch(relief, ivec2(c.x, c.y % rh), 0).r, 0.0, 0.0, 1.0);
}

int zelle(ivec2 c) {
	if (c.x < 0 || c.x >= W || c.y >= H) return 255;
	if (c.y < 0) return 0;
	return int(texelFetch(zellen, ivec3(c.x, c.y & 127, c.y >> 7), 0).r * 255.0 + 0.5);
}
vec4 info(int m) { return texelFetch(farben, ivec2(m, 15), 0); }
int art(int v) { return int(info(v & 127).b * 255.0 + 0.5) & 7; }       // 1 Pulver, 2 flüssig, 3 fest
bool fluessig(int v) { return v != 0 && v != 255 && art(v) == 2; }
float voll(int v) { return (v == 0 || fluessig(v) || (v != 255 && texelFetch(farben, ivec2(v & 127, 1), 0).a < 0.5)) ? 0.0 : 1.0; }
float nass(int v) { return v == 0 ? 0.0 : 1.0; }
int musk(int v) { return v == 255 ? 10 : int(info(v & 127).r * 255.0 + 0.5) / 16; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Muster weich: bilinear zwischen vier Texeln, Kachel wiederholt sich (128 Texel = 32 Zellen)
vec4 mus(int k, vec2 tp) {
	vec2 q = tp - 0.5; ivec2 i = ivec2(floor(q)); vec2 f = fract(q);
	ivec2 o = ivec2((k % 4) * 128, (k / 4) * 128);
	vec4 a = texelFetch(muster, o + ivec2(i.x & 127, i.y & 127), 0);
	vec4 b = texelFetch(muster, o + ivec2((i.x + 1) & 127, i.y & 127), 0);
	vec4 c = texelFetch(muster, o + ivec2(i.x & 127, (i.y + 1) & 127), 0);
	vec4 d = texelFetch(muster, o + ivec2((i.x + 1) & 127, (i.y + 1) & 127), 0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// B-Spline-Gewichte (4 Stützstellen) und ihre Ableitungen
vec4 bsw(float t) {
	float u = 1.0 - t;
	return vec4(u * u * u, 3.0 * t * t * t - 6.0 * t * t + 4.0, -3.0 * t * t * t + 3.0 * t * t + 3.0 * t + 1.0, t * t * t) / 6.0;
}
vec4 bsd(float t) {
	float u = 1.0 - t;
	return vec4(-0.5 * u * u, 1.5 * t * t - 2.0 * t, -1.5 * t * t + t + 0.5, 0.5 * t * t);
}
vec4 bil(float t) { float s = t * t * (3.0 - 2.0 * t); return vec4(0.0, 1.0 - s, s, 0.0); }
vec4 bild(float t) { float d = 6.0 * t * (1.0 - t); return vec4(0.0, -d, d, 0.0); }

// Farbton des Gesteins je Schicht: oben warm, in der Mitte kühl, ganz unten violett
vec3 schicht(float y) {
	if (planet > 0) return vec3(1.0);
	if (tief == 1) {
		vec4 l = lagen(y);
		vec3 q = mix(vec3(1.1, 1.02, 0.95), vec3(0.82, 0.97, 1.06), l.x);
		q = mix(q, vec3(0.62, 1.02, 1.1), l.y);
		q = mix(q, vec3(1.22, 0.74, 0.62), l.z);
		return mix(q, vec3(0.86, 0.7, 1.12), l.w);
	}
	float h = float(H), wob = y;
	vec3 t = mix(vec3(1.1, 1.02, 0.95), vec3(0.82, 0.97, 1.06), smoothstep(0.47, 0.53, wob / h));
	return mix(t, vec3(0.96, 0.82, 1.03), smoothstep(0.68, 0.73, wob / h));
}

// Fels je Schicht: oben kantig, in der Mitte schräg geschichtet, unten dunkel und rau (Grenzen wie in schicht())
vec4 felsbild(vec2 gp, float y) {
	if (planet > 0) return texture(w_fels, gp);
	float h = y / float(H), a = smoothstep(0.47, 0.53, h), b = smoothstep(0.68, 0.73, h);
	if (tief == 1) { vec4 l = lagen(y); a = l.x; b = l.z; }
	if (a <= 0.0) return texture(w_fels, gp);
	if (b >= 1.0) return texture(w_fels3, gp);
	vec4 d = texture(w_fels2, gp);
	if (a < 1.0) d = mix(texture(w_fels, gp), d, a);
	return b > 0.0 ? mix(d, texture(w_fels3, gp), b) : d;
}

void fragment() {
	vec2 welt = vec2(float(W), float(H));
	vec2 p0 = UV * welt;                              // Zellen, stufenlos
	vec2 luv = p0 / welt;
	vec4 l0 = texture(licht0, luv), l1 = texture(licht, luv);
	// Laub bekommt ausgefranste Ränder, gewachsener Boden ein leichtes Wackeln
	vec2 wob = vec2(vn(p0 * 0.75) + 0.5 * vn(p0 * 1.9 + 9.0), vn(p0 * 0.75 + 31.0) + 0.5 * vn(p0 * 1.9 + 43.0)) - 0.75;
	float laubig = smoothstep(0.02, 0.2, l0.g);
	int mitte = zelle(ivec2(floor(p0)));
	float stark = mix((mitte >= 128 || mitte == 0) ? 0.75 : 0.0, 1.7, laubig);
	vec2 p = p0 + wob * stark;
	if (p.y > welt.y - 2.0) p = p0;
	ivec2 c = ivec2(floor(p));
	vec2 q = p - 0.5;
	ivec2 c0 = ivec2(floor(q)) - ivec2(1);
	vec2 f = fract(q);
	vec4 wx = 0.8 * bsw(f.x) + 0.2 * bil(f.x), wy = 0.8 * bsw(f.y) + 0.2 * bil(f.y);
	vec4 dx = 0.8 * bsd(f.x) + 0.2 * bild(f.x), dy = 0.8 * bsd(f.y) + 0.2 * bild(f.y);
	int vv[16];
	float S = 0.0, Sx = 0.0, Sy = 0.0, L = 0.0, Lx = 0.0, Ly = 0.0;
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			int v = zelle(c0 + ivec2(i, j));
			vv[j * 4 + i] = v;
			float o = voll(v), n = nass(v);
			S += o * wx[i] * wy[j]; Sx += o * dx[i] * wy[j]; Sy += o * wx[i] * dy[j];
			L += n * wx[i] * wy[j]; Lx += n * dx[i] * wy[j]; Ly += n * wx[i] * dy[j];
		}
	}
	float aa = clamp(fwidth(S), 0.02, 0.3);
	vec2 tp = p * 4.0;                                 // Mustertexel
	vec4 outc = vec4(0.0);
	float leucht = 0.0;
	vec3 schein = vec3(0.1, 0.62, 0.72) * l1.b * 2.2 + vec3(1.0, 0.36, 0.08) * l1.a * 1.5;

	if (S > 0.5 - aa) {
		// ---------- festes oder loses Material: das Material mit dem größten Anteil hier (weiche Grenzen)
		int v = 0; float best = -1.0;
		for (int k = 0; k < 4; k++) {
			int ck = vv[(1 + k / 2) * 4 + 1 + k % 2];
			if (voll(ck) < 0.5) continue;
			float sum = 0.0;
			for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) {
				int u = vv[j * 4 + i];
				if (u == ck || (u != 255 && ck != 255 && (u & 127) == (ck & 127))) sum += wx[i] * wy[j];
			}
			if (sum > best) { best = sum; v = ck; }
		}
		if (best < 0.0) {
			for (int k = 0; k < 16; k++) if (voll(vv[k]) > 0.5) { v = vv[k]; break; }
		}
		int m = v == 255 ? 0 : v & 127;
		bool fest = v >= 128 || v == 255;
		vec4 inf = info(m);
		int merk = v == 255 ? 0 : int((1.0 - inf.a) * 4.0 + 0.5);
		int k = musk(v);
		bool pflanze = fest && (merk & 1) == 1;
		bool laub = pflanze && k == 5;
		vec3 base = v == 255 ? vec3(0.24, 0.21, 0.32) : texelFetch(farben, ivec2(m, fest ? 7 : 1), 0).rgb;
		if (planet == 1 && k == 3) base = vec3(0.75, 0.68, 0.55);       // Erz auf dem Mond sitzt im Mondgestein
		vec3 acc = texelFetch(farben, ivec2(m, 14), 0).rgb;
		vec3 col = base;
		// Kante: Abstand zum Rand (in Zellen) und Richtung nach außen
		vec2 gr = vec2(Sx, Sy);
		float gl = max(length(gr), 0.001);
		float dist = (S - 0.5) / gl;
		vec2 aus = -gr / gl;                            // y zeigt nach unten
		float oben = clamp(-aus.y, 0.0, 1.0), unten = clamp(aus.y, 0.0, 1.0);
		float einsenk = smoothstep(0.52, 0.97, l1.r);
		bool stein = k == 2 || k == 3 || k == 9 || k == 10, erde = k == 0 || k == 11;
		vec2 gp = (p0 + wob * 0.4) / (stein && k != 9 ? 205.0 : 256.0) + 0.018 * vec2(sin(p0.y * 0.023 + p0.x * 0.007), sin(p0.x * 0.019));

		if (laub) {
			// Laub: Büschel mit Licht von oben links, innen und unten satt und dunkel
			float h1 = texture(licht, luv + vec2(-7.0, -10.0) / welt).g, h2 = texture(licht, luv + vec2(4.0, 8.0) / welt).g;
			float hell = 0.5 + clamp((h2 - h1) * 0.95, -0.34, 0.3);
			hell = clamp(hell + (texture(w_laub, p0 / 128.0).r - 0.5) * 1.15, 0.0, 1.0);
			vec3 dunkel = base * vec3(0.34, 0.47, 0.5), licht_f = min(base * vec3(1.3, 1.22, 0.95) + vec3(0.06, 0.06, 0.0), vec3(1.0));
			col = mix(dunkel, base * 0.88, smoothstep(0.02, 0.55, hell));
			col = mix(col, licht_f, smoothstep(0.5, 1.0, hell));
			col *= 1.0 - 0.4 * (1.0 - smoothstep(0.0, 0.3, dist));
		} else if (pflanze) {
			// Stämme und Halme: Rinde, rund beleuchtet
			float rinde = vn(vec2(p.x * 2.6, p.y * 0.34)) * 0.6 + vn(vec2(p.x * 5.0 + 3.0, p.y * 0.9)) * 0.4;
			col *= 0.72 + 0.5 * rinde;
			float rand = 1.0 - smoothstep(0.0, 1.7, dist);
			col *= 1.0 - aus.x * rand * 0.42 - 0.06;
			col *= mix(1.0, 0.62, smoothstep(0.08, 0.5, l1.g) * 0.8);       // Schatten unter der Krone
			col *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.22, dist));
		} else {
			if (fest && (stein || erde)) {
				float gross = vn(p0 / 46.0) * 0.6 + vn(p0 / 17.0 + 7.0) * 0.4 - 0.5;
				vec4 d = k == 9 ? texture(w_platten, gp) : (erde ? texture(w_erde, gp) : felsbild(gp, p0.y + gross * 26.0));
				if (stein) {
					col *= k == 9 ? vec3(1.0) : schicht(p0.y + gross * 26.0);
					col *= 1.0 + gross * 0.34;
					col = mix(col, col * vec3(1.1, 1.0, 0.88), smoothstep(0.1, 0.4, gross));
				} else col *= (1.0 + gross * 0.3) * mix(vec3(1.0), schicht(p0.y), 0.7);
				col *= 1.0 + (d.r - 0.5) * (k == 9 ? 1.6 : (erde ? 1.4 : 1.25));
				col = mix(col, col * vec3(0.36, 0.34, 0.5), d.b * (erde ? 0.6 : 0.5));
				if (erde) col = mix(col, vec3(0.66, 0.6, 0.6) * (0.55 + d.r * 0.8), d.g * 0.8);
				if (k != 9) {
					// Krümel und Splitter: ein paar Zellen weit liegt das eine im anderen
					vec2 str = vec2(vn(p0 * 0.62 + 11.0) + 0.5 * vn(p0 * 1.7), vn(p0 * 0.62 + 71.0) + 0.5 * vn(p0 * 1.7 + 33.0)) - 0.75;
					int u = zelle(ivec2(floor(p0 + str * 9.0)));
					if (u >= 128 && u != 255 && (u & 127) != m) {
						int ku = musk(u); bool eu = ku == 0 || ku == 11;
						if (eu != erde && (eu || ku == 2 || ku == 3)) {
							vec3 cu = texelFetch(farben, ivec2(u & 127, 7), 0).rgb * schicht(p0.y) * (0.82 + 0.36 * vn(p0 * 1.3 + 3.0));
							col = mix(col, cu * (0.75 + d.r * 0.5), eu ? 0.48 : 0.4);
						}
					}
				}
				if (k != 9 && best < 0.96) {
					// Grenze zu anderem gewachsenen Boden: beide Materialien greifen körnig ineinander
					int v2 = 0; float w2 = 0.0, teil = 0.0;
					for (int n = 0; n < 16; n++) {
						int u = vv[n]; float w = wx[n % 4] * wy[n / 4];
						if (u >= 128 && u != 255 && (u & 127) != m && voll(u) > 0.5 && w > w2) { w2 = w; v2 = u; }
					}
					int k2 = musk(v2);
					bool erde2 = k2 == 0 || k2 == 11;
					if (v2 != 0 && (erde2 || k2 == 2 || k2 == 3) && (int((1.0 - info(v2 & 127).a) * 4.0 + 0.5) & 1) == 0) {
						for (int n = 0; n < 16; n++) if (vv[n] >= 128 && vv[n] != 255 && (vv[n] & 127) == (v2 & 127)) teil += wx[n % 4] * wy[n / 4];
						vec2 gp2 = (p0 + wob * 0.4) / (erde2 ? 256.0 : 205.0) + 0.018 * vec2(sin(p0.y * 0.023 + p0.x * 0.007), sin(p0.x * 0.019));
						vec4 e2 = erde2 ? texture(w_erde, gp2) : felsbild(gp2, p0.y + gross * 26.0);
						vec3 c2 = texelFetch(farben, ivec2(v2 & 127, 7), 0).rgb;
						if (erde2) c2 *= (1.0 + gross * 0.3) * mix(vec3(1.0), schicht(p0.y), 0.7);
						else { c2 *= schicht(p0.y + gross * 26.0) * (1.0 + gross * 0.34); c2 = mix(c2, c2 * vec3(1.1, 1.0, 0.88), smoothstep(0.1, 0.4, gross)); }
						c2 *= 1.0 + (e2.r - 0.5) * (erde2 ? 1.4 : 1.25);
						float korn = (vn(p0 * 0.9 + 5.0) - 0.5) * 0.5 + (vn(p0 * 2.7) - 0.5) * 0.5;
						float an = teil / max(teil + best, 0.001);
						an = smoothstep(0.24, 0.76, an + (m < (v2 & 127) ? korn : -korn));
						col = mix(col, c2, an);
						if (erde != erde2) col *= 1.0 - 0.2 * (1.0 - abs(an * 2.0 - 1.0));   // leichter Schatten zwischen Erde und Fels
					}
				}
				if ((merk & 2) == 2) {
					d.g = max(d.g, max(texture(w_platten, gp + vec2(0.41, 0.0)).g, texture(w_platten, gp + vec2(0.73, 0.0)).g) * (1.0 - d.b));
					// Runen atmen langsam
					float puls = 0.65 + 0.35 * sin(TIME * 1.1 + p.x * 0.05 + p.y * 0.11);
					col = mix(col, acc, d.g * puls); leucht = d.g * puls;
				} else if (!erde && k != 9) col += d.g * 0.16;
				if (k == 3 || k == 11) {
					// Erz und Knollen: Brocken sitzen im Gestein, mit dunklem Saum
					vec4 e = mus(k, tp);
					float saum = smoothstep(0.0, 0.5, mus(k, tp + vec2(1.6, 2.2)).g) * (1.0 - e.g);
					col *= 1.0 - saum * 0.5;
					vec3 br = acc * (0.5 + e.b * 0.75);
					br = mix(br, vec3(1.0, 0.98, 0.92), smoothstep(0.86, 1.0, e.b) * 0.65);
					col = mix(col, br, e.g);
					leucht = max(leucht, inf.g * e.g);
					einsenk *= 1.0 - 0.55 * e.g;
				}
			} else {
				float str = fest ? 1.0 : 0.75;
				vec4 d = mus(k, tp);
				col *= 1.0 + (d.r - 0.5) * (k == 1 ? 0.7 : 1.9) * str;
				float hx = mus(k, tp + vec2(0.7, 0.0)).b - mus(k, tp - vec2(0.7, 0.0)).b;
				float hy = mus(k, tp + vec2(0.0, 0.7)).b - mus(k, tp - vec2(0.0, 0.7)).b;
				col *= 1.0 + clamp((hx + hy) * (k == 1 ? 0.45 : 1.2), -0.26, 0.26) * str;
				// Sand und Schnee: weiche Wellen statt Flecken
				if (k == 1) col *= 0.97 + 0.07 * sin(p0.y * 1.1 + 5.0 * vn(p0 / vec2(19.0, 11.0)) + p0.x * 0.12) + 0.14 * (vn(p0 / 13.0) - 0.5);
				float am = d.g * (fest ? 1.0 : 0.5);
				col = mix(col, acc * (0.8 + d.b * 0.45), am);
				leucht = inf.g * am;
				if (k == 6) leucht = inf.g * (0.45 + 0.55 * d.g);
				if (!fest) { int korn = int(rel(c).r * 255.0 + 0.5); col *= 0.93 + 0.05 * float(korn); }
				if (fest && k != 6 && k != 8) col *= 1.0 + (vn(p0 / 22.0) - 0.5) * 0.18;
				if (inf.g > 0.05) einsenk *= 0.3;
			}
			// Volumen: breite Licht- und Schattenseite, Dunkel im Inneren
			if (fest) {
				float lo = texture(licht, luv - vec2(3.0, 7.0) / welt).r, lu = texture(licht, luv + vec2(3.0, 7.0) / welt).r;
				col *= 1.0 + clamp((lu - lo) * 0.75, -0.3, 0.26);
				col = mix(col, col * vec3(0.5, 0.47, 0.62), einsenk * (k == 8 ? 0.2 : 0.8));
			}
			float rim = 1.0 - smoothstep(0.12, 1.05, dist);
			col = mix(col, texelFetch(farben, ivec2(m, 12), 0).rgb * (stein ? schicht(p0.y) : vec3(1.0)), rim * oben * 0.6);
			col *= 1.0 - rim * unten * 0.4;
			if (fest) col *= 1.0 - 0.55 * (1.0 - smoothstep(0.02, 0.26, dist));      // dunkler, feiner Umriss
			else col *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.2, dist));
			// Bewuchs
			if (fest && (erde || (stein && k != 9))) {
				float rb = rel(c).b;
				if (erde && rb > 0.5) {
					// Oberkante der beiden nächsten Spalten, dazwischen weich: daran hängt die Grasnarbe
					float xs = p.x - 0.5; int xa = int(floor(xs)); float fx = xs - float(xa);
					float t2[2];
					for (int s = 0; s < 2; s++) {
						float tt = 6.0;
						for (int n = 0; n < 6; n++) if (voll(zelle(ivec2(xa + s, c.y - n))) < 0.5) { tt = float(n - 1); break; }
						t2[s] = tt;
					}
					float unter = mix(t2[0], t2[1], smoothstep(0.0, 1.0, fx)) + fract(p.y);
					float lang = 1.0 + 1.5 * vn(vec2(p.x * 0.9, 3.0)) + 1.0 * abs(fract(p.x * 0.8 + vn(vec2(p.x * 0.3, 1.0))) - 0.5);
					if (t2[0] > 5.0 && t2[1] > 5.0) unter = 99.0;
					if (unter < lang) {
						vec3 g0, g1; grasfarbe(rb, g0, g1);
						float t = clamp(unter / lang, 0.0, 1.0);
						vec3 g = mix(g1, g0, smoothstep(0.0, 0.95, t));
						g *= 0.86 + 0.3 * vn(vec2(p.x * 3.2, p.y * 0.8));
						col = mix(col * 0.55, g, smoothstep(0.0, 0.16, lang - unter));
					}
				} else if (rb < 0.5 && oben > 0.45 && planet == 0) {
					float fl = smoothstep(0.42, 0.6, vn(vec2(p.x * 0.075, p.y * 0.05)));
					float dick = (0.45 + 0.5 * vn(vec2(p.x * 1.1, 8.0))) * fl;
					if (dist < dick) {
						float hh = p.y / float(H);
						if (tief == 1) { vec4 l = lagen(p.y); hh = l.x < 0.5 ? 0.3 : l.z < 0.5 ? 0.6 : 0.9; }
						vec3 mo = hh < 0.5 ? vec3(0.42, 0.62, 0.3) : (hh < 0.705 ? vec3(0.16, 0.66, 0.62) : (tief == 1 && p.y < grenzen.w ? vec3(0.9, 0.42, 0.2) : vec3(0.66, 0.36, 0.78)));
						col = mix(mo * 1.15, mo * 0.5, clamp(dist / max(dick, 0.01), 0.0, 1.0));
						leucht = max(leucht, hh < 0.5 ? 0.0 : 0.22);
					}
				}
			}
		}
		col += col * schein * 1.5 + schein * 0.1;
		leucht = max(leucht, clamp(max(l1.b * 1.4, l1.a * 1.2), 0.0, 0.55));
		outc = vec4(col, (v == 255 ? 1.0 : texelFetch(farben, ivec2(m, 1), 0).a) * smoothstep(0.5 - aa, 0.5 + aa, S));
	}

	if (outc.a < 0.999) {
		// ---------- Flüssigkeit (hinter dem Rand des festen Materials)
		int lv = 0;
		for (int k = 0; k < 16; k++) {
			int u = vv[(k < 4 ? 5 + (k % 2) + (k / 2) * 4 : k)];
			if (fluessig(u)) { lv = u; break; }
		}
		float wave = 0.06 * sin(p0.x * 1.7 + TIME * 2.6) + 0.05 * sin(p0.x * 0.7 - TIME * 1.3);
		if (lv != 0 && L > 0.5 + wave) {
			int m = lv & 127;
			vec4 inf = info(m);
			vec3 base = texelFetch(farben, ivec2(m, 1), 0).rgb;
			bool lava = inf.g > 0.5;
			float lg = max(length(vec2(Lx, Ly)), 0.001);
			float dist = (L - 0.5 - wave) / lg;
			bool oberfl = Ly / lg > 0.5;
			// Wie viel Flüssigkeit steht darüber? Unten wird es dunkler
			float t = 0.0; int st = 2;
			for (int n = 0; n < 6; n++) { int u = zelle(ivec2(int(p0.x), int(p0.y) - st)); if (!fluessig(u)) break; t += 1.0; st = st * 2 - n / 3; }
			t = clamp((t + vn(p0 * 0.2) - 0.5) / 6.0, 0.0, 1.0);
			vec3 col;
			if (lava) {
				float n1 = vn(p0 * 0.22 + vec2(TIME * 0.22, TIME * 0.05)), n2 = vn(p0 * 0.6 - vec2(TIME * 0.3, 0.0));
				float hot = clamp(n1 * 0.75 + n2 * 0.4 - t * 0.15, 0.0, 1.0);
				col = mix(vec3(0.62, 0.12, 0.08), vec3(1.0, 0.45, 0.12), smoothstep(0.3, 0.55, hot));
				col = mix(col, vec3(1.0, 0.86, 0.42), smoothstep(0.6, 0.85, hot));
				if (oberfl) col = mix(col, vec3(1.0, 0.93, 0.6), 1.0 - smoothstep(0.1, 0.9, dist));
				leucht = 0.9;
			} else {
				float kaust = pow(1.0 - abs(vn(p0 * vec2(0.28, 0.2) + vec2(TIME * 0.25, 0.0)) - vn(p0 * vec2(0.24, 0.3) - vec2(TIME * 0.2, 5.0))), 9.0);
				col = mix(base * 1.04, base * vec3(0.28, 0.42, 0.68), t);
				col += vec3(0.5, 0.75, 0.8) * kaust * 0.22 * (1.0 - t);
				if (oberfl) col = mix(col, vec3(0.9, 0.98, 1.0), 0.75 * (1.0 - smoothstep(0.05, 0.55, dist)));
			}
			float al = (lava ? 1.0 : mix(0.72, 0.92, t)) * smoothstep(0.0, 0.08, dist);
			float na = outc.a + al * (1.0 - outc.a);
			outc = vec4((outc.rgb * outc.a + col * al * (1.0 - outc.a)) / max(na, 0.001), na);
		}
	}

	if (outc.a < 0.999 && zelle(ivec2(floor(p0))) == 0) {
		// ---------- Grashalme: bis zwei Zellen hoch, hinter dem Boden
		ivec2 cc = ivec2(floor(p0));
		int tiefe = voll(zelle(cc + ivec2(0, 1))) > 0.5 ? 1 : 2;
		ivec2 below = cc + ivec2(0, tiefe);
		int vb = zelle(below);
		if (vb >= 128 && vb != 255 && (musk(vb) == 0 || musk(vb) == 11) && rel(below).b > 0.5) {
			float gb = rel(below).b;
			vec3 h0, h1; grasfarbe(gb, h0, h1);
			bool savanne = gb < 0.73 && gb > 0.66;
			float y = float(below.y) - p0.y + 0.25;             // Höhe über der Zellkante
			for (int s = 0; s < 2; s++) {
				float bx = p0.x * (s == 0 ? 2.1 : 3.3) + float(s) * 0.37;
				for (int n = -1; n <= 1; n++) {
					float id = floor(bx) + float(n);
					float h = hash(vec2(id, 7.0 + float(s)));
					float hoehe = (0.55 + h * h * 1.25) * (savanne ? 1.25 : 1.0) * (s == 0 ? 1.0 : 0.7);
					float neig = (hash(vec2(id, 2.0)) - 0.5) * 1.1 + sin(TIME * 1.5 + id * 0.31) * 0.22;
					float rel = y / hoehe;
					float dxh = bx - (id + 0.5) - neig * rel * rel;
					if (rel < 1.0 && abs(dxh) < 0.36 * (1.0 - rel)) {
						vec3 g = mix(h0 * (s == 0 ? 0.95 : 1.1), h1, rel * (s == 0 ? 0.75 : 1.0));
						outc = vec4(mix(g, outc.rgb, outc.a), 1.0);
					}
				}
			}
		}
	}
	// weicher Schatten ums Gelände (nicht oben, damit der Himmel sauber bleibt)
	if (outc.a < 0.999 && S > 0.1 && laubig < 0.5) {
		float sh = smoothstep(0.1, 0.5, S) * 0.45 * clamp(1.0 - Sy / max(length(vec2(Sx, Sy)), 0.001), 0.0, 1.0);
		outc = vec4(mix(vec3(0.07, 0.05, 0.14), outc.rgb, outc.a), outc.a + sh * (1.0 - outc.a));
	}
	if (outc.a < 0.01) discard;
	outc.rgb = mix(outc.rgb, outc.rgb / max(umgebung, vec3(0.2)), clamp(leucht, 0.0, 1.0));
	COLOR = outc;
}
