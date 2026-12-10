// Mind shatter (Synaptic Static, Phantasmal Killer, Psychic Lance): jagged kaleidoscopic
// fracture lines and strobing prism shards cracking across the area. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;

// Sharp Voronoi crack distance (returns vec2(cell_id, edge_distance)).
vec2 fx_shatter(vec2 uv, float s) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(fx_hash(i + g + s), fx_hash(i + g + s + 23.1));
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = fx_hash(i + g + 5.7);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(id, d2 - d1);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.25, age);
	float fade = 1.0 - smoothstep(life - 0.85, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.14);

	// Shards drift subtly outward as they crack apart.
	vec2 drift = (shape == 1 || shape == 2) ? vec2(-age * 0.25, 0.0) : -p * age * 0.08;
	vec2 sh = fx_shatter(loc * 4.4 + drift + seed, seed);
	float crack = 1.0 - smoothstep(0.0, 0.065, sh.y);
	float glint = smoothstep(0.65, 0.98, sin(sh.x * 24.0 + age * 7.5) * 0.5 + 0.5);
	float flash = (1.0 - smoothstep(0.0, 0.2, age)) * fx_mask(p, 0.85, 0.4);
	// Expanding shock fracture front.
	float front = exp(-pow((r - grow * 0.95) / 0.08, 2.0)) * (1.0 - smoothstep(0.3, 1.0, age));

	float energy = mask * (crack * 1.05 + glint * 0.48 + sh.x * 0.2 + front * 0.85) * fade + flash * 0.85;
	vec3 col = fx_ramp(clamp(energy * 1.05 + crack * mask * fade * 0.25, 0.0, 1.0));
	float a = clamp(mask * (0.28 + crack * 0.95 + glint * 0.45 + front * 0.7) * fade + flash * 0.8, 0.0, 0.95);
	COLOR = vec4(col, a);
}
