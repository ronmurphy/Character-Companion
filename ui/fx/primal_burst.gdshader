// Primal transmutation burst (Enlarge/Reduce, True Polymorph, Shapechange, Barkskin): single-
// creature surge centred on the token (rim at length(p) = 0.4). Expanding geometric growth rings
// and glowing faceted energy surge outward from the figure.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.8;
uniform float life = 1.8;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float env = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.68, 1.0, t));

	// Three surging octagonal/primal rings expanding from the token rim (r = 0.36 -> 0.96).
	float poly = 1.0 + 0.07 * cos(ang * 8.0 + age * 1.6);
	float rp = r * poly;
	float rings = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float ph = clamp((t - fk * 0.16) / 0.72, 0.0, 1.0);
		float rr = mix(0.32, 0.96, smoothstep(0.0, 1.0, ph));
		float wf = smoothstep(0.0, 0.12, ph) * (1.0 - smoothstep(0.6, 1.0, ph));
		rings += exp(-pow((rp - rr) / 0.042, 2.0)) * wf * (1.0 - fk * 0.18);
	}

	// Radial growth rays pulsing out from the token rim.
	float n = fx_fbm(p * 3.8 - p * t * 1.5 + seed);
	float rays = pow(0.5 + 0.5 * sin(ang * 12.0 + n * 2.4 - age * 2.0), 3.5) * (1.0 - smoothstep(0.35, 0.96, r)) * smoothstep(0.2, 0.42, r);
	// Warm inner rim glow right on the token edge (r = 0.42).
	float rim = exp(-pow((r - 0.42) / 0.08, 2.0)) * (0.75 + 0.25 * sin(age * 7.0));
	float flash = exp(-pow((t - 0.15) / 0.12, 2.0)) * (1.0 - smoothstep(0.0, 0.55, r)) * 0.95;

	float energy = (rings * 1.05 + rays * 0.72 + rim * 0.75) * env + flash;
	vec3 col = fx_ramp(clamp(energy * 1.05, 0.0, 1.0));
	float a = clamp(energy * 1.4, 0.0, 0.95);
	COLOR = vec4(col, a);
}
