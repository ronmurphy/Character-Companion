// Shared by the spell effects (ui/fx/*.gdshader): value noise, fbm and a fire colour ramp.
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
// 0 dark red → 1 white-hot.
vec3 fx_fire(float x) {
	vec3 c = mix(vec3(0.18, 0.02, 0.0), vec3(0.85, 0.15, 0.02), smoothstep(0.0, 0.35, x));
	c = mix(c, vec3(1.0, 0.55, 0.08), smoothstep(0.3, 0.65, x));
	return mix(c, vec3(1.0, 0.95, 0.72), smoothstep(0.66, 1.0, x));
}
