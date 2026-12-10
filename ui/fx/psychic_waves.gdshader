// Psychic mind-ripples (Dissonant Whispers, Mind Whip, Synaptic Static, Psychic Scream):
// hypnotic interfering neural wave fronts pulsing and shimmering across the area. All 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.35, age);
	float fade = 1.0 - smoothstep(life - 0.9, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.22);

	// Dual offset wave centres create eerie brainwave interference patterns.
	float n = fx_fbm(loc * 3.0 + vec2(age * 0.6, -age * 0.5) + seed);
	vec2 c1 = (shape == 1 || shape == 2) ? vec2(0.0, 0.14) : vec2(cos(age * 1.4), sin(age * 1.4)) * 0.22;
	vec2 c2 = (shape == 1 || shape == 2) ? vec2(0.0, -0.14) : -c1;
	float w1 = sin((length(loc - c1) * 18.0 - age * 7.0) + n * 2.4);
	float w2 = sin((length(loc - c2) * 18.0 - age * 6.2) - n * 2.0);
	float waves = pow(0.5 + 0.5 * (w1 * 0.55 + w2 * 0.45), 2.2);
	float pulse = exp(-pow((r - fract(age * 0.75) * 1.05) / 0.12, 2.0)) * 0.7;

	float energy = mask * (waves * 0.72 + pulse + n * 0.25) * fade;
	energy += (1.0 - smoothstep(0.0, 0.18, age)) * fx_mask(p, 0.8, 0.45) * 0.6;
	vec3 col = fx_ramp(clamp(energy * 1.15, 0.0, 1.0));
	float a = clamp(energy * 1.4, 0.0, 0.94);
	COLOR = vec4(col, a);
}
