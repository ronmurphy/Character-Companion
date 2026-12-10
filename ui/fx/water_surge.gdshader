// Tidal water surge (Tidal Wave, Control Water, Tsunami): surging currents with bright foaming
// wave crests and shimmering aquatic caustic networks. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.5, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	vec2 flow = (shape == 1 || shape == 2) ? vec2(-age * 1.8, 0.0) : -p * age * 0.45;
	float n1 = fx_fbm(loc * 3.0 + flow + seed);
	float n2 = fx_fbm(loc * 5.5 + flow * 1.35 + vec2(n1 * 1.2, -n1 * 0.9) + seed * 2.0);
	float mask = fx_mask(p, grow * (0.96 + 0.14 * (n1 - 0.5)), 0.2);

	// Bright foaming wave crests rolling across the shape.
	float wave_phase = (r - age * 0.95 + n1 * 0.28) * 9.0;
	float crest = pow(max(0.0, sin(wave_phase)), 4.0) * smoothstep(0.25, 0.75, n2);
	float lead_foam = exp(-pow((r - grow * 0.92 + (n1 - 0.5) * 0.14) / 0.09, 2.0)) * (0.45 + 0.65 * n2);
	// Shimmering underwater caustic lattice (abs-sine interference).
	float caust = 1.0 - abs(sin((loc.x * 5.5 + n1 * 3.2 - age * 2.0)) * cos((loc.y * 5.5 + n2 * 3.2 + age * 1.5)));
	caust = pow(clamp(caust, 0.0, 1.0), 4.0) * 0.55;

	float body = mask * (0.38 + 0.32 * n1 + caust * 0.5) * fade;
	float foam = mask * (crest * 0.75 + lead_foam * 0.95) * fade;
	float val = clamp(body * 0.85 + foam * 0.85, 0.0, 1.0);
	vec3 col = fx_ramp(val);
	float a = clamp(mask * (0.45 + n1 * 0.25 + foam * 0.85 + caust * 0.35) * fade, 0.0, 0.95);
	COLOR = vec4(col, a);
}
