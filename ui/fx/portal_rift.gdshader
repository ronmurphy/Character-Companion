// Planar portal rift (Dimension Door, Teleport, Arcane Gate, Banishment): single-creature
// dimensional vortex centred on the token (rim at length(p) = 0.4). arriving = false pulls into a
// dark void vortex and snaps shut; arriving = true tears open and releases the traveller.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float age = 0.9;
uniform float life = 2.0;
uniform float seed = 1.0;
uniform bool arriving = false;
void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);
	// Portal aperture opens quickly then closes cleanly (phase mirrored for arrive vs vanish).
	float open = arriving
		? smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.68, 1.0, t))
		: smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.58, 0.94, t));
	float pr = 0.58 * open + 0.02;

	// Swirling vortex arms spinning inward (vanish) or outward (arrive).
	float spin = arriving ? -age * 4.2 : age * 4.8;
	float n = fx_fbm(vec2(ang * 1.6, r * 4.5 + spin * 0.4) + seed);
	float spiral = pow(0.5 + 0.5 * sin(ang * 5.0 + r * 12.0 + spin + n * 3.0), 2.5);

	// Bright crackling dimensional rim around the aperture.
	float rim_d = abs(r - pr + (n - 0.5) * 0.05);
	float rim = exp(-rim_d / 0.045) * smoothstep(0.02, 0.15, open);
	float outer_glow = exp(-max(r - pr, 0.0) / 0.16) * (0.35 + 0.65 * spiral) * open * 0.65;
	// Deep planar void inside the ring with swirling streaks.
	float inside = (1.0 - smoothstep(pr - 0.06, pr + 0.02, r)) * open;
	// Snap flash at the moment the portal seals (vanish) or bursts open (arrive).
	float snap_t = arriving ? exp(-pow((t - 0.24) / 0.11, 2.0)) : exp(-pow((t - 0.86) / 0.1, 2.0));
	float snap = snap_t * (1.0 - smoothstep(0.0, 0.45, r)) * 1.1;

	vec3 void_col = mix(vec3(0.02, 0.01, 0.05), col_dark * 0.18, 0.35);
	float lit = clamp(rim * 1.15 + outer_glow + spiral * inside * 0.65 + snap, 0.0, 1.2);
	vec3 rim_col = fx_ramp(clamp(lit * 0.95, 0.0, 1.0));
	vec3 col = mix(void_col, rim_col, clamp(lit * 1.15, 0.0, 1.0));
	float a = clamp(max(inside * 0.88, lit * 1.35), 0.0, 0.96);
	COLOR = vec4(col, a);
}
