// A ring that stays on a token while a spell lasts (the user's pick D, 2026-12-09: "a kind of ring
// like effect that follows on the player's square, a animated shader"), each spell its own look:
//   mode 0, spirits: Spirit Guardians' spirits circling at the spell's edge, over a faint glow of
//     its area, so everyone sees who's inside.
//   mode 1, flames: Fire Shield's flames close round the token (warm: fire's colours; chill: cold's).
// It doesn't end: t (seconds) moves it; ui/map_view.gd and ui/map_still.gd set it while it shows.
// The rect is a square on the token's middle; ring and inner are in half-sides of it.
shader_type canvas_item;
#include "fx_common.gdshaderinc"
uniform float t = 0.0;
uniform float seed = 1.0;
uniform int mode = 0;
uniform float ring = 0.86;  // spirits: where they circle (the spell's edge)
uniform float inner = 0.55;  // the token's own radius: flames start there

const float TAU_ = 6.28318530718;

vec4 spirits(vec2 p) {
	float r = length(p);
	float ang = atan(p.y, p.x);
	// The area: a faint wash inside, a thin rim that breathes.
	float disc = (1.0 - smoothstep(ring - 0.03, ring + 0.005, r)) * (0.09 + 0.02 * sin(t * 1.7));
	float rim = exp(-pow((r - ring) / 0.011, 2.0)) * (0.42 + 0.16 * sin(ang * 10.0 - t * 1.4));
	// Six spirits, each a bright head with a tail along the circle, bobbing in and out a little.
	float sp = 0.0;
	for (int k = 0; k < 6; k++) {
		float fk = float(k);
		float head = t * 0.55 + fk * TAU_ / 6.0 + seed;
		float orb = ring * (0.9 + 0.045 * sin(t * 1.3 + fk * 2.1));
		float behind = mod(head - ang, TAU_);
		float tail = exp(-behind / 0.5) * exp(-pow((r - orb) / (0.022 + 0.03 * behind), 2.0));
		vec2 hp = orb * vec2(cos(head), sin(head));
		float hd = length(p - hp);
		float glow = exp(-pow(hd / 0.04, 2.0)) + 0.4 * exp(-pow(hd / 0.085, 2.0));
		sp += tail * 0.75 + glow;
	}
	float e = clamp(sp + rim, 0.0, 1.0);
	vec3 col = mix(col_mid, col_hot, smoothstep(0.35, 1.0, e));
	col = mix(col_dark, col, smoothstep(0.0, 0.25, e + disc * 2.0));
	return vec4(col, clamp(disc + e * 0.95, 0.0, 0.92));
}

vec4 flames(vec2 p) {
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rr = (r - inner) / (inner * 0.95);  // 0 at the token's rim, 1 at the tallest tongue's tip
	vec2 u = vec2(cos(ang), sin(ang)) * 2.6;  // round the circle with no seam
	float n1 = fx_fbm(u + vec2(rr * 2.0 - t * 1.9, seed));
	float n2 = fx_fbm(u.yx * 1.4 + vec2(seed * 1.7, rr * 2.4 - t * 2.4));
	// Tongues: nine or so round the token, each swaying and flickering on its own.
	float tongues = 0.5 + 0.5 * sin(ang * 9.0 + n1 * 5.0 - t * 1.3);
	float h = (0.3 + 0.75 * (n1 * 0.6 + n2 * 0.4)) * (0.55 + 0.45 * tongues);
	float body = (1.0 - smoothstep(h * 0.45, h, rr)) * smoothstep(-0.1, 0.02, rr);
	float edge = exp(-pow(rr / 0.07, 2.0)) * 0.7;  // the shield's bright skin on the token's rim
	float heat = body * (1.0 - clamp(rr / max(h, 0.05), 0.0, 1.0) * 0.75) + edge;
	vec3 col = fx_ramp(clamp(heat * 1.1 + 0.12, 0.0, 1.0));
	return vec4(col, clamp(body * 0.92 + edge, 0.0, 0.95));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	COLOR = mode == 1 ? flames(p) : spirits(p);
}
