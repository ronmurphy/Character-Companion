// Sonic pressure ripples (Thunderwave, Shatter): concentric booming shockwave bands racing across
// the area with crisp bright pressure crests and shuddering air shimmer. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float fade = 1.0 - smoothstep(0.72, 1.0, t);
	float mask = fx_mask(p, 1.04, 0.14);
	// Subtle high-frequency air-shudder noise.
	float n = fx_fbm(loc * 5.0 - vec2(age * 3.2, age * 0.8) + seed);
	float distort = (n - 0.5) * 0.06;

	// Four booming pressure waves spaced cleanly across the whole duration.
	float waves = 0.0;
	for (int k = 0; k < 4; k++) {
		float fk = float(k);
		float ph = clamp((t - fk * 0.16) / 0.52, 0.0, 1.0);
		float active = step(0.001, ph) * (1.0 - smoothstep(0.78, 1.0, ph));
		float front = smoothstep(0.0, 1.0, ph) * 1.04;
		float thick = mix(0.042, 0.082, fk / 3.0);
		float band = exp(-pow((r + distort - front) / thick, 2.0));
		float crest = exp(-pow((r + distort * 0.5 - front) / (thick * 0.38), 2.0));
		waves += (band * 0.8 + crest * 0.75) * active * (1.0 - fk * 0.1);
	}

	// Lingering vibrating sonic resonance inside the shape.
	float hum = pow(sin((r - age * 2.4) * 22.0 + n * 2.5) * 0.5 + 0.5, 2.0);
	float body = mask * hum * (0.42 + 0.25 * n) * (1.0 - smoothstep(0.0, 1.0, r) * 0.35) * fade * smoothstep(0.0, 0.08, t);
	float flash = (1.0 - smoothstep(0.0, 0.1, t)) * fx_mask(p, 0.72, 0.45);
	float energy = clamp(mask * waves + body + flash * 0.85, 0.0, 1.4);
	vec3 col = fx_ramp(clamp(energy * 0.95, 0.0, 1.0));
	float a = clamp(energy * 1.45, 0.0, 0.96);
	COLOR = vec4(col, a);
}
