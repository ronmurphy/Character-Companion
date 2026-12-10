// Crackling lightning arcs: jagged branching bolts snapping along a cone or line, or radiating
// across a sphere or cube, with bright core flashes and ozone glow. Recolours by col_dark/mid/hot.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;

// Distance to a jagged jittered bolt running along coordinate u, centred near lateral offset v0.
float bolt_line(float u, float v, float v0, float amp, float t_step, float s) {
	float j1 = (fx_noise(vec2(u * 5.5 + s, t_step)) - 0.5) * 2.0;
	float j2 = (fx_noise(vec2(u * 13.0 - s * 1.7, t_step * 1.3)) - 0.5) * 0.7;
	float path = v0 + (j1 + j2) * amp;
	return abs(v - path);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.22, age);
	float fade = 1.0 - smoothstep(life - 0.85, life, age);
	float mask = fx_mask(p, grow * 1.04, 0.14);
	// Discrete stuttered frames make lightning snap like real arcs.
	float t_step = floor(age * 16.0) * 1.37 + seed * 5.0;
	float strobe = 0.65 + 0.35 * fx_hash(vec2(floor(age * 20.0), seed));
	float flash = (1.0 - smoothstep(0.0, 0.16, age)) * fx_mask(p, 0.9, 0.35);

	float arcs = 0.0;
	float glow = 0.0;
	if (shape == 1 || shape == 2) {
		float u = max(loc.x, 0.0);
		float hw = fx_half_width(u);
		float v = loc.y / hw;  // -1..+1 across width
		for (int k = 0; k < 4; k++) {
			float fk = float(k);
			float off = (fk - 1.5) * (shape == 1 ? 0.38 : 0.28);
			float amp = (shape == 1 ? 0.28 : 0.42) * (0.6 + 0.4 * u);
			float d = bolt_line(u, v, off, amp, t_step + fk * 7.3, seed + fk * 3.1);
			float thin = (shape == 2) ? 0.11 : mix(0.18, 0.07, u);
			float b = exp(-d / thin) * (0.55 + 0.45 * fx_hash(vec2(t_step, fk)));
			arcs = max(arcs, b);
			glow += exp(-d / (thin * 3.2)) * 0.28;
		}
		// Faint cross-sparks jumping between strands.
		float n_cross = fx_fbm(vec2(u * 6.0 - age * 4.0, v * 3.0) + seed);
		glow += smoothstep(0.55, 0.85, n_cross) * 0.25;
	} else {
		// Sphere or cube: 6 jagged spokes radiating out from the centre, plus a crackling rim arc.
		float rad = length(p);
		for (int k = 0; k < 6; k++) {
			float fk = float(k);
			float ang = fk * 1.0472 + fx_hash(vec2(t_step * 0.5, fk)) * 0.55;
			vec2 f = vec2(cos(ang), sin(ang));
			vec2 s = vec2(-f.y, f.x);
			float u = dot(p, f);
			float v = dot(p, s);
			float on_ray = smoothstep(-0.02, 0.06, u);
			float d = bolt_line(u, v, 0.0, 0.18 * (0.3 + u), t_step + fk * 5.7, seed + fk * 2.9);
			float b = exp(-d / 0.032) * on_ray * (0.5 + 0.5 * fx_hash(vec2(t_step, fk + 11.0)));
			arcs = max(arcs, b);
			glow += exp(-d / 0.11) * on_ray * 0.22;
		}
		// Crackling outer discharge ring.
		float n_rim = fx_fbm(p * 4.5 + vec2(t_step * 0.4, -age * 3.0));
		float rim_d = abs(r - grow * (0.86 + 0.14 * (n_rim - 0.5)));
		arcs = max(arcs, exp(-rim_d / 0.028) * 0.85);
		glow += (1.0 - smoothstep(0.0, 0.85, rad)) * 0.28;
	}

	float energy = mask * (arcs * 1.15 * strobe + glow * 0.55) * fade + flash * 0.9;
	vec3 col = fx_ramp(clamp(energy * 1.05 + arcs * mask * fade * 0.35, 0.0, 1.0));
	float a = clamp(energy * 1.55, 0.0, 1.0);
	COLOR = vec4(col, a);
}
