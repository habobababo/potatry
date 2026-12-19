shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Lichtkarte, 1 Texel = 4 x 4 Zellen. Durchgang 0 sammelt: R = Fels und Erde, G = Laub, B = leuchtende Kristalle,
// A = Lava. Die Durchgänge 1 und 2 zeichnen das Bild weich (waagrecht, senkrecht). Gelände und Höhlenwand lesen daraus, wie
// tief im Gestein ein Punkt liegt und was in der Nähe leuchtet.
uniform int gang = 0;
uniform sampler2DArray zellen : filter_nearest;   // Lagen zu 128 Zeilen
uniform ivec2 gr;                                  // Größe der Welt in Zellen
uniform sampler2D farben : filter_nearest;
uniform sampler2D vorher : filter_nearest, repeat_disable;

void fragment() {
	if (gang == 0) {
		ivec2 o = ivec2(UV * vec2(gr / 4)) * 4;
		vec4 s = vec4(0.0);
		for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) {
			ivec2 c = min(o + ivec2(i, j), gr - 1);
			int v = int(texelFetch(zellen, ivec3(c.x, c.y & 127, c.y >> 7), 0).r * 255.0 + 0.5);
			if (v == 0) continue;
			vec4 inf = texelFetch(farben, ivec2(v & 127, 15), 0);
			int art = int(inf.b * 255.0 + 0.5) & 7;
			bool pflanze = (int((1.0 - inf.a) * 4.0 + 0.5) & 1) == 1;
			if (art == 2) { s.a += inf.g > 0.5 ? 1.0 : 0.0; continue; }
			if (texelFetch(farben, ivec2(v & 127, 1), 0).a < 0.5) continue;
			if (pflanze) { if (int(inf.r * 255.0 + 0.5) / 16 == 5) s.g += 1.0; }
			else s.r += 1.0;
			if (inf.g > 0.3) s.b += inf.g;
		}
		COLOR = clamp(s / 16.0, 0.0, 1.0);
	} else {
		ivec2 vg = textureSize(vorher, 0);
		ivec2 c = ivec2(UV * vec2(vg)), d = gang == 1 ? ivec2(1, 0) : ivec2(0, 1);
		vec4 s = vec4(0.0); float w = 0.0;
		for (int i = -8; i <= 8; i++) {
			float g = exp(-float(i * i) / 15.0);
			ivec2 q = c + d * i;
			vec4 t = q.y < 0 ? vec4(0.0) : texelFetch(vorher, clamp(q, ivec2(0), vg - 1), 0);
			s += t * g; w += g;
		}
		COLOR = s / w;
	}
}
