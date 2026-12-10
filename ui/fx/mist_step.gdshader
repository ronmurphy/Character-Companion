// Misty Step / Fey blink (Misty Step, Far Step, Blink): single-creature teleport centred on the
// token (rim at length(p) = 0.4). arriving = false vanishes into scattering silver mist;
// arriving = true condenses mist inward into a bright reappearance blink.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.7;
uniform float life = 1.6;
uniform float seed = 1.0;
uniform bool arriving = false;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	// Vanish: expands outward from r = 0.42 -> 0.98. Arrive: pulls inward 0.96 -> 0.42.
	float rad_t = arriving ? mix(0.96, 0.46, smoothstep(0.0, 0.65, t)) : mix(0.42, 0.98, smoothstep(0.0, 0.85, t));
	float swirl = (arriving ? -1.0 : 1.0) * (t * 2.6 - r * 1.6);
	vec2 q = mat2(vec2(cos(swirl), sin(swirl)), vec2(-sin(swirl), cos(swirl))) * p;
	float n1 = fx_fbm(q * 3.0 + vec2(t * 0.9, -t * 0.7) + seed);
	float n2 = fx_fbm(q * 5.4 - vec2(t * 1.2, t * 0.6) + seed * 2.7);

	float env = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.72, 1.0, t));
	float edge = rad_t + 0.24 * (n1 - 0.5);
	float mist_body = (1.0 - smoothstep(edge - 0.38, edge, r)) * smoothstep(0.16, 0.72, n1 * 0.55 + n2 * 0.45);
	// Ring of dense mist billows expanding outward (vanish) or sweeping inward (arrive).
	float billow_r = arriving ? mix(0.84, 0.40, smoothstep(0.0, 0.62, t)) : mix(0.36, 0.86, smoothstep(0.0, 0.82, t));
	float billows = exp(-pow((r - billow_r + (n1 - 0.5) * 0.16) / 0.17, 2.0)) * (0.45 + 0.65 * n2);
	float mist = max(mist_body * 0.9, billows) * env;

	// Crisp arcane blink flash right at departure (t ~ 0.14) or arrival (t ~ 0.48).
	float flash_t = arriving ? exp(-pow((t - 0.48) / 0.15, 2.0)) : exp(-pow((t - 0.14) / 0.15, 2.0));
	float core_flash = flash_t * (1.0 - smoothstep(0.0, 0.56, r));
	float rim_ring = flash_t * exp(-pow((r - 0.42) / 0.055, 2.0)) * 1.0;

	// Glittering silvery fey motes in the mist.
	vec2 mq = q * 7.5;
	vec2 cell = floor(mq);
	vec2 f = fract(mq) - 0.5;
	float h = fx_hash(cell + seed * 4.3);
	float motes = (1.0 - smoothstep(0.025, 0.11, length(f - (vec2(fx_hash(cell + 2.1), fx_hash(cell + 6.4)) - 0.5) * 0.5)))
		* step(0.60, h) * (1.0 - smoothstep(0.55, 1.0, r)) * env;

	float energy = mist * 1.05 + core_flash * 1.1 + rim_ring + motes * 0.95;
	vec3 col = fx_ramp(clamp(energy * 0.98 + core_flash * 0.35, 0.0, 1.0));
	float a = clamp(max(mist * 1.35, (core_flash + rim_ring + motes) * 1.35), 0.0, 0.96);
	COLOR = vec4(col, a);
}
