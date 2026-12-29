// The spells Darkness, Fog Cloud and Silence on the map (ui/fx/veil_layer.gd; the user's pick, 2026-12-28:
// mockups/shots/app/dark-spells-options.jpg). A player's (see = 0): black ink, thick fog or quiet rings, the squares still
// showing. The DM's (see = 1): a tint and an outline to look through.
// The noise is the fog of war's tile (ui/fx/map_shade.gd noise_tex): cheap on a slow tablet.
shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable;  // a texel a square: r it's in it, g how light it is there for this player
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 squares = vec2(8.0);  // the rect's size in squares
uniform vec2 origin = vec2(0.0);  // its corner, in the map's squares
uniform vec2 mid = vec2(4.0);  // the spell's middle, from that corner
uniform float reach = 3.0;  // its radius in squares
uniform float kind = 0.0;  // 0 Darkness, 1 Fog Cloud, 2 Silence
uniform float t = 0.0;
uniform float see = 0.0;  // the DM: 1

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

void fragment() {
	vec4 out_c = vec4(0.0);
	vec2 sq = UV * squares;
	vec2 fw = max(fwidth(sq), vec2(0.0001));
	vec2 mk = texture(mask, UV).rg;
	float m = mk.r;
	float lit = clamp(mk.g / max(m, 0.02), 0.0, 1.0);  // (g is 0 outside it: its own share, not the blend's)
	if (m > 0.0) {
		float d = distance(sq, mid);
		float px = max(fw.x, fw.y);
		if (see > 0.5) {
			vec4 tint = kind < 0.5 ? vec4(0.02, 0.01, 0.05, 0.55) : (kind < 1.5 ? vec4(0.78, 0.81, 0.84, 0.4) : vec4(0.4, 0.58, 0.7, 0.2));
			vec3 ink = kind < 0.5 ? vec3(0.62, 0.47, 0.93) : (kind < 1.5 ? vec3(0.95, 0.97, 1.0) : vec3(0.5, 0.78, 0.98));
			float inside = smoothstep(0.4, 0.6, m);
			float ring = (1.0 - smoothstep(px, px * 2.2, abs(d - reach + px))) * smoothstep(0.02, 0.2, m);
			out_c = vec4(mix(tint.rgb, ink, ring), max(tint.a * inside, ring * 0.95));
		} else if (kind > 1.5) {
			float a = 0.13 * smoothstep(0.35, 0.65, m);
			for (int k = 1; k < 5; k++) {
				float w = 0.05 + px;
				float r = 1.0 - smoothstep(0.0, w * 1.6, abs(d - (reach - 0.06) * float(k) * 0.25));
				a = max(a, r * (k == 4 ? 0.85 : 0.3 + 0.2 * sin(t * 0.7 - float(k) * 1.3)) * smoothstep(0.02, 0.25, m));
			}
			out_c = vec4(vec3(0.72, 0.86, 0.94) * mix(0.45, 1.0, lit), a * smoothstep(0.0, 0.3, lit));
		} else {
			vec2 at = sq + origin;
			float c = fbm(at * 0.55 + vec2(t * 0.05, t * 0.022));
			float c2 = fbm(at * 1.35 - vec2(t * 0.035, -t * 0.04) + c * 1.8);
			float e = m + (c2 - 0.45) * 0.75 * 4.0 * m * (1.0 - m);
			float a = smoothstep(0.3, 0.62, e);
			vec3 col = kind < 0.5 ? mix(vec3(0.17, 0.08, 0.3), vec3(0.004, 0.0, 0.012), smoothstep(0.45, 0.85, e))
				: mix(vec3(0.66, 0.7, 0.74), vec3(0.93, 0.95, 0.97), clamp(c * 0.8 + c2 * 0.7 - 0.25, 0.0, 1.0));
			// The squares, a pixel or so wide however far the map is zoomed; none once they'd be a haze.
			vec2 g = abs(fract(sq + 0.5) - 0.5) / fw;
			float line = (1.0 - smoothstep(0.4, 1.4, min(g.x, g.y))) * (1.0 - smoothstep(0.06, 0.16, px)) * smoothstep(0.6, 0.9, e);
			col = mix(col, kind < 0.5 ? vec3(0.42, 0.38, 0.55) : vec3(0.5, 0.54, 0.6), line * (kind < 0.5 ? 0.6 : 0.5));
			out_c = vec4(col * mix(0.3, 1.0, lit), a * smoothstep(0.0, 0.3, lit));
		}
	}
	COLOR = out_c;
}
