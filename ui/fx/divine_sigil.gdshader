// Sacred ward sigil (Spirit Guardians, Bless, Shield of Faith, Beacon of Hope, Hallow): crisp
// rotating geometric magic circles with rune ticks and soft glow. Hugs r = 0.4 and scales cleanly.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 1.0;
uniform float life = 2.4;
uniform float seed = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = fx_along(p);
	vec2 loc = fx_local(p);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	float grow = smoothstep(0.0, 0.28, t);
	float fade = 1.0 - smoothstep(0.7, 1.0, t);
	float mask = fx_mask(p, grow * 1.02, 0.14);

	float sigil = 0.0;
	if (shape == 0 || shape == 3) {
		float rad = length(p);
		float ang = atan(p.y, p.x);
		// Inner token-hugging ring (r = 0.44) and outer ward ring (r = 0.82).
		float r1 = exp(-pow((rad - grow * 0.44) / 0.022, 2.0));
		float r2 = exp(-pow((rad - grow * 0.82) / 0.026, 2.0));
		float r3 = exp(-pow((rad - grow * 0.74) / 0.014, 2.0)) * 0.65;
		// Rotating rune ticks between the inner and outer rings.
		float ticks1 = smoothstep(0.55, 0.92, sin(ang * 16.0 + age * 1.2 + seed)) * exp(-pow((rad - grow * 0.63) / 0.06, 2.0));
		float ticks2 = smoothstep(0.68, 0.95, sin(ang * 8.0 - age * 0.9)) * exp(-pow((rad - grow * 0.48) / 0.04, 2.0));
		// Rotating inscribed 6-pointed star / hexagram.
		float ca = cos(age * 0.45);
		float sa = sin(age * 0.45);
		vec2 rp = mat2(vec2(ca, sa), vec2(-sa, ca)) * p;
		float tri1 = max(abs(rp.x) * 0.866025 + rp.y * 0.5, -rp.y);
		float tri2 = max(abs(rp.x) * 0.866025 - rp.y * 0.5, rp.y);
		float star = max(exp(-pow((tri1 - grow * 0.39) / 0.016, 2.0)), exp(-pow((tri2 - grow * 0.39) / 0.016, 2.0))) * step(rad, grow * 0.84);
		float aura = (1.0 - smoothstep(0.35, 0.92, rad)) * 0.25;
		sigil = r1 + r2 + r3 + ticks1 * 0.65 + ticks2 * 0.55 + star * 0.75 + aura;
	} else {
		// In a cone or line: marching arcane chevron bands and crisp glowing border rails.
		float v = fx_across(p);
		float chev = pow(0.5 + 0.5 * sin((r - abs(v) * 0.22 - age * 0.9) * 20.0), 4.0);
		float rails = exp(-pow((abs(v) - 0.86) / 0.08, 2.0));
		float spine = exp(-pow(v / 0.12, 2.0)) * 0.5;
		sigil = chev * 0.85 + rails * 0.95 + spine + 0.2;
	}

	float pulse = 0.85 + 0.15 * sin(age * 5.0);
	float energy = mask * sigil * pulse * fade;
	vec3 col = fx_ramp(clamp(energy * 1.05, 0.0, 1.0));
	float a = clamp(energy * 1.4, 0.0, 0.95);
	COLOR = vec4(col, a);
}
