// Warp flash blink (Thunder Step, Vortex Warp, Steel Wind Strike): fast high-energy teleport
// centred on the token (rim at length(p) = 0.4). arriving = false implodes a warp ring with
// phase streaks; arriving = true explodes outward in a sharp shock-blink and sparks.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.6;
uniform float life = 1.5;
uniform float seed = 1.0;
uniform bool arriving = false;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float env = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.68, 1.0, t));

	// Fast warp ring collapsing inward (vanish) or blasting outward (arrive).
	float ring_r = arriving ? mix(0.08, 0.96, smoothstep(0.0, 0.65, t)) : mix(0.92, 0.06, smoothstep(0.0, 0.72, t));
	float n = fx_fbm(p * 4.5 + vec2(age * 3.0, -age * 2.0) + seed);
	float ring = exp(-pow((r - ring_r + (n - 0.5) * 0.06) / 0.048, 2.0)) * env;

	// Vertical phase-shift streaks across the token silhouette (r <= 0.45).
	float streak_n = fx_noise(vec2(p.x * 22.0 + seed * 5.0, floor(age * 16.0)));
	float streak_env = arriving ? (1.0 - smoothstep(0.15, 0.72, t)) : smoothstep(0.1, 0.55, t) * (1.0 - smoothstep(0.65, 0.95, t));
	float streaks = smoothstep(0.45, 0.92, streak_n) * exp(-abs(p.x) / 0.28) * exp(-abs(p.y) / 0.62) * streak_env;

	// Blinding core flash at departure peak or arrival instant.
	float peak_t = arriving ? exp(-pow((t - 0.1) / 0.14, 2.0)) : exp(-pow((t - 0.68) / 0.13, 2.0));
	float flash = peak_t * (1.0 - smoothstep(0.0, 0.65, r)) * 1.15;

	// Snap sparks.
	float sparks = 0.0;
	vec2 sq = p * 9.0 + vec2(0.0, (arriving ? -1.0 : 1.0) * age * 3.5);
	vec2 cell = floor(sq);
	vec2 f = fract(sq) - 0.5;
	float h = fx_hash(cell + seed * 7.1);
	sparks = (1.0 - smoothstep(0.02, 0.1, length(f - (vec2(fx_hash(cell + 3.2), fx_hash(cell + 9.1)) - 0.5) * 0.55)))
		* step(0.62, h) * (1.0 - smoothstep(0.4, 1.0, r)) * env;

	float energy = ring * 1.15 + streaks * 0.85 + flash + sparks * 0.95;
	vec3 col = fx_ramp(clamp(energy * 1.05, 0.0, 1.0));
	float a = clamp(energy * 1.4, 0.0, 0.96);
	COLOR = vec4(col, a);
}
