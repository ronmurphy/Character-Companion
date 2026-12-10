// Shared by the spell effects (ui/fx/*.gdshader): value noise, fbm, recolourable colour ramp,
// and area-shape helpers (sphere, cone, line, cube).
float fx_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float fx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(fx_hash(i), fx_hash(i + vec2(1.0, 0.0)), u.x), mix(fx_hash(i + vec2(0.0, 1.0)), fx_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Layers of noise: 5, or 3 on phones and tablets (ui/map_view.gd _fx_rect), about 40% less work.
uniform int octaves = 5;
float fx_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		if (k >= octaves) {
			break;
		}
		v += a * fx_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Colour ramp (defaults match original Fireball: dark red -> orange -> white-hot).
uniform vec3 col_dark = vec3(0.85, 0.15, 0.02);
uniform vec3 col_mid = vec3(1.0, 0.55, 0.08);
uniform vec3 col_hot = vec3(1.0, 0.95, 0.72);

// 0 deep shadow -> col_dark -> col_mid -> 1 col_hot.
vec3 fx_ramp(float x) {
	vec3 c0 = mix(col_dark * 0.21, col_dark * col_dark * 0.25, 0.5);
	vec3 c = mix(c0, col_dark, smoothstep(0.0, 0.35, x));
	c = mix(c, col_mid, smoothstep(0.3, 0.65, x));
	return mix(c, col_hot, smoothstep(0.66, 1.0, x));
}

// Kept so older callers still work unchanged.
vec3 fx_fire(float x) {
	return fx_ramp(x);
}

// Area shapes: 0 sphere, 1 cone (5e width = distance, apex at centre), 2 line (starts at centre),
// 3 cube (axis-aligned square [-1, 1]^2). dir points in UV space (y down); span = line width / length.
uniform int shape = 0;
uniform vec2 dir = vec2(1.0, 0.0);
uniform float span = 0.15;

vec2 fx_fwd() {
	float l = length(dir);
	return l > 0.0001 ? dir / l : vec2(1.0, 0.0);
}

// Local coordinates aligned with dir for cones/lines, or plain p for spheres/cubes.
vec2 fx_local(vec2 p) {
	if (shape == 1 || shape == 2) {
		vec2 f = fx_fwd();
		vec2 s = vec2(-f.y, f.x);
		return vec2(dot(p, f), dot(p, s));
	}
	return p;
}

// Half-width of a cone or line at forward distance x (0..1); 1.0 for spheres/cubes.
float fx_half_width(float x) {
	if (shape == 1) {
		return max(0.5 * max(x, 0.0), 0.03);
	}
	if (shape == 2) {
		return max(span * 0.5, 0.03);
	}
	return 1.0;
}

// Travel progress along the effect (0 at origin/centre -> 1 at far edge).
float fx_along(vec2 p) {
	if (shape == 1 || shape == 2) {
		return dot(p, fx_fwd());
	}
	if (shape == 3) {
		return max(abs(p.x), abs(p.y));
	}
	return length(p);
}

// Signed lateral coordinate (-1..+1 across a cone or line; 0 at centreline; x for cube/sphere).
float fx_across(vec2 p) {
	if (shape == 1 || shape == 2) {
		vec2 loc = fx_local(p);
		return loc.y / fx_half_width(loc.x);
	}
	return p.x;
}

// Soft mask for the active area up to `reach` (0..1) with edge feather `soft`.
// For shape 0 (sphere) this matches 1.0 - smoothstep(reach - soft, reach, length(p)) exactly.
float fx_mask(vec2 p, float reach, float soft) {
	if (shape == 0) {
		return 1.0 - smoothstep(reach - soft, reach, length(p));
	}
	if (shape == 3) {
		return 1.0 - smoothstep(reach - soft, reach, max(abs(p.x), abs(p.y)));
	}
	vec2 loc = fx_local(p);
	float hw = fx_half_width(loc.x);
	float m_back = smoothstep(-0.03, 0.035, loc.x);
	float m_end = 1.0 - smoothstep(reach - soft, reach, loc.x);
	float side_soft = (shape == 2) ? min(soft * 1.8, 0.42) : min(soft * 1.4, 0.35);
	float m_side = 1.0 - smoothstep(1.0 - side_soft, 1.0, abs(loc.y) / hw);
	return m_back * m_end * m_side;
}

// Convenience: mask of the full shape (reach = 1.0) with feather `soft`.
float fx_in_shape(vec2 p, float soft) {
	return fx_mask(p, 1.0, soft);
}
