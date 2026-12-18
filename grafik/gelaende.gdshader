shader_type canvas_item;
// Gelände im Stil „weich“: Die Zellen werden nicht als Treppe gezeichnet, sondern als weiche Fläche
// (Belegung der vier nächsten Zellen geglättet überblendet). Muster aus gelaende_muster.png werden
// weich gefiltert, Kanten bekommen Licht oben, Schatten unten und einen farbigen Rand. Auf Erde unter
// freiem Himmel wächst eine Grasnarbe mit Halmen, in Höhlen ein Hauch Moos.
// Zellen-Byte wie in world.gd: Bits 0-6 Material, Bit 7 = gewachsen (fest im Gelände).

uniform sampler2D zellen : filter_nearest;   // R8, W x H (neue Welten 3072 x 640)
uniform sampler2D relief : filter_nearest;   // R = Körnung 0-3, G = Felsplatte 0-7, B >= 128 nahe der Oberfläche (Wert = Grasart des Bioms)
uniform sampler2D farben : filter_nearest;   // 128 x 16: Zeilen 0-13 Töne, 14 Akzent, 15 Info (Muster*16, Leuchten, Art)
uniform sampler2D muster : filter_nearest;   // 512 x 512, 16 Kacheln zu 128 (= 32 Zellen)
uniform vec3 umgebung = vec3(1.0);           // Farbe des CanvasModulate: Leuchtendes wird davon ausgenommen

uniform int W = 1024;
uniform int H = 512;

// Grasfarben je Biom (Blau-Kanal des Reliefs): 255 Wiese, 230 Dschungel, 205 Bambus, 180 Savanne, 155 Wüste, 130 Eis
void grasfarbe(float b, out vec3 g0, out vec3 g1) {
	int k = int(b * 255.0 + 0.5);
	if (k >= 243) { g0 = vec3(0.42, 0.76, 0.3); g1 = vec3(0.66, 0.9, 0.42); }
	else if (k >= 218) { g0 = vec3(0.2, 0.58, 0.26); g1 = vec3(0.38, 0.78, 0.32); }
	else if (k >= 193) { g0 = vec3(0.56, 0.8, 0.32); g1 = vec3(0.78, 0.94, 0.5); }
	else if (k >= 168) { g0 = vec3(0.78, 0.68, 0.3); g1 = vec3(0.95, 0.86, 0.48); }
	else if (k >= 143) { g0 = vec3(0.7, 0.66, 0.36); g1 = vec3(0.86, 0.82, 0.5); }
	else { g0 = vec3(0.82, 0.9, 0.96); g1 = vec3(0.97, 0.99, 1.0); }
}

