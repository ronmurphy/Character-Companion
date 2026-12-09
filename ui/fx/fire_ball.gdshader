// Fireball (the user's pick, 2026-12-08: A in mockups/shots/app/fireball-fx-options.png): a roiling ball of fire that fills the area, then dies into smoke.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;   // seconds since it landed
uniform float life = 3.0;  // how long it burns
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;  // 1.0 = the area's edge
	float r = length(p);
	float grow = smoothstep(0.0, 0.35, age);
	float fade = 1.0 - smoothstep(life - 0.9, life, age);
	vec2 q = p * 2.5;
	float n = fx_fbm(q + vec2(age * 0.6, -age * 1.3) + seed);
	float n2 = fx_fbm(q * 1.7 - vec2(age * 1.1, age * 0.4) + seed * 3.0);
	float edge = grow * (0.94 + 0.22 * (n - 0.5));
	float body = 1.0 - smoothstep(edge - 0.25, edge, r);
	float heat = body * (0.55 * n + 0.45 * n2) * (1.3 - r * 0.6) * fade;
	heat += (1.0 - smoothstep(0.0, 0.15, age)) * (1.0 - smoothstep(0.0, 0.6, r));
	vec3 col = fx_fire(clamp(heat * 1.4, 0.0, 1.0));
	float a = clamp(heat * 2.2, 0.0, 1.0);
	float smoke = body * (1.0 - fade) * smoothstep(0.3, 0.7, n2) * 0.65 * (1.0 - smoothstep(life, life + 0.7, age));
	COLOR = vec4(mix(col, vec3(0.12, 0.1, 0.1), smoke * (1.0 - a)), max(a, smoke));
}
