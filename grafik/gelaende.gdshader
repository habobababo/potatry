shader_type canvas_item;
// Gelände: eine Zelle wird zu 4 x 4 Bildpunkten. Farbe aus der Materialtabelle, Feinstruktur aus
// gelaende_muster.png (16 Kacheln), Kanten, Rundungen, Gras, bewegte Flüssigkeiten und Leuchten.
// Zellen-Byte wie in world.gd: Bits 0-6 Material, Bit 7 = gewachsen (fest im Gelände).

uniform sampler2D zellen : filter_nearest;   // R8, 1024 x 512
uniform sampler2D relief : filter_nearest;   // R = Körnung 0-3, G = Felsplatte 0-7, B = 1 nahe der Oberfläche
uniform sampler2D farben : filter_nearest;   // 128 x 16: Zeilen 0-13 Töne, 14 Akzent, 15 Info (Muster*16, Leuchten, Art)
uniform sampler2D muster : filter_nearest;   // 512 x 512
uniform vec3 umgebung = vec3(1.0);           // Farbe des CanvasModulate: Leuchtendes wird davon ausgenommen

const int W = 1024;
const int H = 512;

int zelle(ivec2 c) {
	if (c.x < 0 || c.x >= W || c.y >= H) return 255;
	if (c.y < 0) return 0;
	return int(texelFetch(zellen, c, 0).r * 255.0 + 0.5);
}
vec4 info(int m) { return texelFetch(farben, ivec2(m, 15), 0); }
int art(int v) { return int(info(v & 127).b * 255.0 + 0.5) & 7; }       // 1 Pulver, 2 flüssig, 3 fest
bool offen(int v) { return v == 0 || (v != 255 && art(v) == 2); }      // Kante zeigt nach außen
vec4 mus(int k, ivec2 tp) { return texelFetch(muster, ivec2((k % 4) * 128 + (tp.x & 127), (k / 4) * 128 + (tp.y & 127)), 0); }
float hash(ivec2 p) { return fract(sin(float(p.x) * 12.9898 + float(p.y) * 78.233) * 43758.5453); }

