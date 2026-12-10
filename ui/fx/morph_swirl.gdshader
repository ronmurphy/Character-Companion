// Metamorphosis swirl (Wild Shape, Polymorph, Alter Self): single-creature shapeshift centred on
// the token (rim at length(p) = 0.4). Double-helix ribbons wrap tightly around the creature, peak
// in a cocoon flare mid-shift, then shed drifting motes outward.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.9;
uniform float life = 2.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float env = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.72, 1.0, t));

	// Tightening then releasing orbital radius around the token rim (r = 0.4).
	float orbit = mix(0.68, 0.36, sin(t * 3.14159));
	float n = fx_fbm(p * 3.5 + vec2(age * 1.1, -age * 1.1) + seed);
	// Counter-rotating double-helix ribbons.
	float r_h1 = orbit + 0.12 * sin(ang * 2.0 - age * 5.2 + seed);
	float r_h2 = orbit + 0.12 * sin(ang * 2.0 + age * 4.4 + 3.14159 + seed);
	float helix1 = exp(-abs(r - r_h1) / 0.048);
	float helix2 = exp(-abs(r - r_h2) / 0.048) * 0.85;
	float trails = exp(-abs(r - orbit) / 0.16) * (0.4 + 0.6 * n) * 0.55;

	// Mid-shift metamorphosis flare (right when the new form snaps in).
	float burst_t = exp(-pow((t - 0.48) / 0.15, 2.0));
	float cocoon = burst_t * (1.0 - smoothstep(0.0, 0.58, r)) * 1.05;
	float shock = burst_t * exp(-pow((r - mix(0.35, 0.88, clamp((t - 0.4) * 2.5, 0.0, 1.0))) / 0.055, 2.0)) * 0.85;

	// Shedding primal sparkles spiralling outward.
	float rot = -age * 1.8;
	vec2 sq = (mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * p) * 7.5;
	vec2 cell = floor(sq);
	vec2 f = fract(sq) - 0.5;
	float h = fx_hash(cell + seed * 2.9);
	float motes = (1.0 - smoothstep(0.025, 0.11, length(f - (vec2(fx_hash(cell + 4.1), fx_hash(cell + 8.3)) - 0.5) * 0.55)))
		* step(0.58, h) * (1.0 - smoothstep(0.45, 0.96, r)) * env;

	float energy = (helix1 + helix2 + trails) * env + cocoon + shock + motes * 0.9;
	vec3 col = fx_ramp(clamp(energy * 1.0, 0.0, 1.0));
	float a = clamp(energy * 1.35, 0.0, 0.95);
	COLOR = vec4(col, a);
}
