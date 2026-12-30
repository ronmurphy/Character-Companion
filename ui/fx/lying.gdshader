// A lasting spell where it lies (core/lying.gd; the user's pick, 2026-12-30): a still picture of it that fills its own
// squares, the exact outline over it. Nothing moves, so a map at rest isn't drawn again for it.
shader_type canvas_item;
uniform sampler2D mask : filter_nearest, repeat_disable;  // a texel a square: r it's in it, g how light it is there for this player
uniform sampler2D noise_tex : filter_linear, repeat_enable;  // (as ui/fx/veil.gdshader's)
uniform vec2 squares = vec2(8.0);  // the rect's size in squares
uniform vec2 origin = vec2(0.0);  // its corner, in the map's squares
uniform vec2 mid = vec2(4.0);  // the spell's middle, from that corner
uniform float reach = 3.0;  // its radius in squares
uniform sampler2D heat : filter_linear, repeat_disable;  // look 9: how hot, 1 in the wall itself
uniform int look = 0;  // 0 cloud, 1 web, 2 growth, 3 light, 4 swarm, 5 slick, 6 whirlpool, 7 a wall's hatch, 8 a solid wall, 9 the heat beside a Wall of Fire
uniform vec3 ink = vec3(1.0);
uniform vec3 body = vec3(0.5);

float n(vec2 p) {
	vec2 i = mod(floor(p), 256.0);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return texture(noise_tex, (i + u + 0.5) / 256.0).r;
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 3; k++) {
		v += a * n(p);
		p = p * 2.03 + vec2(7.1, 3.7);
		a *= 0.5;
	}
	return v;
}
float is_in(vec2 q) {
	return texture(mask, (floor(q) + 0.5) / squares).r;
}

