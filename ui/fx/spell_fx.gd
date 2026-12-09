# Which effect a spell gets on the map, and how long it takes: the bead flies from the caster
# (FLY), the effect burns (LIFE), then the damage shows (the user, 2026-12-08: "a fire shader
# effect for about 3 seconds, then show the damage and such afterwards"). The shaders are reused
# by spells of the same kind (the user: "nothing wrong with re-using good shaders for other spells
# of the same type"): fire_ball for Fireball (their pick A), fire_wave (B) and fire_embers (D) for
# other fire spells. "" means the plain rings (a spell with no shader yet).
extends RefCounted

const FLY := 0.6
const LIFE := 3.0

const BY_NAME := {
	"fireball": "fire_ball", "delayed blast fireball": "fire_ball", "meteor swarm": "fire_ball",
	"burning hands": "fire_wave", "fire storm": "fire_wave", "flame strike": "fire_wave",
	"flaming sphere": "fire_embers", "wall of fire": "fire_embers", "incendiary cloud": "fire_embers",
}

static func pick(spell: String, damage_type: String) -> String:
	var n := spell.strip_edges().to_lower()
	if BY_NAME.has(n):
		return BY_NAME[n]
	if damage_type.strip_edges().to_lower() == "fire":
		return "fire_wave"
	return ""

# How long before the damage shows: the bead, then the effect.
static func delay(fx: String, flies: bool) -> float:
	return (FLY if flies else 0.0) + (LIFE if fx != "" else 0.8)

static func shader(fx: String) -> Shader:
	return load("res://ui/fx/%s.gdshader" % fx) if fx != "" and ResourceLoader.exists("res://ui/fx/%s.gdshader" % fx) else null
