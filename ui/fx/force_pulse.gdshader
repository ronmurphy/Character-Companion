// Arcane force pulse (Magic Missile, Eldritch Blast, Wall of Force, Shield): crisp hex-faceted
// energy lattice flashing outward with a glowing force boundary. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;

// Distance to nearest hex-grid edge (returns 0 on hex border, ~0.5 at hex centre).
float fx_hex_edge(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	float d = max(abs(g.x), dot(abs(g), vec2(0.5, 0.8660254)));
	return 0.5 - d;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.32, age);
	float fade = 1.0 - smoothstep(life - 0.85, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.12);

	// Sweeping pulse illuminates hex cells as it crosses the area.
	float hex_d = fx_hex_edge(loc * 5.5 + vec2(seed, 0.0));
	float grid = 1.0 - smoothstep(0.0, 0.075, hex_d);
	float pulse_r = fract(age * 0.65) * 1.1;
	float wave = exp(-pow((r - pulse_r) / 0.12, 2.0)) * (1.0 - smoothstep(life - 1.1, life, age));
	// Crisp outer arcane rim of the shape.
	float rim = mask * (1.0 - fx_mask(p, max(grow * 0.96 - 0.08, 0.02), 0.07));
	float n = fx_noise(loc * 4.0 - vec2(age * 1.8, 0.0) + seed);
	float flash = (1.0 - smoothstep(0.0, 0.18, age)) * fx_mask(p, 0.75, 0.4);

	float energy = mask * (0.22 + grid * (0.45 + 0.75 * wave) + wave * 0.5 + rim * 0.95 + n * 0.15) * fade + flash * 0.85;
	vec3 col = fx_ramp(clamp(energy * 1.05, 0.0, 1.0));
	float a = clamp(energy * 1.35, 0.0, 0.95);
	COLOR = vec4(col, a);
}
