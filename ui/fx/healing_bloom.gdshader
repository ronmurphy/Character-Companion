// Restorative healing bloom (Cure Wounds, Healing Word, Mass Cure Wounds, Prayer of Healing):
// gentle rising halo rings and soft blossoming motes. Hugs the token rim (r = 0.4) on a single
// creature and adapts to sphere, cone, line and cube for area healing.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 2.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float grow = smoothstep(0.0, 0.25, t);
	float fade = 1.0 - smoothstep(0.68, 1.0, t);
	float mask = fx_mask(p, grow * 1.02, 0.28);

	// Soft warm blossom rings expanding gently from r = 0.4 (token rim) or sweeping along cone/line.
	float rings = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float ph = fract(t * 1.35 - fk * 0.33);
		float rr = mix(0.28, 0.96, ph);
		float w = exp(-pow((r - rr) / 0.065, 2.0)) * sin(ph * 3.14159);
		rings += w * 0.65;
	}

	// Petal-like soft aura hugging the token rim (r = 0.4) in sphere/cube, or flowing along cone/line.
	float n = fx_fbm(loc * 3.2 - vec2(0.0, age * 0.9) + seed);
	float petals = 0.0;
	if (shape == 0 || shape == 3) {
		float rad = length(p);
		float ang = atan(p.y, p.x);
		float fl = 0.5 + 0.5 * sin(ang * 6.0 + age * 1.1 + seed);
		float rim = exp(-pow((rad - (0.42 + 0.08 * fl)) / 0.14, 2.0));
		petals = rim * (0.65 + 0.35 * fl) * (1.0 - smoothstep(0.75, 1.0, rad));
	} else {
		petals = (0.45 + 0.55 * n) * (1.0 - abs(fx_across(p)) * 0.45);
	}

	// Rising gentle golden-emerald sparkles (floating upward in UV space: -y).
	float motes = 0.0;
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		vec2 q = loc * (6.5 + fk * 4.5) + vec2(sin(age * 1.4 + fk) * 0.25, age * (1.4 + fk * 0.6));
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = fx_hash(cell + seed + fk * 11.3);
		vec2 off = (vec2(fx_hash(cell + 2.9), fx_hash(cell + 7.1)) - 0.5) * 0.55;
		float d = length(f - off);
		float tw = 0.5 + 0.5 * sin(age * 6.0 + h * 20.0);
		motes += (1.0 - smoothstep(0.025, 0.12, d)) * tw * step(0.54, h);
	}

	float energy = mask * (rings + petals * 0.72 + motes * 0.9 + n * 0.18) * fade;
	vec3 col = fx_ramp(clamp(energy * 1.1 + motes * mask * fade * 0.25, 0.0, 1.0));
	float a = clamp(energy * 1.35, 0.0, 0.92);
	COLOR = vec4(col, a);
}
