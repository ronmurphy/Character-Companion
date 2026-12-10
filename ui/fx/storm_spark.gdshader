// Static tempest (Call Lightning, Storm Sphere): brooding roiling storm clouds lit from within
// by branching sheet-lightning flashes and snapping plasma sparks. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.35, age);
	float fade = 1.0 - smoothstep(life - 0.9, life, age);
	vec2 drift = (shape == 1 || shape == 2) ? vec2(-age * 1.3, age * 0.25) : vec2(age * 0.45, -age * 0.55);
	float n1 = fx_fbm(loc * 2.5 + drift + seed);
	float n2 = fx_fbm(loc * 5.0 - drift * 1.4 + seed * 2.3);
	float mask = fx_mask(p, grow * (0.98 + 0.16 * (n1 - 0.5)), 0.24);

	// Two pulsing sheet-lightning pockets + crackling internal cloud veins.
	float t_cell = floor(age * 8.0);
	float sheet = 0.0;
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		float tc = floor(age * (7.0 + fk * 4.0));
		float pulse = 0.45 + 0.55 * fx_hash(vec2(tc, seed + fk * 5.0));
		vec2 fc = (shape == 1 || shape == 2)
			? vec2(0.2 + 0.65 * fx_hash(vec2(tc, 2.1 + fk)), (fx_hash(vec2(tc, 5.3 + fk)) - 0.5) * 0.3)
			: (vec2(fx_hash(vec2(tc, 2.1 + fk)), fx_hash(vec2(tc, 5.3 + fk))) - 0.5) * 0.95;
		sheet += exp(-length(loc - fc) * 2.8) * pulse * (0.45 + 0.65 * n2);
	}
	// Ridged electric arcs crawling along cloud boundaries.
	float ridge = 1.0 - abs(n2 * 2.0 - 1.0);
	float veins = pow(clamp(ridge, 0.0, 1.0), 6.0) * (0.7 + 0.5 * fx_hash(vec2(t_cell, 9.1)));

	// Snapping static sparks.
	float sparks = 0.0;
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		vec2 q = loc * (7.5 + fk * 4.5) + drift * (2.2 + fk);
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fx_hash(cell + floor(age * 7.0) * 3.7 + seed + fk * 17.0);
		vec2 off = vec2(fx_hash(cell + 4.1), fx_hash(cell + 8.9)) - 0.5;
		float d = length(f - off * 0.55);
		sparks += (1.0 - smoothstep(0.025, 0.11, d)) * step(0.68, h);
	}

	float cloud = mask * smoothstep(0.16, 0.72, n1 * 0.6 + n2 * 0.4) * fade;
	float bright = mask * (sheet * 0.85 + veins * 1.1 + sparks * 0.95) * fade;
	bright += (1.0 - smoothstep(0.0, 0.16, age)) * fx_mask(p, 0.78, 0.4) * 0.85;
	vec3 dark_cloud = mix(vec3(0.07, 0.09, 0.16), col_dark * 0.52, 0.55);
	vec3 lit = fx_ramp(clamp(0.32 + bright * 0.9, 0.0, 1.0));
	vec3 col = mix(dark_cloud, lit, clamp(bright * 1.2 + cloud * 0.28, 0.0, 1.0));
	float a = clamp(max(cloud * 0.92, bright * 1.5), 0.0, 0.96);
	COLOR = vec4(col, a);
}
