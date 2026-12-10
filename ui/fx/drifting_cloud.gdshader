// Drifting miasma cloud (Stinking Cloud, Cloudkill, Fog Cloud, Poison Spray): thick billowing
// vapour slowly rolling and churning in layered eddies. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.55, age);
	float fade = 1.0 - smoothstep(life - 1.0, life, age);
	vec2 drift1 = (shape == 1 || shape == 2) ? vec2(-age * 0.85, age * 0.2) : vec2(age * 0.28, -age * 0.22);
	vec2 drift2 = (shape == 1 || shape == 2) ? vec2(-age * 1.25, -age * 0.25) : vec2(-age * 0.2, age * 0.32);

	// Domain-warped fbm gives thick, billowing volumetric cloud puffs.
	float w1 = fx_fbm(loc * 2.2 + drift1 + seed);
	float w2 = fx_fbm(loc * 2.6 + drift2 + vec2(w1 * 1.15, -w1 * 0.85) + seed * 2.1);
	float puffs = fx_fbm(loc * 3.8 + vec2(w2 * 0.9, w1 * 0.9) + drift1 * 0.6 + seed * 3.3);

	float edge = grow * (0.94 + 0.2 * (w1 - 0.5));
	float mask = fx_mask(p, edge, 0.34);
	float density = mask * smoothstep(0.18, 0.82, w2 * 0.6 + puffs * 0.4) * fade;
	// Subtle top-left lighting across the billows so the cloud reads as three-dimensional.
	float lit = clamp(0.25 + puffs * 0.65 + (w2 - w1) * 0.55, 0.0, 1.0);
	vec3 col = fx_ramp(clamp(lit * 0.85, 0.0, 1.0));
	float a = clamp(density * 1.35, 0.0, 0.92);
	COLOR = vec4(col, a);
}
