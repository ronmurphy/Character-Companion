// Shockwave & sweeping flames (the user kept B): a bright wave front races out to the edge with
// flames licking behind it and a scorched trail. Works in sphere, cone, line and cube.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float ring_r = smoothstep(0.0, 0.5, age) * 1.0;
	float fade = 1.0 - smoothstep(life - 1.0, life, age);
	float in_side = (shape == 0 || shape == 3) ? 1.0 : fx_mask(p, 1.08, 0.18);
	float ring = exp(-pow((r - ring_r) / 0.05, 2.0)) * (1.0 - smoothstep(0.4, 1.0, age)) * in_side;
	vec2 udir = (shape == 1 || shape == 2) ? vec2(fx_across(p) * 0.6, r) : p / max(length(p), 0.0001);
	float lick = fx_fbm(udir * 2.5 + vec2(seed, r * 5.0 - age * 3.5));
	float behind = (shape == 0)
		? step(r, ring_r + 0.05)
		: fx_mask(p, ring_r + 0.05, 0.08);
	float flames = (1.0 - smoothstep(0.0, 0.3 + 0.35 * lick, abs(r - ring_r * 0.82))) * behind * fade;
	vec2 core_uv = (shape == 1 || shape == 2) ? loc * 4.0 - vec2(age * 2.2, 0.0) : p * 4.0 - vec2(0.0, age * 2.0);
	float core_m = (shape == 0)
		? (1.0 - smoothstep(0.0, ring_r * 0.7 + 0.01, r))
		: fx_mask(p, ring_r * 0.75 + 0.02, 0.35);
	float core = core_m * fx_fbm(core_uv) * fade;
	float heat = max(flames * (0.5 + 0.6 * lick), core * 0.7) + ring * 1.2;
	vec3 col = fx_ramp(clamp(heat, 0.0, 1.0));
	float a = clamp(heat * 1.8, 0.0, 1.0);
	float scorch_m = (shape == 0) ? (1.0 - smoothstep(0.6, 1.0, r)) : fx_in_shape(p, 0.35);
	float scorch = scorch_m * smoothstep(0.5, 1.5, age) * 0.45 * (1.0 - smoothstep(life, life + 0.6, age));
	vec3 scorch_col = mix(vec3(0.05, 0.04, 0.04), col_dark * 0.1, 0.3);
	COLOR = vec4(mix(col, scorch_col, scorch * (1.0 - a)), max(a, scorch));
}
