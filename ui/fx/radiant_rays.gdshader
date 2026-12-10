// Radiant rays and celestial glow (Sacred Flame, Moonbeam, Sunbeam, Guiding Bolt): brilliant
// sunbeam shafts rotating or sweeping across the area with a luminous halo flare. All 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.3, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.22);
	float n = fx_fbm(loc * 3.0 - vec2(age * 0.8, age * 0.6) + seed);

	float rays = 0.0;
	float core = 0.0;
	if (shape == 1 || shape == 2) {
		// Parallel or fanning shafts streaming from origin to far end.
		float v = fx_across(p);
		float s1 = 0.5 + 0.5 * sin(v * 14.0 + n * 2.2);
		float s2 = 0.5 + 0.5 * sin(v * 24.0 - age * 3.0 + seed * 4.0);
		rays = (pow(s1, 3.0) * 0.7 + pow(s2, 4.0) * 0.45) * (1.0 - 0.35 * clamp(r, 0.0, 1.0));
		core = exp(-abs(v) * 2.4) * (0.75 + 0.25 * sin(r * 8.0 - age * 5.0));
	} else {
		// Rotating celestial sunbeams radiating from the centre + bright solar halo ring.
		float rad = length(p);
		float ang = atan(p.y, p.x);
		float b1 = pow(0.5 + 0.5 * sin(ang * 8.0 + age * 0.9 + seed), 4.0);
		float b2 = pow(0.5 + 0.5 * sin(ang * 14.0 - age * 1.3 + seed * 2.0), 6.0);
		rays = (b1 * 0.75 + b2 * 0.55) * (1.0 - smoothstep(0.1, 1.02, rad));
		float halo = exp(-pow((r - grow * 0.72) / 0.06, 2.0)) * 0.7;
		core = (1.0 - smoothstep(0.0, 0.55, rad)) * 0.95 + halo;
	}

	float flash = (1.0 - smoothstep(0.0, 0.22, age)) * fx_mask(p, 0.85, 0.45);
	float shimmer = 0.85 + 0.15 * sin(age * 8.0 + n * 5.0);
	float light = mask * (rays * 0.85 + core * 0.75 + n * 0.2) * shimmer * fade + flash * 0.85;
	vec3 col = fx_ramp(clamp(light * 1.15, 0.0, 1.0));
	float a = clamp(light * 1.45, 0.0, 0.96);
	COLOR = vec4(col, a);
}
