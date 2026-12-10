// Ember storm (the user kept D): a quick flash, then a storm of bright motes swirling/streaming
// across the area with a soft glow. Works in sphere, cone, line and cube.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.28, age);
	float fade = 1.0 - smoothstep(life - 1.0, life, age);
	float area_soft = fx_mask(p, mix(0.3, 1.0, grow), 0.35);
	float area_tight = fx_mask(p, mix(0.4, 1.05, grow), 0.18);
	vec2 glow_uv = (shape == 1 || shape == 2) ? loc * 3.0 - vec2(age * 2.0, 0.0) : p * 3.0 + age * 2.0;
	float glow = area_soft * 0.55 * fade * (0.7 + 0.3 * fx_noise(glow_uv));
	float flash = (1.0 - smoothstep(0.0, 0.2, age)) * fx_mask(p, 0.8, 0.55);
	float sparks = 0.0;
	for (int k = 0; k < 3; k++) {
		float sc = 7.0 + float(k) * 5.0;
		vec2 q = loc;
		if (shape == 1 || shape == 2) {
			q.x -= age * (0.75 + 0.35 * float(k));
			q.y += sin(q.x * 5.0 + age * 2.5 + float(k)) * 0.03;
		} else {
			float sw = age * (0.6 + 0.3 * float(k));
			q = mat2(vec2(cos(sw), sin(sw)), vec2(-sin(sw), cos(sw))) * q;
			q.y += age * 0.35;
		}
		q *= sc;
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fx_hash(cell + seed + float(k) * 13.0);
		vec2 off = vec2(fx_hash(cell + 3.1), fx_hash(cell + 7.7)) - 0.5;
		float d = length(f - off * 0.6);
		sparks += (1.0 - smoothstep(0.03, 0.12, d)) * step(0.55, h) * area_tight;
	}
	float heat = clamp(glow + sparks * fade + flash, 0.0, 1.0);
	vec3 col = fx_ramp(clamp(heat * 1.2 + sparks * 0.4, 0.0, 1.0));
	COLOR = vec4(col, clamp(heat * 1.6, 0.0, 1.0));
}
