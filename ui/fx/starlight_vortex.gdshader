// Astral starlight vortex (Faerie Fire, Crown of Stars, Gravity Sinkhole): spiraling luminous
// galaxy ribbons with glittering star motes pulling inward then flaring. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.4, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.22);

	vec2 q = loc;
	float arms = 0.0;
	if (shape == 1 || shape == 2) {
		float v = fx_across(p);
		float twist = sin(loc.x * 11.0 - age * 5.0 + v * 3.5);
		arms = pow(0.5 + 0.5 * twist, 3.0) * (1.0 - abs(v) * 0.45);
		q.x -= age * 1.2;
	} else {
		float rad = length(p);
		float ang = atan(p.y, p.x);
		float spiral = sin(ang * 3.0 + rad * 7.5 - age * 3.2 + seed);
		arms = pow(0.5 + 0.5 * spiral, 2.5) * (1.0 - smoothstep(0.65, 1.05, rad));
		float rot = age * 0.9 - rad * 1.6;
		q = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * p;
	}

	float nebula = fx_fbm(q * 2.8 + seed);
	// Twinkling four-pointed stars scattered inside the vortex.
	float stars = 0.0;
	for (int k = 0; k < 2; k++) {
		float fk = float(k);
		vec2 sq = q * (6.5 + fk * 4.5);
		vec2 cell = floor(sq);
		vec2 f = fract(sq) - 0.5;
		float h = fx_hash(cell + seed + fk * 15.1);
		vec2 off = (vec2(fx_hash(cell + 3.7), fx_hash(cell + 8.1)) - 0.5) * 0.55;
		vec2 d = abs(f - off);
		float twinkle = 0.45 + 0.55 * sin(age * 6.5 + h * 25.0);
		// Cross-shaped star sparkle + bright pinpoint core.
		float cross_s = exp(-d.x * 24.0) * exp(-d.y * 5.5) + exp(-d.y * 24.0) * exp(-d.x * 5.5);
		float pt = 1.0 - smoothstep(0.02, 0.1, length(d));
		stars += (cross_s * 0.55 + pt) * twinkle * step(0.62, h);
	}

	float energy = mask * (nebula * 0.42 + arms * 0.65 + stars * 0.95) * fade;
	vec3 col = fx_ramp(clamp(energy * 1.15 + stars * mask * fade * 0.3, 0.0, 1.0));
	float a = clamp(energy * 1.45, 0.0, 0.95);
	COLOR = vec4(col, a);
}
