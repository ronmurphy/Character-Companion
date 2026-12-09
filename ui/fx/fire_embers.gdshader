// Other fire spells (the user kept D): a quick flash, then a storm of embers swirling out and rising, with a soft glow.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float fade = 1.0 - smoothstep(life - 1.0, life, age);
	float glow = (1.0 - smoothstep(0.0, 1.0, r)) * 0.55 * fade * (0.7 + 0.3 * fx_noise(p * 3.0 + age * 2.0));
	float flash = (1.0 - smoothstep(0.0, 0.2, age)) * (1.0 - smoothstep(0.0, 0.8, r));
	float sparks = 0.0;
	for (int k = 0; k < 3; k++) {
		float sc = 7.0 + float(k) * 5.0;
		vec2 q = p;
		float sw = age * (0.6 + 0.3 * float(k));
		q = mat2(vec2(cos(sw), sin(sw)), vec2(-sin(sw), cos(sw))) * q;
		q.y += age * 0.35;
		q *= sc;
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fx_hash(cell + seed + float(k) * 13.0);
		vec2 off = vec2(fx_hash(cell + 3.1), fx_hash(cell + 7.7)) - 0.5;
		float d = length(f - off * 0.6);
		sparks += (1.0 - smoothstep(0.03, 0.12, d)) * step(0.55, h) * (1.0 - smoothstep(0.85, 1.05, r));
	}
	float heat = clamp(glow + sparks * fade + flash, 0.0, 1.0);
	vec3 col = fx_fire(clamp(heat * 1.2 + sparks * 0.4, 0.0, 1.0));
	COLOR = vec4(col, clamp(heat * 1.6, 0.0, 1.0));
}
