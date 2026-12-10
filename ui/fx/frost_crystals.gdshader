// Rime and frost crystals (Cone of Cold, Ice Storm): creeping icy rime spreading across the area
// with sharp faceted crystal shards and cold glinting highlights. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;

// Simple Voronoi-style faceted crystal distance (2x2 neighborhood, constant loop bounds for GLES3).
vec2 fx_crystal(vec2 uv, float s) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(fx_hash(i + g + s), fx_hash(i + g + s + 19.3));
			vec2 diff = g + o - f;
			float d = length(diff);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d1, d2 - d1);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.45, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	float n = fx_fbm(loc * 3.2 + seed);
	float edge = grow * (0.98 + 0.14 * (n - 0.5));
	float mask = fx_mask(p, edge, 0.16);

	// Faceted crystal lattice plus sharper small shards.
	vec2 c1 = fx_crystal(loc * 5.2 + seed, seed);
	vec2 c2 = fx_crystal(loc * 10.5 - seed * 1.3, seed + 4.2);
	float ridges = (1.0 - smoothstep(0.0, 0.11, c1.y)) * 0.85 + (1.0 - smoothstep(0.0, 0.12, c2.y)) * 0.45;
	float facets = (1.0 - c1.x) * 0.6 + 0.4 * n;
	// Sparkling glint sweeping outward as frost freezes solid.
	float freeze_front = exp(-pow((r - grow * 0.95) / 0.08, 2.0)) * (1.0 - smoothstep(0.4, 1.1, age));
	float glint = smoothstep(0.74, 0.96, sin(c1.x * 18.0 + age * 4.0 + n * 6.0) * 0.5 + 0.5) * (1.0 - smoothstep(0.0, 0.16, c2.y));

	float ice = mask * (facets * 0.55 + ridges * 0.6 + glint * 0.55 + freeze_front * 0.9) * fade;
	vec3 col = fx_ramp(clamp(ice * 1.1 + ridges * mask * fade * 0.25, 0.0, 1.0));
	float a = clamp(mask * (0.38 + ridges * 0.55 + freeze_front * 0.7 + glint * 0.5) * fade, 0.0, 0.95);
	COLOR = vec4(col, a);
}