int zelle(ivec2 c) {
	if (c.x < 0 || c.x >= W || c.y >= H) return 255;
	if (c.y < 0) return 0;
	return int(texelFetch(zellen, c, 0).r * 255.0 + 0.5);
}
vec4 info(int m) { return texelFetch(farben, ivec2(m, 15), 0); }
int art(int v) { return int(info(v & 127).b * 255.0 + 0.5) & 7; }       // 1 Pulver, 2 flüssig, 3 fest
bool fluessig(int v) { return v != 0 && v != 255 && art(v) == 2; }
float voll(int v) { return (v == 0 || fluessig(v) || (v != 255 && texelFetch(farben, ivec2(v & 127, 1), 0).a < 0.5)) ? 0.0 : 1.0; }
float nass(int v) { return v == 0 ? 0.0 : 1.0; }
int musk(int v) { return v == 255 ? 10 : int(info(v & 127).r * 255.0 + 0.5) / 16; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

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
// halb B-Spline (glatte Kanten), halb geglättet-bilinear (einzelne Körner bleiben sichtbar)
vec4 bil(float t) { float s = t * t * (3.0 - 2.0 * t); return vec4(0.0, 1.0 - s, s, 0.0); }
vec4 bild(float t) { float d = 6.0 * t * (1.0 - t); return vec4(0.0, -d, d, 0.0); }

void fragment() {
	vec2 p = UV * vec2(float(W), float(H));         // Zellen, stufenlos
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
	float aa = max(fwidth(S), 0.02);
	vec2 tp = p * 4.0;                                 // Mustertexel
	vec4 outc = vec4(0.0);
	float leucht = 0.0;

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
		int k = musk(v);
		vec4 d = mus(k, tp);
		vec3 col = v == 255 ? vec3(0.3, 0.26, 0.4) : texelFetch(farben, ivec2(m, fest ? 7 : 1), 0).rgb;
		float str = fest ? 1.0 : 0.6;
		col *= 1.0 + (d.r - 0.5) * 1.6 * str;
		// weiches Licht aus dem Höhenkanal (von oben links)
		float hx = mus(k, tp + vec2(0.7, 0.0)).b - mus(k, tp - vec2(0.7, 0.0)).b;
		float hy = mus(k, tp + vec2(0.0, 0.7)).b - mus(k, tp - vec2(0.0, 0.7)).b;
		col *= 1.0 + clamp((hx + hy) * 1.1, -0.22, 0.22) * str;
		vec3 acc = texelFetch(farben, ivec2(m, 14), 0).rgb;
		float am = d.g * (fest ? 1.0 : 0.5);
		col = mix(col, acc * (0.8 + d.b * 0.45), am);
		leucht = inf.g * am;
		if (k == 6) leucht = inf.g * (0.45 + 0.55 * d.g);
		// Kante: Abstand zum Rand (in Zellen) und Richtung nach außen
		vec2 gr = vec2(Sx, Sy);
		float gl = max(length(gr), 0.001);
		float dist = (S - 0.5) / gl;
		vec2 aus = -gr / gl;                            // y zeigt nach unten
		float rim = 1.0 - smoothstep(0.0, 0.9, dist);
		float oben = clamp(-aus.y, 0.0, 1.0), unten = clamp(aus.y, 0.0, 1.0);
		col = mix(col, texelFetch(farben, ivec2(m, 12), 0).rgb, rim * oben * 0.85);
		col = mix(col, texelFetch(farben, ivec2(m, 13), 0).rgb, rim * unten * 0.5);
		col *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.18, dist));    // feiner farbiger Rand
		// Grasnarbe: gewachsene Erde unter freiem Himmel
		bool erde = fest && (k == 0 || k == 11);
		if (erde && oben > 0.55 && dist < 0.65) {
			bool frei = texelFetch(relief, c, 0).b > 0.5;
			float wel = 0.55 + 0.08 * sin(p.x * 3.0);
			if (dist < wel) {
				vec3 g0 = vec3(0.36, 0.72, 0.66), g1 = vec3(0.55, 0.88, 0.8);
				if (frei) grasfarbe(texelFetch(relief, c, 0).b, g0, g1);
				col = mix(g0, g1, smoothstep(wel, 0.0, dist));
				leucht = frei ? 0.0 : 0.25;
			}
		}
		outc = vec4(col, (v == 255 ? 1.0 : texelFetch(farben, ivec2(m, 1), 0).a) * smoothstep(0.5 - aa, 0.5 + aa, S));
	}

	if (outc.a < 0.999) {
		// ---------- Flüssigkeit (hinter dem Rand des festen Materials)
		int lv = 0;
		for (int k = 0; k < 16; k++) {
			int u = vv[(k < 4 ? 5 + (k % 2) + (k / 2) * 4 : k)];
			if (fluessig(u)) { lv = u; break; }
		}
		float wave = 0.06 * sin(p.x * 1.7 + TIME * 2.6) + 0.05 * sin(p.x * 0.7 - TIME * 1.3);
		if (lv != 0 && L > 0.5 + wave) {
			int m = lv & 127;
			vec4 inf = info(m);
			vec4 w = mus(13, tp + vec2(TIME * 7.0, sin(TIME * 0.7 + p.x * 0.2) * 2.0));
			vec3 base = texelFetch(farben, ivec2(m, 1), 0).rgb;
			bool lava = inf.g > 0.5;
			vec3 col = base * (0.94 + (w.r - 0.5) * 0.7);
			float lg = max(length(vec2(Lx, Ly)), 0.001);
			float dist = (L - 0.5 - wave) / lg;
			bool oberfl = Ly / lg > 0.5;
			if (lava) {
				vec4 w2 = mus(13, tp * 0.5 + vec2(TIME * 2.0, 0.0));
				float hot = clamp(w2.b * 1.6 - 0.35 + 0.25 * sin(TIME * 1.8 + p.x * 0.3), 0.0, 1.0);
				col = mix(vec3(0.9, 0.35, 0.16), mix(vec3(1.0, 0.6, 0.25), vec3(1.0, 0.93, 0.6), hot * hot), smoothstep(0.1, 0.6, hot));
				leucht = 0.45 + 0.55 * hot;
			} else {
				col = mix(col, vec3(0.85, 0.96, 1.0), w.g * 0.4);
				if (oberfl && dist < 0.35) col = mix(col, vec3(0.92, 0.98, 1.0), 0.6 * (1.0 - dist / 0.35));
			}
			float al = (lava ? 1.0 : 0.82) * smoothstep(0.0, 0.08, dist);
			float na = outc.a + al * (1.0 - outc.a);
			outc = vec4((outc.rgb * outc.a + col * al * (1.0 - outc.a)) / max(na, 0.001), na);
		}
	}

	if (outc.a < 0.999) {
		// ---------- Grashalme und Blumen über der Grasnarbe
		ivec2 below = ivec2(c.x, c.y + 1);
		int u = zelle(c);
		if (u == 0) {
			int vb = zelle(below);
			if (vb >= 128 && vb != 255 && (musk(vb) == 0 || musk(vb) == 11) && texelFetch(relief, below, 0).b > 0.5) {
				float bx = p.x * 5.0;
				float id = floor(bx);
				float h = hash(vec2(id, 7.0));
				float sway = sin(TIME * 1.7 + id * 0.31) * 0.08;
				float fx = fract(bx) - 0.5 + sway * (float(c.y + 1) - p.y) * 4.0;
				float hoehe = 0.3 + h * h * 0.65;
				float y = float(c.y + 1) - p.y;             // Höhe über der Zellkante
				float breit = 0.42 * (1.0 - y / hoehe);
				vec3 h0, h1;
				float gb = texelFetch(relief, below, 0).b;
				grasfarbe(gb, h0, h1);
				bool savanne = gb < 0.73 && gb > 0.66;
				if (savanne) { hoehe *= 1.6; breit = 0.42 * (1.0 - y / hoehe); }   // hohes, trockenes Gras
				if (y < hoehe && abs(fx) < breit) {
					vec3 g = mix(h0, h1 * 1.05, y / hoehe);
					outc = vec4(mix(g, outc.rgb, outc.a), 1.0);
				}
				if (hash(vec2(id, 3.0)) > (gb > 0.95 ? 0.93 : 0.985)) {
					vec2 bl = vec2(id / 5.0 + 0.1, float(c.y + 1) - 0.62);
					float r = length((p - bl) * vec2(1.0, 1.0));
					if (r < 0.13) {
						vec3 bc = hash(vec2(id, 5.0)) > 0.5 ? vec3(1.0, 0.98, 1.0) : vec3(1.0, 0.72, 0.82);
						outc = vec4(r < 0.05 ? vec3(1.0, 0.85, 0.3) : bc, 1.0);
					}
				}
			}
		}
	}
	// weicher Schatten ums Gelände (nicht oben, damit der Himmel sauber bleibt)
	if (outc.a < 0.999 && S > 0.12) {
		float sh = smoothstep(0.12, 0.5, S) * 0.3 * clamp(1.0 - Sy / max(length(vec2(Sx, Sy)), 0.001), 0.0, 1.0);
		outc = vec4(mix(vec3(0.16, 0.12, 0.3), outc.rgb, outc.a), outc.a + sh * (1.0 - outc.a));
	}
	if (outc.a < 0.01) discard;
	outc.rgb = mix(outc.rgb, outc.rgb / max(umgebung, vec3(0.2)), clamp(leucht, 0.0, 1.0));
	COLOR = outc;
}
