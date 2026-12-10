# Which effect a spell gets on the map, its colour ramp, and how long it takes: the bead flies
# from the caster (FLY), the effect plays (LIFE, or shorter for single-creature effects), then
# the damage shows. Shaders are grouped into 9 D&D categories (3 looks each, see ui/fx/EFFECTS.md)
# and recoloured through the shared ramp uniforms (col_dark, col_mid, col_hot).
extends RefCounted

const FLY := 0.6
const LIFE := 3.0

# Three-stop colour ramps [col_dark, col_mid, col_hot] for the ten 5e damage types plus
# non-damage spell categories (water, healing, teleport, shapeshift).
# "fire" matches the shader defaults so Fireball looks identical with or without ramp uniforms set.
const RAMPS := {
	"fire":       [Color(0.85, 0.15, 0.02), Color(1.00, 0.55, 0.08), Color(1.00, 0.95, 0.72)],
	"cold":       [Color(0.08, 0.36, 0.78), Color(0.38, 0.78, 0.98), Color(0.92, 0.98, 1.00)],
	"lightning":  [Color(0.24, 0.28, 0.92), Color(0.48, 0.76, 1.00), Color(0.96, 0.99, 1.00)],
	"thunder":    [Color(0.24, 0.30, 0.48), Color(0.56, 0.68, 0.86), Color(0.92, 0.95, 1.00)],
	"acid":       [Color(0.16, 0.56, 0.05), Color(0.55, 0.92, 0.12), Color(0.92, 1.00, 0.68)],
	"poison":     [Color(0.24, 0.44, 0.06), Color(0.62, 0.80, 0.14), Color(0.90, 0.98, 0.56)],
	"necrotic":   [Color(0.32, 0.08, 0.48), Color(0.62, 0.24, 0.78), Color(0.88, 0.82, 0.96)],
	"radiant":    [Color(0.78, 0.52, 0.06), Color(1.00, 0.84, 0.28), Color(1.00, 0.99, 0.88)],
	"force":      [Color(0.26, 0.20, 0.76), Color(0.56, 0.54, 0.98), Color(0.92, 0.94, 1.00)],
	"psychic":    [Color(0.62, 0.08, 0.46), Color(0.96, 0.32, 0.74), Color(1.00, 0.84, 0.96)],
	# Non-damage spell categories.
	"water":      [Color(0.04, 0.36, 0.58), Color(0.20, 0.74, 0.86), Color(0.88, 0.98, 1.00)],
	"healing":    [Color(0.18, 0.62, 0.34), Color(0.64, 0.92, 0.44), Color(1.00, 0.99, 0.84)],
	"teleport":   [Color(0.26, 0.18, 0.64), Color(0.62, 0.56, 0.96), Color(0.94, 0.96, 1.00)],
	"shapeshift": [Color(0.16, 0.54, 0.30), Color(0.82, 0.76, 0.24), Color(0.98, 0.98, 0.82)],
}

const RAMP_ALIASES := {
	"heal": "healing", "restoration": "healing", "blessing": "healing",
	"mist": "teleport", "blink": "teleport", "portal": "teleport", "conjuration": "teleport",
	"wild shape": "shapeshift", "polymorph": "shapeshift", "transmutation": "shapeshift", "illusion": "psychic",
	"bludgeoning": "thunder", "piercing": "thunder", "slashing": "thunder",
}

