// Hypnotic swirl (Hypnotic Pattern, Confusion, Enemies Abound): mesmerizing twisted ribbons
// weaving in counter-rotating iridescent bands across the area. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.45, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);
	float mask = fx_mask(p, grow * 1.02, 0.2);

	float n = fx_fbm(loc * 2.5 + vec2(age * 0.35, -age * 0.35) + seed);
	float band = 0.0;
	if (shape == 1 || shape == 2) {
		float v = fx_across(p);
		float s1 = sin(loc.x * 12.0 - age * 4.5 + sin(v * 5.0 + age * 2.0) * 1.6);
		float s2 = cos(v * 9.0 + loc.x * 6.0 - age * 3.0 + n * 3.0);
		band = 0.5 + 0.5 * sin((s1 + s2) * 2.4);
	} else {
		float rad = length(p);
		float ang = atan(p.y, p.x);
		float s1 = sin(ang * 4.0 + rad * 9.0 - age * 3.6 + n * 2.5);
		float s2 = sin(ang * 3.0 - rad * 7.0 + age * 2.4 - n * 2.0);
		band = 0.5 + 0.5 * (s1 * 0.6 + s2 * 0.4);
	}

	float ribbon = smoothstep(0.32, 0.88, band);
	float highlight = pow(band, 4.0);
	float energy = mask * (ribbon * 0.72 + highlight * 0.55 + n * 0.18) * fade;
	vec3 col = fx_ramp(clamp(energy * 1.15, 0.0, 1.0));
	float a = clamp(mask * (0.28 + ribbon * 0.65 + highlight * 0.45) * fade, 0.0, 0.94);
	COLOR = vec4(col, a);
}
