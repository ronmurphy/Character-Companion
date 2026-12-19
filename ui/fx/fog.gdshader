// Fog of war over the map's picture (ui/map_view.gd _fog_update; core/walls.gd fog_image): dark,
// softly clouded over the rooms the players haven't been in, drifting slowly; wispy outside them.
// The DM's screen (see = 1) gets it see-through, dimmed, without the wisps.
// On a slow tablet's graphics chip the clouds took more than a frame (Christmas, 2026-12-19: the 2D
// map at 30 fps with them, 60 without): their noise is read from a tile of random values
// (noise_tex, made once: ui/fx/map_shade.gd noise_tex) instead of four sin() a corner, and none is
// made where the fog is clear (nothing is drawn there either way).
shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable;  // 1 hidden, 0 seen
uniform sampler2D noise_tex : filter_linear, repeat_enable;  // 256 x 256 random values: the noise's corners
uniform vec2 squares = vec2(36.0, 27.0);  // the rect's size in squares
uniform float t = 0.0;  // seconds, for the drift
uniform float see = 0.0;  // the DM: 1
uniform float soft = 0.16;  // how far the edge spreads, in squares

// Value noise: the four corners' random values blended with a smooth step. The texture's own blend
// between its four texels, read at the smoothed point, is that blend. The corner is wrapped here
// (the tile repeats) so the texture's coordinates stay small however far the drift has gone.
float n(vec2 p) {
	vec2 i = mod(floor(p), 256.0);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return texture(noise_tex, (i + u + 0.5) / 256.0).r;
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
	vec2 px = soft / squares;
	float m = texture(mask, UV).r * 0.4
		+ 0.15 * (texture(mask, UV + vec2(px.x, 0.0)).r + texture(mask, UV - vec2(px.x, 0.0)).r
		+ texture(mask, UV + vec2(0.0, px.y)).r + texture(mask, UV - vec2(0.0, px.y)).r);
	// Clear (m 0): the wisps below come to nothing there too (edge 0), so nothing is drawn and no
	// clouds are made. One COLOR at the end: the 3D view's copy turns that line into its own
	// (ui/map_view_3d.gd _spatial_shader).
	vec4 out_c = vec4(0.0);
	if (m > 0.0) {
		vec2 sq = UV * squares;
		float c = fbm(sq * 0.32 + vec2(t * 0.045, t * 0.02));
		float c2 = fbm(sq * 0.75 - vec2(t * 0.03, -t * 0.035) + c * 1.6);
		// Wisps only on the outer side of the edge: a hidden room stays fully dark right up to its
		// walls (nothing to peek through); the soft part falls outside it.
		float edge = m * (1.0 - m) * 4.0 * step(m, 0.5);
		float m2 = clamp(m + (c2 - 0.5) * 0.9 * edge * (1.0 - see), 0.0, 1.0);
		float a = smoothstep(0.02, 0.5, m2);
		vec3 col = mix(vec3(0.03, 0.035, 0.05), vec3(0.12, 0.13, 0.17), clamp(c * 0.7 + c2 * 0.5 - 0.15, 0.0, 1.0));
		out_c = vec4(col, a * mix(1.0, 0.62, see));
	}
	COLOR = out_c;
}
