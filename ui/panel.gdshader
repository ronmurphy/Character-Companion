// One panel shader for every theme: rounded rect, gradient fill, grain (1 fine, 2 wood,
// 3 stone, 4 leather), bevel, border, dashed stitch, top highlight, and a partial fill.
shader_type canvas_item;
uniform vec2 size = vec2(100.0);
uniform float px = 1.0;
uniform float radius = 0.0;
uniform vec4 fill : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform vec4 fill2 : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform vec4 border : source_color = vec4(0.0);
uniform float bw = 0.0;
uniform float bevel = 0.0;
uniform float bevel_k = 0.0;
uniform float noise_amt = 0.0;
uniform int grain = 0;
uniform vec4 stitch : source_color = vec4(0.0);
uniform float stitch_inset = 6.0;
uniform float dash = 10.0;
uniform vec4 top_hi : source_color = vec4(0.0);
uniform float seed = 0.0;
uniform float fill_frac = 1.0;
uniform vec4 frac_col : source_color = vec4(0.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}
float sdrr(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
void fragment() {
	vec2 p = UV * size;
	vec2 c = size * 0.5;
	float r = min(radius, min(c.x, c.y));
	float d = sdrr(p - c, c, r);
	float a = 1.0 - smoothstep(-0.75, 0.75, d);
	vec4 col = mix(fill, fill2, UV.y);
	if (fill_frac < 1.0) {
		float t = 1.0 - smoothstep(-0.75, 0.75, p.x - size.x * fill_frac);
		col = mix(col, frac_col, t);
	}
	vec2 sp = p / px + vec2(seed * 37.0, seed * 91.0);
	if (grain == 1) {
		col.rgb += (hash(floor(p)) - 0.5) * noise_amt;
	} else if (grain == 2) {
		float g = fbm(sp * vec2(0.006, 0.08));
		float rings = sin(sp.y * 0.09 + g * 16.0) * 0.5 + 0.5;
		col.rgb *= 1.0 + (rings - 0.5) * noise_amt + (fbm(sp * vec2(0.02, 0.6)) - 0.5) * noise_amt;
	} else if (grain == 3) {
		float g = fbm(sp * 0.025);
		float g2 = fbm(sp * 0.18);
		col.rgb *= 1.0 + (g - 0.5) * noise_amt + (g2 - 0.5) * noise_amt * 0.7;
	} else if (grain == 4) {
		float g = fbm(sp * 0.35);
		float g2 = fbm(sp * 0.02);
		col.rgb *= 1.0 + (g - 0.5) * noise_amt * 0.8 + (g2 - 0.5) * noise_amt;
	}
	if (bevel > 0.0) {
		float e = -d;
		float w = 1.0 - smoothstep(0.0, bevel, e);
		vec2 L = vec2(-0.7071, -0.7071);
		float s = clamp((sdrr(p - c + L * bevel * 0.5, c, r) - d) / (bevel * 0.5), -1.0, 1.0);
		col.rgb *= 1.0 + s * w * bevel_k;
	}
	if (top_hi.a > 0.0) {
		float e = -d;
		float t = (1.0 - smoothstep(0.0, 1.5 * px, e)) * (1.0 - smoothstep(0.0, size.y * 0.6, p.y));
		col = mix(col, vec4(top_hi.rgb, max(col.a, top_hi.a)), t * top_hi.a);
	}
	if (bw > 0.0) {
		float e = -d;
		float t = 1.0 - smoothstep(bw - 0.75, bw + 0.75, e);
		col = mix(col, border, t * border.a / max(border.a, 0.001) * step(0.001, border.a));
	}
	if (stitch.a > 0.0) {
		float e = -d;
		float line = 1.0 - smoothstep(0.5 * px, 1.0 * px, abs(e - stitch_inset));
		float dp = step(0.45, fract((p.x + p.y) / dash));
		col = mix(col, vec4(stitch.rgb, 1.0), line * dp * stitch.a);
	}
	COLOR = vec4(col.rgb, col.a * a);
}