void fragment() {
	vec2 p = UV * vec2(float(W), float(H));
	ivec2 c = ivec2(floor(p));
	ivec2 tp = ivec2(floor(p * 4.0));
	ivec2 t = tp - c * 4;
	int v = zelle(c);
	vec4 outc = vec4(0.0);
	float leucht = 0.0;
	if (v == 0) {
		// Gras und Kraut wachsen auf gewachsener Erde nahe der Oberfläche, darunter leuchtendes Moos
		int u = zelle(c + ivec2(0, 1));
		if (u >= 128 && u != 255) {
			int pk = int(info(u & 127).r * 255.0 + 0.5) / 16;
			if (pk == 0 || pk == 11) {
				bool oben = texelFetch(relief, c + ivec2(0, 1), 0).b > 0.5;
				float h = hash(ivec2(tp.x, 7)) ;
				float len = oben ? floor(h * h * 6.0) : (h > 0.72 ? 1.0 : 0.0);
				float sway = oben ? floor(sin(TIME * 1.7 + float(tp.x) * 0.31) * 0.7 + 0.5) : 0.0;
				int hx = tp.x - int(sway) * (3 - t.y) / 3;
				float hh = oben ? floor(hash(ivec2(hx, 7)) * hash(ivec2(hx, 7)) * 6.0) : len;
				if (float(3 - t.y) < hh) {
					float g = float(3 - t.y) / max(hh, 1.0);
					outc = oben ? vec4(mix(vec3(0.25, 0.47, 0.2), vec3(0.58, 0.8, 0.33), g), 1.0) : vec4(0.12, 0.62, 0.62, 1.0);
					if (oben && hash(ivec2(hx, 3)) > 0.985 && float(3 - t.y) >= hh - 1.0) outc.rgb = hash(ivec2(hx, 5)) > 0.5 ? vec3(0.95, 0.9, 1.0) : vec3(0.98, 0.78, 0.3);
					leucht = oben ? 0.0 : 0.6;
				}
			}
		}
		if (outc.a < 0.5) discard;
	} else {
		int m = v & 127;
		bool fest = v >= 128;
		vec4 inf = info(m);
		int k = int(inf.r * 255.0 + 0.5) / 16;
		int a = int(inf.b * 255.0 + 0.5) & 7;
		bool feucht = a == 2;
		vec4 n0 = mus(0, tp);
		int vu = zelle(c + ivec2(0, -1)), vd = zelle(c + ivec2(0, 1)), vl = zelle(c + ivec2(-1, 0)), vr = zelle(c + ivec2(1, 0));
		bool ou = offen(vu), od = offen(vd), ol = offen(vl), orr = offen(vr);
		if (feucht) {
			// Flüssigkeit: wandernde Wellen, Schaumkrone, Oberfläche schwappt
			float wave = sin(float(tp.x) * 0.42 + TIME * 2.6) + sin(float(tp.x) * 0.17 - TIME * 1.3);
			if (vu == 0 && float(t.y) < 0.8 + wave * 0.8) discard;
			ivec2 q = tp + ivec2(int(TIME * 7.0), int(sin(TIME * 0.7 + float(tp.x) * 0.05) * 2.0));
			vec4 w = mus(13, q);
			vec3 base = texelFetch(farben, ivec2(m, 1), 0).rgb;
			bool lava = inf.g > 0.5;
			vec3 col = base * (0.86 + (w.r - 0.5) * 1.4);
			if (lava) {
				vec4 w2 = mus(13, tp / 2 + ivec2(int(TIME * 2.0), 0));
				float hot = clamp(w2.b * 1.6 - 0.35 + 0.25 * sin(TIME * 1.8 + float(tp.x) * 0.07), 0.0, 1.0);
				col = mix(vec3(0.35, 0.06, 0.03), mix(vec3(1.0, 0.42, 0.1), vec3(1.0, 0.9, 0.45), hot * hot), smoothstep(0.15, 0.6, hot));
				leucht = 0.35 + 0.65 * hot;
			} else {
				col = mix(col, vec3(0.75, 0.92, 1.0), w.g * 0.45);
				if (vu == 0 && t.y < 2) col = mix(col, vec3(0.85, 0.95, 1.0), 0.55);
			}
			outc = vec4(col, lava ? 1.0 : 0.86);
		} else {
			// Rundungen an freien Ecken, ausgefranstes Laub
			if (fest) {
				if (ou && ol && t.x == 0 && t.y == 0) discard;
				if (ou && orr && t.x == 3 && t.y == 0) discard;
				if (od && ol && t.x == 0 && t.y == 3) discard;
				if (od && orr && t.x == 3 && t.y == 3) discard;
				if (k == 5 && ((ou && t.y == 0) || (ol && t.x == 0) || (orr && t.x == 3) || (od && t.y == 3)) && hash(tp) > 0.45) discard;
			}
			int sh;
			if (fest) {
				vec2 jit = (vec2(n0.r, n0.b) - 0.5) * 1.6;
				ivec2 cj = ivec2(floor(p + jit));
				sh = 4 + int(texelFetch(relief, cj, 0).g * 255.0 + 0.5);
			} else {
				sh = int(texelFetch(relief, c, 0).r * 255.0 + 0.5);
			}
			vec4 d = mus(k, tp);
			vec3 col = texelFetch(farben, ivec2(m, sh), 0).rgb;
			float str = fest ? 1.0 : 0.55;
			col *= 1.0 + (d.r - 0.5) * 2.0 * str;
			// Licht aus dem Höhenkanal: von oben links
			float hx = mus(k, tp + ivec2(1, 0)).b - mus(k, tp - ivec2(1, 0)).b;
			float hy = mus(k, tp + ivec2(0, 1)).b - mus(k, tp - ivec2(0, 1)).b;
			col *= 1.0 + clamp(-(hx + hy) * 0.9, -0.25, 0.25) * str;
			vec3 acc = texelFetch(farben, ivec2(m, 14), 0).rgb;
			float am = d.g * (fest ? 1.0 : 0.4);
			col = mix(col, acc * (0.75 + d.b * 0.55), am);
			leucht = inf.g * am;
			if (k == 6) leucht = inf.g * (0.35 + 0.65 * d.g);
			if (!fest) {
				// lose Körner: jede Zelle ein kleines Steinchen
				float hr = hash(c);
				if (t.y == 0 && hr > 0.3) col *= 1.12;
				if (t.x == 3 || t.y == 3) col *= 0.9;
				if (hr > 0.82 && t == ivec2(1, 1)) col *= 1.15;
			}
			// Kanten: Licht oben, Schatten unten und seitlich, nach innen auslaufend
			if (ou) { if (t.y == 0) col = mix(col, texelFetch(farben, ivec2(m, 12), 0).rgb, fest ? 0.85 : 0.4); else if (t.y == 1 && fest) col *= 1.06; }
			if (od && t.y == 3) col = mix(col, texelFetch(farben, ivec2(m, 13), 0).rgb, 0.8);
			if (ol && t.x == 0) col *= 1.07;
			if (orr && t.x == 3) col *= 0.84;
			if (fest && !ou && offen(zelle(c + ivec2(0, -2))) && t.y == 0) col *= 0.93;
			outc = vec4(col, texelFetch(farben, ivec2(m, sh), 0).a);
		}
	}
	if (outc.a < 0.01) discard;
	outc.rgb = mix(outc.rgb, outc.rgb / max(umgebung, vec3(0.2)), clamp(leucht, 0.0, 1.0));
	COLOR = outc;
}
