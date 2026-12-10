// Corrosive acid boil (Acid Splash, Vitriolic Sphere, Melf's Acid Arrow): bubbling caustic pool
// with expanding popping blister rings, sizzling vapour and bright acid edges. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.38, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	vec2 drift = (shape == 1 || shape == 2) ? vec2(-age * 1.1, 0.0) : vec2(age * 0.15, -age * 0.15);
	float n = fx_fbm(loc * 3.0 + drift + seed);
	float edge = grow * (0.95 + 0.18 * (n - 0.5));
	float mask = fx_mask(p, edge, 0.16);

	// Expanding popping acid blisters across two cellular grids.
	float bubbles = 0.0;
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		vec2 q = loc * (4.6 + fk * 3.4) + drift * 0.7;
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fx_hash(cell + seed + fk * 9.1);
		vec2 off = (vec2(fx_hash(cell + 1.9), fx_hash(cell + 6.3)) - 0.5) * 0.45;
		float phase = fract(age * (0.75 + 0.45 * h) + h * 3.7);
		float br = phase * 0.34;
		float d = length(f - off);
		// Bright bubble wall that pops as phase approaches 1.
		float rim = exp(-pow((d - br) / 0.045, 2.0)) * (1.0 - smoothstep(0.72, 1.0, phase));
		float dome = (1.0 - smoothstep(0.0, br + 0.01, d)) * 0.35 * (1.0 - phase);
		bubbles += (rim * 0.95 + dome) * step(0.32, h);
	}

	// Bright sizzling edge right where the caustic pool eats the ground.
	float outer_rim = mask * (1.0 - fx_mask(p, max(edge - 0.14, 0.02), 0.12)) * (0.5 + 0.5 * n);
	float pool = mask * (0.35 + 0.35 * n) * fade;
	float val = clamp(pool * 0.75 + bubbles * mask * fade * 0.7 + outer_rim * fade * 0.85, 0.0, 1.0);
	vec3 col = fx_ramp(val);
	float a = clamp(mask * (0.48 + 0.25 * n + bubbles * 0.6 + outer_rim * 0.55) * fade, 0.0, 0.95);
	COLOR = vec4(col, a);
}