void fragment() {
	vec4 out_c = vec4(0.0);
	vec2 sq = UV * squares;
	vec2 fw = max(fwidth(sq), vec2(0.0001));
	float px = max(fw.x, fw.y);
	if (is_in(sq) > 0.5) {
		float lit = texture(mask, (floor(sq) + 0.5) / squares).g;
		vec2 p = sq + origin;
		vec2 q = sq - mid;
		float d = length(q);
		float ang = atan(q.y, q.x + 0.00001);
		vec3 col = body;
		float a = 0.1;
		if (look == 0) {
			float c = fbm(p * 0.55);
			float c2 = fbm(p * 1.3 + c * 1.8);
			col = mix(body * 0.45, min(body * 1.25, vec3(1.0)), smoothstep(0.25, 0.7, c2));
			a = 0.24 + 0.42 * smoothstep(0.28, 0.62, c * 0.5 + c2 * 0.5);
		} else if (look == 1) {
			float k = ang / 6.28318 * 14.0;
			float f = fract(k);
			float spoke = min(f, 1.0 - f) / 14.0 * 6.28318 * d;
			float rr = d * (1.0 + 0.2 * 4.0 * f * (1.0 - f)) + 0.12 * n(vec2(floor(k) + 20.0, 3.0));
			float ring = abs(fract(rr / 0.52) - 0.5) * 0.52;
			float w = 0.018 + px * 0.5;
			a = max(0.1, 0.72 * (1.0 - smoothstep(w, w + px + 0.015, min(spoke, ring))));
		} else if (look == 2) {
			float v = abs(fbm(p * 1.15) - 0.44);
			float v2 = abs(fbm(p * 1.9 + 31.0) - 0.44);
			float vine = max(1.0 - smoothstep(0.02, 0.045, v), 0.7 * (1.0 - smoothstep(0.015, 0.035, v2)));
			col = mix(body, body * 1.7, n(p * 5.0));
			a = max(0.14, 0.85 * vine);
		} else if (look == 3) {
			float r = clamp(d / max(reach, 0.1), 0.0, 1.4);
			float ray = 0.5 + 0.5 * sin(ang * 11.0 + 2.0 * sin(ang * 3.0));
			a = 0.12 + 0.34 * (1.0 - smoothstep(0.0, 1.0, r)) + 0.12 * ray * (1.0 - smoothstep(0.3, 1.2, r));
		} else if (look == 4) {
			vec2 g = p * 4.0;
			vec2 c = floor(g);
			vec2 at = vec2(0.25) + 0.5 * vec2(n(c * 7.0 + 0.5), n(c * 11.0 + 5.5));
			float bug = (1.0 - smoothstep(0.1, 0.17, length(fract(g) - at))) * step(0.35, n(c * 3.0 + 9.5));
			a = max(0.16, 0.85 * bug);
		} else if (look == 5) {
			float c = fbm(p * 0.9);
			float shine = smoothstep(0.5, 0.56, c) * (1.0 - smoothstep(0.58, 0.66, c));
			col = mix(body, vec3(0.95, 0.9, 0.75), shine * 0.7);
			a = 0.42 + 0.2 * shine;
		} else if (look == 7) {  // a wall one can walk into: the no-go squares' hatch, in its colour
			float s = abs(fract((p.x + p.y) * 2.0) - 0.5);
			float bar = smoothstep(0.2, 0.2 + px * 2.0 + 0.02, s);
			col = mix(body, mix(ink, vec3(1.0), 0.35), bar * 0.75);
			a = 0.5 + 0.28 * bar;
		} else if (look == 8) {  // one nobody walks through: blocks
			float course = floor(p.y * 3.0);
			vec2 b = vec2(fract(p.x * 1.5 + 0.5 * mod(course, 2.0)), fract(p.y * 3.0));
			float gap = max(1.0 - smoothstep(0.03, 0.05 + px * 1.5, min(b.x, 1.0 - b.x)), 1.0 - smoothstep(0.06, 0.1 + px * 3.0, min(b.y, 1.0 - b.y)));
			col = mix(body * (0.8 + 0.4 * n(floor(vec2(p.x * 1.5 + 0.5 * mod(course, 2.0), course)) * 3.0 + 0.5)), body * 0.35, gap);
			a = 0.86;
		} else if (look == 9) {  // a fade away from the wall, and small flames that thin out with it (still, like the rest)
			float h = texture(heat, sq / squares).r;
			col = mix(vec3(0.95, 0.25, 0.03), vec3(1.0, 0.62, 0.12), h);
			a = 0.14 + 0.5 * h;
			for (int k = 0; k < 2; k++) {
				vec2 g = p * (k == 0 ? 2.0 : 3.0) + float(k) * vec2(0.37, 0.61);
				vec2 c = floor(g);
				float r1 = n(c * 7.0 + 0.5 + float(k) * 31.0);
				float r2 = n(c * 11.0 + 5.5);
				float up = fract(g.y);
				float tall = (0.45 + 0.5 * h) * (0.7 + 0.5 * r2);  // from 0.95 down the cell, up towards the top of the map
				float y = (0.95 - up) / tall;
				float x = fract(g.x) - 0.5 - (r1 - 0.5) * 0.3 - 0.1 * sin(y * 5.0 + r2 * 9.0) * y;
				float wide = 0.2 * sqrt(clamp(y * 6.0, 0.0, 1.0)) * (1.0 - y) * (0.8 + 0.6 * h);
				float on = step(0.62 - 0.55 * h, r1) * step(0.0, y) * step(y, 1.0);
				float f1 = on * (1.0 - smoothstep(wide, wide + 0.03 + px * 2.0, abs(x)));
				float f2 = on * step(y, 0.6) * (1.0 - smoothstep(wide * 0.45, wide * 0.45 + 0.03 + px * 2.0, abs(x)));
				col = mix(col, vec3(1.0, 0.5, 0.06), f1 * 0.9);
				col = mix(col, vec3(1.0, 0.9, 0.45), f2);
				a = max(a, f1 * (0.5 + 0.45 * h));
			}
		} else {
			float band = sin(ang * 3.0 + log(max(d, 0.05)) * 5.0);
			col = mix(body, vec3(0.85, 0.95, 1.0), smoothstep(0.55, 1.0, band) * 0.8);
			a = 0.3 + 0.35 * smoothstep(0.2, 1.0, band) + 0.2 * (1.0 - smoothstep(0.0, reach * 0.3, d));
		}
		// How far inside its outline: from each side, and each corner, with a square that isn't in it.
		vec2 f = fract(sq);
		float e = 9.0;
		if (is_in(sq + vec2(-1.0, 0.0)) < 0.5) { e = min(e, f.x); }
		if (is_in(sq + vec2(1.0, 0.0)) < 0.5) { e = min(e, 1.0 - f.x); }
		if (is_in(sq + vec2(0.0, -1.0)) < 0.5) { e = min(e, f.y); }
		if (is_in(sq + vec2(0.0, 1.0)) < 0.5) { e = min(e, 1.0 - f.y); }
		if (is_in(sq + vec2(-1.0, -1.0)) < 0.5) { e = min(e, max(f.x, f.y)); }
		if (is_in(sq + vec2(1.0, -1.0)) < 0.5) { e = min(e, max(1.0 - f.x, f.y)); }
		if (is_in(sq + vec2(-1.0, 1.0)) < 0.5) { e = min(e, max(f.x, 1.0 - f.y)); }
		if (is_in(sq + vec2(1.0, 1.0)) < 0.5) { e = min(e, max(1.0 - f.x, 1.0 - f.y)); }
		float w = max(look == 9 ? 0.03 : 0.055, px * (look == 9 ? 1.2 : 2.0));
		float dark = 1.0 - smoothstep(w * 1.6, w * 1.6 + px, e);
		float line = 1.0 - smoothstep(w, w + px, e);
		col = mix(mix(col, vec3(0.03), dark * 0.6), ink, line);
		a = max(max(a, dark * 0.55), line * 0.95);
		out_c = vec4(col * mix(0.4, 1.0, lit), a * smoothstep(0.0, 0.3, lit));
	}
	COLOR = out_c;
}
