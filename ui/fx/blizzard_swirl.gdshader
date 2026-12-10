// Whirling blizzard & sleet (Sleet Storm, Freezing Sphere, Ice Knife): spiraling gale ribbons and
// pelting snow/ice streaks driven through freezing mist. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.38, age);
	float fade = 1.0 - smoothstep(life - 0.9, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.24);

	// Swirl coordinates around the middle for sphere/cube, or drive streaks outward for cone/line.
	vec2 q = loc;
	if (shape == 0 || shape == 3) {
		float rad = length(p);
		float ang = age * 2.2 - rad * 2.4;
		q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p;
	} else {
		q.x -= age * 2.4;
		q.y += sin(loc.x * 6.0 - age * 4.5) * 0.04;
	}

	float mist = fx_fbm(q * vec2(2.4, 3.8) + seed);
	float gusts = smoothstep(0.38, 0.82, fx_fbm(q * vec2(1.8, 6.5) + vec2(-age * 1.5, seed * 2.0)));

	// Pelting ice/snow streaks (stretched cells).
	float flakes = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		vec2 sq = q * vec2(5.5 + fk * 3.0, 12.0 + fk * 5.0);
		sq.x -= age * (4.0 + fk * 2.0);
		vec2 cell = floor(sq);
		vec2 f = fract(sq) - 0.5;
		float h = fx_hash(cell + seed + fk * 11.7);
		vec2 off = vec2(fx_hash(cell + 2.3), fx_hash(cell + 6.7)) - 0.5;
		vec2 d = (f - off * 0.5) * vec2(0.55, 1.6);  // elongated streak
		flakes += (1.0 - smoothstep(0.04, 0.16, length(d))) * step(0.58, h);
	}

	float energy = mask * (mist * 0.45 + gusts * 0.48 + flakes * 0.85) * fade;
	energy += (1.0 - smoothstep(0.0, 0.16, age)) * fx_mask(p, 0.75, 0.45) * 0.45;
	vec3 col = fx_ramp(clamp(energy * 1.15, 0.0, 1.0));
	float a = clamp(energy * 1.45, 0.0, 0.95);
	COLOR = vec4(col, a);
}
