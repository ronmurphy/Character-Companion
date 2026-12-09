// Other fire spells (the user kept B): a shockwave ring races out to the edge with flames licking behind it; a scorched middle.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 3.0;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);  // round the ring without atan's jump at 9 o'clock (a seam)
	float ring_r = smoothstep(0.0, 0.5, age) * 1.0;
	float fade = 1.0 - smoothstep(life - 1.0, life, age);
	float ring = exp(-pow((r - ring_r) / 0.05, 2.0)) * (1.0 - smoothstep(0.4, 1.0, age));
	float lick = fx_fbm(dir * 2.5 + vec2(seed, r * 5.0 - age * 3.5));
	float flames = (1.0 - smoothstep(0.0, 0.3 + 0.35 * lick, abs(r - ring_r * 0.82))) * step(r, ring_r + 0.05) * fade;
	float core = (1.0 - smoothstep(0.0, ring_r * 0.7 + 0.01, r)) * fx_fbm(p * 4.0 - vec2(0.0, age * 2.0)) * fade;
	float heat = max(flames * (0.5 + 0.6 * lick), core * 0.7) + ring * 1.2;
	vec3 col = fx_fire(clamp(heat, 0.0, 1.0));
	float a = clamp(heat * 1.8, 0.0, 1.0);
	float scorch = (1.0 - smoothstep(0.6, 1.0, r)) * smoothstep(0.5, 1.5, age) * 0.45 * (1.0 - smoothstep(life, life + 0.6, age));
	COLOR = vec4(mix(col, vec3(0.06, 0.04, 0.03), scorch * (1.0 - a)), max(a, scorch));
}
