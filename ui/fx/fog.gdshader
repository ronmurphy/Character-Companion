// Fog of war over the map's picture (ui/map_view.gd _fog_update; core/walls.gd fog_image): dark,
// softly clouded over the rooms the players haven't been in, drifting slowly; wispy outside them.
// The DM's screen (see = 1) gets it see-through, dimmed, without the wisps.
shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable;  // 1 hidden, 0 seen
uniform vec2 squares = vec2(36.0, 27.0);  // the rect's size in squares
uniform float t = 0.0;  // seconds, for the drift
uniform float see = 0.0;  // the DM: 1
uniform float soft = 0.16;  // how far the edge spreads, in squares

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), u.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 3; k++) {
		v += a * n(p);
		p = p * 2.03 + vec2(7.1, 3.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 sq = UV * squares;
	vec2 px = soft / squares;
	float m = texture(mask, UV).r * 0.4
		+ 0.15 * (texture(mask, UV + vec2(px.x, 0.0)).r + texture(mask, UV - vec2(px.x, 0.0)).r
		+ texture(mask, UV + vec2(0.0, px.y)).r + texture(mask, UV - vec2(0.0, px.y)).r);
	float c = fbm(sq * 0.32 + vec2(t * 0.045, t * 0.02));
	float c2 = fbm(sq * 0.75 - vec2(t * 0.03, -t * 0.035) + c * 1.6);
	// Wisps only on the outer side of the edge: a hidden room stays fully dark right up to its
	// walls (nothing to peek through); the soft part falls outside it.
	float edge = m * (1.0 - m) * 4.0 * step(m, 0.5);
	float m2 = clamp(m + (c2 - 0.5) * 0.9 * edge * (1.0 - see), 0.0, 1.0);
	float a = smoothstep(0.02, 0.5, m2);
	vec3 col = mix(vec3(0.03, 0.035, 0.05), vec3(0.12, 0.13, 0.17), clamp(c * 0.7 + c2 * 0.5 - 0.15, 0.0, 1.0));
	COLOR = vec4(col, a * mix(1.0, 0.62, see));
}
