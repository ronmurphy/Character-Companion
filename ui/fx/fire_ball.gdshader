// Fireball (the user's pick, 2026-12-08: A in mockups/shots/app/fireball-fx-options.png): a roiling
// ball of fire that fills the area, then dies into smoke. Recolours by col_dark/mid/hot and adapts to
// sphere, cone, line and cube; default uniforms match the original Fireball.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;   // seconds since it landed
uniform float life = 3.0;  // how long it burns
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;  // 1.0 = the area's edge
	float r = fx_along(p);
	float grow = smoothstep(0.0, 0.35, age);
	float fade = 1.0 - smoothstep(life - 0.9, life, age);
	vec2 loc = fx_local(p);
	vec2 q = loc * 2.5;
	vec2 drift1 = (shape == 1 || shape == 2) ? vec2(-age * 1.6, age * 0.35) : vec2(age * 0.6, -age * 1.3);
	vec2 drift2 = (shape == 1 || shape == 2) ? vec2(-age * 2.2, -age * 0.45) : vec2(-age * 1.1, -age * 0.4);
	float n = fx_fbm(q + drift1 + seed);
	float n2 = fx_fbm(q * 1.7 + drift2 + seed * 3.0);
	float edge = grow * (0.94 + 0.22 * (n - 0.5));
	float body = fx_mask(p, edge, 0.25);
	float falloff = (shape == 1 || shape == 2) ? (1.25 - clamp(r, 0.0, 1.0) * 0.45) : (1.3 - r * 0.6);
	float heat = body * (0.55 * n + 0.45 * n2) * falloff * fade;
	float flash_mask = (shape == 0) ? (1.0 - smoothstep(0.0, 0.6, r)) : fx_mask(p, 0.65, 0.35);
	heat += (1.0 - smoothstep(0.0, 0.15, age)) * flash_mask;
	vec3 col = fx_ramp(clamp(heat * 1.4, 0.0, 1.0));
	float a = clamp(heat * 2.2, 0.0, 1.0);
	float smoke = body * (1.0 - fade) * smoothstep(0.3, 0.7, n2) * 0.65 * (1.0 - smoothstep(life, life + 0.7, age));
	vec3 smoke_col = (shape == 0 && length(col_dark - vec3(0.85, 0.15, 0.02)) < 0.01)
		? vec3(0.12, 0.1, 0.1)
		: mix(vec3(0.11, 0.10, 0.11), col_dark * 0.22, 0.35);
	COLOR = vec4(mix(col, smoke_col, smoke * (1.0 - a)), max(a, smoke));
}