const BY_NAME := {
	# Fire & Combustion
	"fireball": "fire_ball", "delayed blast fireball": "fire_ball", "meteor swarm": "fire_ball",
	"burning hands": "fire_wave", "fire storm": "fire_wave", "flame strike": "fire_wave", "aganazzar's scorcher": "fire_wave",
	"flaming sphere": "fire_embers", "wall of fire": "fire_embers", "incendiary cloud": "fire_embers", "faerie fire": "starlight_vortex",
	# Lightning & Thunder
	"lightning bolt": "arc_bolts", "chain lightning": "arc_bolts", "witch bolt": "arc_bolts", "lightning lure": "arc_bolts",
	"thunderwave": "shock_ripple", "shatter": "shock_ripple", "destructive wave": "shock_ripple", "booming blade": "shock_ripple",
	"call lightning": "storm_spark", "storm sphere": "storm_spark", "shocking grasp": "storm_spark", "storm of vengeance": "storm_spark",
	# Cold & Water
	"cone of cold": "frost_crystals", "ice storm": "frost_crystals", "ray of frost": "frost_crystals", "armor of agathys": "frost_crystals", "frostbite": "frost_crystals",
	"tidal wave": "water_surge", "control water": "water_surge", "tsunami": "water_surge", "wall of water": "water_surge", "watery sphere": "water_surge", "create or destroy water": "water_surge",
	"sleet storm": "blizzard_swirl", "freezing sphere": "blizzard_swirl", "otiluke's freezing sphere": "blizzard_swirl", "ice knife": "blizzard_swirl", "snilloc's snowball swarm": "blizzard_swirl",
	# Acid, Poison & Necrotic
	"stinking cloud": "drifting_cloud", "cloudkill": "drifting_cloud", "fog cloud": "drifting_cloud", "poison spray": "drifting_cloud", "gaseous form": "drifting_cloud",
	"acid splash": "acid_boil", "vitriolic sphere": "acid_boil", "melf's acid arrow": "acid_boil", "acid arrow": "acid_boil", "tasha's caustic brew": "acid_boil",
	"circle of death": "shadow_tendrils", "blight": "shadow_tendrils", "chill touch": "shadow_tendrils", "arms of hadar": "shadow_tendrils", "hunger of hadar": "shadow_tendrils", "toll the dead": "shadow_tendrils", "darkness": "shadow_tendrils", "inflict wounds": "shadow_tendrils",
	# Radiant & Arcane Force
	"sacred flame": "radiant_rays", "moonbeam": "radiant_rays", "sunbeam": "radiant_rays", "sunburst": "radiant_rays", "daylight": "radiant_rays", "guiding bolt": "radiant_rays", "sickening radiance": "radiant_rays",
	"magic missile": "force_pulse", "eldritch blast": "force_pulse", "shield": "force_pulse", "wall of force": "force_pulse", "forcecage": "force_pulse", "pulse wave": "force_pulse", "disintegrate": "force_pulse",
	"crown of stars": "starlight_vortex", "gravity sinkhole": "starlight_vortex", "maddening darkness": "starlight_vortex", "starry wisp": "starlight_vortex", "guiding star": "starlight_vortex",
	# Psychic & Mind
	"dissonant whispers": "psychic_waves", "mind whip": "psychic_waves", "tasha's mind whip": "psychic_waves", "psychic scream": "psychic_waves", "mind sliver": "psychic_waves",
	"synaptic static": "mind_shatter", "phantasmal killer": "mind_shatter", "raulothim's psychic lance": "mind_shatter", "psychic lance": "mind_shatter", "feeblemind": "mind_shatter",
	"hypnotic pattern": "hypnotic_swirl", "confusion": "hypnotic_swirl", "enemies abound": "hypnotic_swirl", "color spray": "hypnotic_swirl", "prismatic spray": "hypnotic_swirl",
	# Healing & Blessing
	"cure wounds": "healing_bloom", "healing word": "healing_bloom", "mass cure wounds": "healing_bloom", "mass healing word": "healing_bloom", "prayer of healing": "healing_bloom", "heal": "healing_bloom", "mass heal": "healing_bloom", "revivify": "healing_bloom",
	"spirit guardians": "divine_sigil", "bless": "divine_sigil", "shield of faith": "divine_sigil", "beacon of hope": "divine_sigil", "hallow": "divine_sigil", "sanctuary": "divine_sigil", "warding bond": "divine_sigil", "protection from evil and good": "divine_sigil",
	"aura of vitality": "life_stream", "lay on hands": "life_stream", "aid": "life_stream", "heroism": "life_stream", "regenerate": "life_stream", "lesser restoration": "life_stream", "greater restoration": "life_stream",
	# Teleportation
	"misty step": "mist_step", "far step": "mist_step", "blink": "mist_step", "fey step": "mist_step",
	"dimension door": "portal_rift", "teleport": "portal_rift", "teleportation circle": "portal_rift", "arcane gate": "portal_rift", "banishment": "portal_rift", "plane shift": "portal_rift", "scatter": "portal_rift",
	"thunder step": "thunder_blink", "vortex warp": "thunder_blink", "steel wind strike": "thunder_blink", "benign transposition": "thunder_blink",
	# Shapeshift & Transmutation
	"wild shape": "morph_swirl", "polymorph": "morph_swirl", "alter self": "morph_swirl", "meld into stone": "morph_swirl",
	"disguise self": "arcane_veil", "seeming": "arcane_veil", "invisibility": "arcane_veil", "greater invisibility": "arcane_veil", "blur": "arcane_veil", "mirror image": "arcane_veil",
	"enlarge/reduce": "primal_burst", "enlarge": "primal_burst", "reduce": "primal_burst", "true polymorph": "primal_burst", "shapechange": "primal_burst", "barkskin": "primal_burst", "stoneskin": "primal_burst", "haste": "primal_burst",
}

