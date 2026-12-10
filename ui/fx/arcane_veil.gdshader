// Arcane veil / illusion shimmer (Disguise Self, Seeming, Invisibility, Blur): single-creature
// glamer sweep centred on the token (rim at length(p) = 0.4). A luminous curtain glides smoothly
// over the figure, wrapping the token in shimmering mirage waves, sparkles, and a glowing rim.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.8;
uniform float life = 1.8;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float env = smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.75, 1.0, t));
	float token_mask = 1.0 - smoothstep(0.40, 0.68, r);

	// Glowing shimmer wave sweeping smoothly across the token from top (-0.52) to bottom (+0.52).
	float sweep_y = mix(-0.52, 0.52, smoothstep(0.06, 0.88, t));
	float n = fx_fbm(p * 4.5 + vec2(age * 1.4, -age * 0.8) + seed);
	float wave_d = abs(p.y - sweep_y + (n - 0.5) * 0.12);
	float curtain = exp(-wave_d / 0.08) * (1.0 - smoothstep(0.32, 0.68, abs(p.x)));
	// Soft shimmering glamer ripples wrapping across the token.
	float ripples = 0.5 + 0.5 * sin(p.y * 20.0 - age * 6.5 + n * 4.0);
	float mirage = token_mask * (0.28 + 0.45 * ripples) * (1.0 - smoothstep(0.15, 0.55, abs(p.y - sweep_y) * 0.65));
	// Crisp luminous mirage halo hugging the token rim (r = 0.43).
	float halo = exp(-pow((r - 0.43) / 0.055, 2.0)) * (0.65 + 0.35 * sin(atan(p.y, p.x) * 6.0 - age * 4.0));

	// Glittering illusion motes near the sweep line and around the rim.
	vec2 sq = p * 9.0 + vec2(0.0, -age * 1.6);
	vec2 cell = floor(sq);
	vec2 f = fract(sq) - 0.5;
	float h = fx_hash(cell + seed * 6.1);
	float glints = (1.0 - smoothstep(0.025, 0.12, length(f - (vec2(fx_hash(cell + 1.7), fx_hash(cell + 5.2)) - 0.5) * 0.5)))
		* step(0.52, h) * (exp(-wave_d / 0.32) + halo * 0.8) * token_mask;

	float energy = (curtain * 1.15 + mirage * 0.75 + halo * 0.95 + glints * 1.0) * env;
	vec3 col = fx_ramp(clamp(energy * 1.02, 0.0, 1.0));
	float a = clamp(energy * 1.4, 0.0, 0.95);
	COLOR = vec4(col, a);
}
