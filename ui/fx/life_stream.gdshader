// Ascending life streams (Aura of Vitality, Lay on Hands, Aid, Heroism): luminous flowing ribbons
// weaving gently around a creature (r = 0.4) or sweeping across an area with soft sparkles.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 2.2;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float grow = smoothstep(0.0, 0.25, t);
	float fade = 1.0 - smoothstep(0.68, 1.0, t);
	float mask = fx_mask(p, grow * 1.02, 0.26);

	float n = fx_fbm(loc * 3.0 + vec2(0.0, age * 1.2) + seed);
	float ribbons = 0.0;
	if (shape == 0 || shape == 3) {
		// Three soft rising sine ribbons wrapping around the token rim (r ~ 0.45).
		for (int k = 0; k < 3; k++) {
			float fk = float(k);
			float wave_x = sin(p.y * 4.5 + age * 2.8 + fk * 2.094 + seed) * (0.38 + 0.14 * fk);
			float d = abs(p.x - wave_x);
			float band = exp(-d / 0.055) * (1.0 - smoothstep(0.3, 0.95, abs(p.y)));
			ribbons += band * 0.65;
		}
		float rim_glow = exp(-pow((length(p) - 0.44) / 0.18, 2.0)) * 0.55;
		ribbons += rim_glow;
	} else {
		float v = fx_across(p);
		for (int k = 0; k < 3; k++) {
			float fk = float(k);
			float wv = sin(loc.x * 7.5 - age * 3.5 + fk * 2.094 + seed) * 0.55;
			ribbons += exp(-abs(v - wv) / 0.16) * 0.6;
		}
	}

	// Rising gentle light dust.
	vec2 sq = loc * 8.0 + vec2(0.0, age * 2.2);
	vec2 cell = floor(sq);
	vec2 f = fract(sq) - 0.5;
	float h = fx_hash(cell + seed * 3.1);
	float dust = (1.0 - smoothstep(0.03, 0.12, length(f - (vec2(fx_hash(cell + 1.3), fx_hash(cell + 5.9)) - 0.5) * 0.5))) * step(0.55, h);

	float energy = mask * (ribbons * (0.7 + 0.3 * n) + dust * 0.85) * fade;
	vec3 col = fx_ramp(clamp(energy * 1.05, 0.0, 1.0));
	float a = clamp(energy * 1.35, 0.0, 0.93);
	COLOR = vec4(col, a);
}