# Recommended playback length (seconds) for shorter single-creature effects; all others use LIFE.
const CUSTOM_LIFE := {
	"healing_bloom": 2.0,
	"divine_sigil": 2.4,
	"life_stream": 2.2,
	"mist_step": 1.6,
	"portal_rift": 2.0,
	"thunder_blink": 1.5,
	"morph_swirl": 2.0,
	"arcane_veil": 1.8,
	"primal_burst": 1.8,
}

# Returns [col_dark, col_mid, col_hot] as an Array of 3 Colors for any damage type or spell category.
static func ramp(damage_type: String) -> Array:
	var k := damage_type.strip_edges().to_lower()
	if RAMP_ALIASES.has(k):
		k = RAMP_ALIASES[k]
	if RAMPS.has(k):
		return RAMPS[k]
	return RAMPS["fire"]

# Converts an area shape string into the shader's `shape` int uniform (0..3).
static func shape_id(shape: String) -> int:
	match shape.strip_edges().to_lower():
		"cone": return 1
		"line": return 2
		"cube", "square": return 3
		_: return 0

# Picks the shader look name for a spell, damage type and shape (2-arg callers still work).
static func pick(spell: String, damage_type: String, shape := "sphere") -> String:
	var n := spell.strip_edges().to_lower()
	if BY_NAME.has(n):
		return BY_NAME[n]
	var dt := damage_type.strip_edges().to_lower()
	if RAMP_ALIASES.has(dt):
		dt = RAMP_ALIASES[dt]
	var sh := shape.strip_edges().to_lower()
	match dt:
		"fire":
			return "fire_wave" if sh in ["cone", "line", "cube"] else "fire_ball"
		"cold":
			return "frost_crystals" if sh in ["cone", "line", "cube"] else "blizzard_swirl"
		"lightning":
			return "arc_bolts" if sh in ["line", "cone"] else "storm_spark"
		"thunder":
			return "shock_ripple"
		"acid":
			return "acid_boil"
		"poison":
			return "drifting_cloud"
		"necrotic":
			return "shadow_tendrils"
		"radiant":
			return "radiant_rays"
		"force":
			return "force_pulse"
		"psychic":
			return "psychic_waves" if sh in ["sphere", "cone"] else "mind_shatter"
		"water":
			return "water_surge"
		"healing":
			return "healing_bloom"
		"teleport":
			return "mist_step"
		"shapeshift":
			return "morph_swirl"
	# Fallback by shape when a spell has an unknown or empty damage type.
	if sh in ["cone", "line", "cube"]:
		return "fire_wave"
	return ""

# Recommended duration for an effect (shorter for single-creature heals, teleports and shifts).
static func life_for(fx: String) -> float:
	return float(CUSTOM_LIFE.get(fx, LIFE))

# Convenience helper to set colour ramp and shape uniforms on a ShaderMaterial in one call.
static func apply(mat: ShaderMaterial, damage_type: String, shape := "sphere", dir := Vector2.RIGHT, span := 0.15, arriving := false) -> void:
	var r := ramp(damage_type)
	mat.set_shader_parameter("col_dark", Vector3(r[0].r, r[0].g, r[0].b))
	mat.set_shader_parameter("col_mid", Vector3(r[1].r, r[1].g, r[1].b))
	mat.set_shader_parameter("col_hot", Vector3(r[2].r, r[2].g, r[2].b))
	mat.set_shader_parameter("shape", shape_id(shape))
	mat.set_shader_parameter("dir", dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT)
	mat.set_shader_parameter("span", span)
	mat.set_shader_parameter("arriving", arriving)

# How long before the damage shows: the bead, then the effect.
static func delay(fx: String, flies: bool) -> float:
	return (FLY if flies else 0.0) + (LIFE if fx != "" else 0.8)

static func shader(fx: String) -> Shader:
	return load("res://ui/fx/%s.gdshader" % fx) if fx != "" and ResourceLoader.exists("res://ui/fx/%s.gdshader" % fx) else null
