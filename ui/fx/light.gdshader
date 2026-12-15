// The dark over the map's picture where no light falls (ui/fx/map_shade.gd; core/walls.gd
// light_image, sight_image; the user, 2026-12-10, mockups/shots/app/light-options.jpg B). Light
// levels in the mask: 0 dark, 0.63 dim, 1 bright. Where this player's darkvision reaches (sight),
// the dark shows the picture in grey and dim light is clear (by the rules' range). With no
// darkvision it's black ("a player that does not have dark vision (humans) won't have this, it
// will be black"), but for night eyes nearly black round them. Past the walls from their token
// (los): black, but where the party has been with Explore's fog on (memo), the map in a dim grey;
// by daylight with Explore, the same with all of the map bright (ui/fx/map_shade.gd day_explore).
// The DM's screen (see = 1): see-through (darker than the fog's, so lit and dark
// tell apart), no grey.
shader_type canvas_item;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D sight : filter_linear, repeat_disable;
uniform sampler2D pic : filter_linear, repeat_disable;  // the map's picture, under this rect exactly
uniform float has_sight = 0.0;
uniform vec2 squares = vec2(36.0, 27.0);  // the rect's size in squares
uniform float soft = 0.14;  // how far a light's edge spreads, in squares
uniform float see = 0.0;  // the DM: 1
uniform float dim_clear = 1.0;  // darkvision makes dim light clear (the rules' range, "rules"); "short": 0
uniform float sight_gain = 1.0;  // the grey's strength: darkvision 1; night eyes (no darkvision) very dark
uniform sampler2D los : filter_linear, repeat_disable;  // the player's line of sight from their token
uniform float has_los = 0.0;
uniform sampler2D memo : filter_linear, repeat_disable;  // Explore's fog: 0 where the party has been
uniform float has_memo = 0.0;
uniform float warm = 1.0;  // the lights' warmth over bright light; 0 by daylight (Explore's line of sight)

// In this player's line of sight (1 yes, 0 behind a wall from their token); everywhere for the DM.
float in_los(vec2 uv) { return mix(1.0, smoothstep(0.7, 1.0, texture(los, uv).r), has_los * (1.0 - see)); }
// The light there, none past the walls from the token: the soft edge below doesn't bring a lit
// room's light over the wall to this side.
float lv(vec2 uv) { return texture(mask, uv).r * in_los(uv); }

void fragment() {
	vec2 px = soft / squares;
	float m = lv(UV) * 0.4 + 0.15 * (lv(UV + vec2(px.x, 0.0)) + lv(UV - vec2(px.x, 0.0)) + lv(UV + vec2(0.0, px.y)) + lv(UV - vec2(0.0, px.y)));
	float dimv = 160.0 / 255.0;
	float up = clamp(m / dimv, 0.0, 1.0);  // 0 dark .. 1 dim
	float br = clamp((m - dimv) / (1.0 - dimv), 0.0, 1.0);  // 0 dim .. 1 bright
	float a = mix(mix(mix(1.0, 0.55, see), mix(0.5, 0.25, see), up), 0.0, br);  // a player's dark: black (the user: "it will be black")
	float s = has_sight * texture(sight, UV).r * (1.0 - see);
	a *= 1.0 - s * up * dim_clear;  // darkvision by the rules: dim light is as clear as bright
	vec3 pre = vec3(0.015, 0.018, 0.03) * a;
	// Darkvision in the dark: the picture in grey, a little dark and cool, instead of black (night
	// eyes: the same, nearly black).
	float g = s * (1.0 - up);
	vec3 src = texture(pic, UV).rgb;
	vec3 grey = vec3(dot(src, vec3(0.3, 0.59, 0.11))) * vec3(0.6, 0.64, 0.72);
	vec3 black = vec3(0.015, 0.018, 0.03);
	pre = mix(pre, mix(black, grey, sight_gain), g);
	a = mix(a, 1.0, g);
	// The lights' warmth over bright light.
	float wa = 0.09 * br * warm;
	pre += vec3(1.0, 0.62, 0.28) * wa * (1.0 - a);
	a += wa * (1.0 - a);
	// Past the walls from the player's token: black, whatever the light there.
	vec2 lp = soft / squares;  // the edge softened like the light's, its steps not showing
	float v = in_los(UV) * 0.4 + 0.15 * (in_los(UV + vec2(lp.x, 0.0)) + in_los(UV - vec2(lp.x, 0.0)) + in_los(UV + vec2(0.0, lp.y)) + in_los(UV - vec2(0.0, lp.y)));
	pre = mix(black, pre, v);
	a = mix(1.0, a, v);
	// Explore: where the party has been, but it's dark here or past the walls for this player now:
	// the map remembered, grey and dim, instead of black.
	float dk = 1.0 - v * (1.0 - (1.0 - up) * (1.0 - g));
	float r = has_memo * (1.0 - see) * (1.0 - texture(memo, UV).r) * dk;
	pre = mix(pre, grey * 0.42, r);  // darker than darkvision's grey: seen now and remembered tell apart
	a = mix(a, 1.0, r);
	COLOR = vec4(a > 0.001 ? pre / a : vec3(0.0), a);
}
