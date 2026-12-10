// Dark smoke and writhing tendrils (Circle of Death, Blight, Arms of Hadar, Chill Touch): inky
// shadow wisps coiling across the area with eerie glowing veins. Works in all 4 shapes.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float grow = smoothstep(0.0, 0.45, age);
	float fade = 1.0 - smoothstep(life - 0.95, life, age);

	// Polar or longitudinal coordinates twisted into snaking tendrils.
	float tendril_wave = 0.0;
	float w_noise = fx_fbm(loc * 3.2 - vec2(age * 0.7, -age * 0.5) + seed);
	if (shape == 1 || shape == 2) {
		float v = fx_across(p);
		float s1 = sin(v * 7.5 + sin(r * 6.0 - age * 3.2) * 1.4 + w_noise * 3.5);
		float s2 = sin(v * 12.0 - r * 5.0 + age * 2.4 + w_noise * 2.8);
		tendril_wave = pow(abs(s1 * 0.65 + s2 * 0.35), 1.6);
	} else {
		float rad = length(p);
		float ang = atan(p.y, p.x);
		float twist = ang * 6.0 + rad * 5.0 - age * 2.6 + w_noise * 4.2;
		float twist2 = ang * 9.0 - rad * 4.0 + age * 1.8 - w_noise * 3.0;
		tendril_wave = max(pow(0.5 + 0.5 * sin(twist), 3.0), pow(0.5 + 0.5 * sin(twist2), 4.0) * 0.75);
	}

	float edge = grow * (0.94 + 0.22 * (w_noise - 0.5));
	float mask = fx_mask(p, edge, 0.28);
	// Dark ink body with luminous veins running down each tendril's spine.
	float dark_body = mask * smoothstep(0.18, 0.75, w_noise * 0.55 + tendril_wave * 0.55) * fade;
	float veins = mask * smoothstep(0.58, 0.96, tendril_wave) * (0.45 + 0.55 * w_noise) * fade;
	float core_drain = fx_mask(p, 0.42, 0.35) * (0.5 + 0.5 * sin(age * 4.0)) * fade;

	vec3 void_col = mix(vec3(0.03, 0.02, 0.05), col_dark * 0.16, 0.35);
	vec3 glow_col = fx_ramp(clamp(0.25 + veins * 0.85 + core_drain * 0.4, 0.0, 1.0));
	vec3 col = mix(void_col, glow_col, clamp(veins * 1.35 + core_drain * 0.55, 0.0, 1.0));
	float a = clamp(max(dark_body * 0.88, veins * 1.4), 0.0, 0.96);
	COLOR = vec4(col, a);
}
