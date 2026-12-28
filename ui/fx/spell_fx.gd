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
	"fear": "psychic_waves", "sleep": "hypnotic_swirl", "slow": "hypnotic_swirl",
	# The ground and the air (no damage type to go by)
	"grease": "acid_boil", "web": "drifting_cloud", "gust of wind": "blizzard_swirl",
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
	"entangle": "primal_burst",
	"enlarge/reduce": "primal_burst", "enlarge": "primal_burst", "reduce": "primal_burst", "true polymorph": "primal_burst", "shapechange": "primal_burst", "barkskin": "primal_burst", "stoneskin": "primal_burst", "haste": "primal_burst",
	# Spells on a friend (data/in_app.json "buff") with no look above: one on each target's token
	# when it's cast (ui/sheet.gd _buff_cast).
	"mage armor": "force_pulse", "longstrider": "primal_burst", "fly": "primal_burst", "spider climb": "primal_burst",
	"darkvision": "arcane_veil", "see invisibility": "arcane_veil", "pass without trace": "arcane_veil", "dust of disappearance": "arcane_veil",
	"protection from energy": "divine_sigil", "death ward": "divine_sigil", "freedom of movement": "life_stream",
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

# The colour of a spell that does no damage (dt in its history line): its own, else its damage type's.
const TINT := {"entangle": "shapeshift", "fear": "necrotic", "hypnotic pattern": "psychic", "sleep": "force", "color spray": "psychic", "stinking cloud": "poison",
	"slow": "force", "grease": "necrotic", "web": "thunder", "gust of wind": "thunder"}

static func tint(spell: String, damage_type: String) -> String:
	return damage_type if damage_type != "" else str(TINT.get(spell.strip_edges().to_lower(), ""))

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
	# A spell with no damage type and no look of its own: a plain pulse in its shape (it was a fire wave: Slow
	# and Grease burned; the review, 2026-12-23).
	if sh in ["cone", "line", "cube"]:
		return "force_pulse"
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

# The colours when the spell's damage type has none of its own (Faerie Fire, Fog Cloud): the look's own.
const LOOK_RAMP := {
	"fire_ball": "fire", "fire_wave": "fire", "fire_embers": "fire",
	"arc_bolts": "lightning", "shock_ripple": "thunder", "storm_spark": "lightning",
	"frost_crystals": "cold", "water_surge": "water", "blizzard_swirl": "cold",
	"drifting_cloud": "poison", "acid_boil": "acid", "shadow_tendrils": "necrotic",
	"radiant_rays": "radiant", "force_pulse": "force", "starlight_vortex": "force",
	"psychic_waves": "psychic", "mind_shatter": "psychic", "hypnotic_swirl": "psychic",
	"healing_bloom": "healing", "divine_sigil": "radiant", "life_stream": "healing",
	"mist_step": "teleport", "portal_rift": "teleport", "thunder_blink": "thunder",
	"morph_swirl": "shapeshift", "arcane_veil": "teleport", "primal_burst": "shapeshift",
	"aura_ring": "radiant",
}

# The ramp for a look and a damage type: the type's, else the look's own.
static func ramp_key(fx: String, damage_type: String) -> String:
	var k := damage_type.strip_edges().to_lower()
	k = str(RAMP_ALIASES.get(k, k))
	return k if RAMPS.has(k) else str(LOOK_RAMP.get(fx, "fire"))

# A ready material for an effect on a map: its look, colours, shape and detail (ui/map_view.gd,
# ui/map_still.gd). area: core/area.gd's (in squares); life: how long it plays.
static func material(fx: String, damage_type: String, area: Dictionary, life := LIFE, arriving := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(fx)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("life", life)
	m.set_shader_parameter("octaves", 3 if OS.has_feature("mobile") else 5)  # lighter on a phone or tablet
	var sh := str(area.get("shape", "sphere"))
	var dir: Vector2 = area.get("dir", Vector2.RIGHT) if area.get("dir") is Vector2 else Vector2.RIGHT
	var span := float(area.get("width", 5)) / maxf(1.0, float(area.get("size", 60))) if sh == "line" else 0.15
	apply(m, ramp_key(fx, damage_type), sh, dir, span, arriving)
	return m

# Where the effect's square goes on the screen, as a Rect2: a sphere's middle and a cube's are the
# square's middle, a cone's or a line's point of origin is (the shaders draw it out along dir).
# to_px: a square's corner (Vector2, in squares) → the screen; sq_px: a square's side on the screen.
static func rect_for(area: Dictionary, sq_feet: int, to_px: Callable, sq_px: float, mid = null, feet := 0) -> Rect2:
	var half := 0.0
	var at := Vector2.ZERO
	match str(area.get("shape", "sphere")):
		"cube":
			var b: Rect2 = area.box
			at = to_px.call(b.get_center())
			half = b.size.x * 0.5 * sq_px
		"cone", "line":
			at = to_px.call(area.at)
			half = float(area.size) / sq_feet * sq_px
		_:
			at = to_px.call(mid if mid is Vector2 else area.at)
			half = float(feet if feet > 0 else int(area.get("size", 20))) / sq_feet * sq_px
	var s := Vector2(half, half) * 2.4
	return Rect2(at - s / 2.0, s)

# The bead to where an area lands (the wide map's and the upright phone's): an arc from the caster, a short trail behind
# it. f: how far it is, 0 to 1; k_s: the screen's scale (ui/kit.gd S).
static func bead(c: CanvasItem, a: Vector2, b: Vector2, f: float, k_s: float) -> void:
	var on := func(x: float) -> Vector2: return a.lerp(b, x) + Vector2(0, -sin(x * PI) * a.distance_to(b) * 0.18)
	for k in 10:
		c.draw_circle(on.call(clampf(f - k * 0.03, 0.0, 1.0)), maxf(1.0, (11.0 - k) * k_s), Color(1, 0.55, 0.15, 0.55 - k * 0.05))
	var at: Vector2 = on.call(clampf(f, 0.0, 1.0))
	c.draw_circle(at, 13 * k_s, Color(1, 0.6, 0.2, 0.6))
	c.draw_circle(at, 8 * k_s, Color(1, 0.95, 0.8))

# How long before the damage shows: the bead, then the effect.
static func delay(fx: String, flies: bool) -> float:
	return (FLY if flies else 0.0) + (LIFE if fx != "" else 0.8)

static func shader(fx: String) -> Shader:
	return load("res://ui/fx/%s.gdshader" % fx) if fx != "" and ResourceLoader.exists("res://ui/fx/%s.gdshader" % fx) else null

# A teleport's line for every screen, from the map it was made on: the wide one, or the upright phone's (which said
# nothing until 2026-12-26: no swirl anywhere).
static func jumped(net, tk: Dictionary, was: Vector2i, to: Vector2i, what: String) -> void:
	var fx := pick(what, "teleport")
	if net == null or shader(fx) == null or load("res://ui/fx/map_shade.gd").veiled(tk):
		return  # (one the DM hides: no swirl, no line)
	net.log_put({"k": "fx", "fx": fx, "what": what, "who": str(tk.get("name", "")), "tid": str(tk.get("id", "")),
		"c": was.x, "r": was.y, "c2": to.x, "r2": to.y, "at": Time.get_unix_time_from_system()})

# The effects a history line plays on single tokens (ui/map_view.gd, ui/map_still.gd): a heal on
# who got it (not a tap on the sheet's +, nor something to remember), a teleport where it left and
# then where it landed, a Wild Shape taken or left (core/table_net.gd _shape_tick).
# → [{fx, tk, sq (the token's top left square), delay (s), arriving, shape_from (Wild Shape)}].
static func token_effects(e: Dictionary, toks: Array, my_dev: String) -> Array:
	var of_dev := func(dev: String) -> Dictionary:
		for tk in toks:
			if tk is Dictionary and dev != "" and ((tk.get("me", false) and dev == my_dev) or str(tk.get("owner", "")) == dev):
				return tk
		return {}
	var at := func(tk: Dictionary) -> Vector2: return Vector2(float(tk.get("c", 0)), float(tk.get("r", 0)))
	match str(e.get("k", "")):
		"heal":
			var what := str(e.get("what", ""))
			if what == "+ on the sheet" or (int(e.get("n", 0)) <= 0 and int(e.get("temp", 0)) <= 0):
				return []
			var tk: Dictionary = of_dev.call(str(e.get("to_dev", "")))
			if tk.is_empty():
				for x in toks:
					if x is Dictionary and str(x.get("name", "")) == str(e.get("to", "-")):
						tk = x
						break
			if tk.is_empty():
				return []
			var fx := pick(what, "healing") if int(e.get("n", 0)) > 0 else str(BY_NAME.get(what.to_lower(), "divine_sigil"))
			return [{"fx": fx, "tk": tk, "sq": at.call(tk), "delay": 0.0, "arriving": false}]
		"fx":
			if e.has("auras"):
				return []  # a ring that stays (aura_material), not an effect that plays once
			if e.has("shape"):
				var tk: Dictionary = of_dev.call(str(e.get("dev", "")))
				if e.get("still", false) or tk.is_empty():
					return []
				return [{"fx": "morph_swirl", "tk": tk, "sq": at.call(tk), "delay": 0.0, "arriving": false, "shape_from": str(e.get("was", ""))}]
			var fx := str(e.get("fx", ""))
			var tk := {}
			for x in toks:
				if x is Dictionary and str(x.get("id", "-")) == str(e.get("tid", "")):
					tk = x
			var out := [{"fx": fx, "tk": tk, "sq": Vector2(float(e.get("c", 0)), float(e.get("r", 0))), "delay": 0.0, "arriving": false}]
			if e.has("c2"):
				out.append({"fx": fx, "tk": tk, "sq": Vector2(float(e.c2), float(e.get("r2", 0))), "delay": life_for(fx) * 0.45, "arriving": true})
			return out
	return []

# ---------- rings that stay on a token while a spell lasts (core/srd_spells.gd auras) ----------
# The user's pick D, 2026-12-09: Spirit Guardians' spirits circling at its 15 ft, Fire Shield's
# flames close round the token (warm or chill). aura: {kind: "spirits" or "flames", feet, dt}.
static func aura_material(aura: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("aura_ring")
	m.set_shader_parameter("seed", randf() * 6.0)
	m.set_shader_parameter("octaves", 3 if OS.has_feature("mobile") else 4)
	m.set_shader_parameter("mode", 1 if str(aura.get("kind", "")) == "flames" else 0)
	var r := ramp(ramp_key("aura_ring", str(aura.get("dt", ""))))
	m.set_shader_parameter("col_dark", Vector3(r[0].r, r[0].g, r[0].b))
	m.set_shader_parameter("col_mid", Vector3(r[1].r, r[1].g, r[1].b))
	m.set_shader_parameter("col_hot", Vector3(r[2].r, r[2].g, r[2].b))
	return m

# How often a ring moves, in seconds: 12 times a second on a phone or tablet (it may last 10
# minutes: the battery; the review, 2026-12-09), 20 on a computer.
static func aura_step_s() -> float:
	return 1.0 / 12.0 if OS.has_feature("mobile") else 0.05

# The rings on your own token, from your sheet (core/srd_spells.gd auras).
static func auras_of_sheet(ch: Dictionary) -> Array:
	return load("res://core/srd_spells.gd").auras(ch)

# Where a ring goes on the screen, and its shader's sizes: [rect, ring, inner] (ring and inner in
# half-sides of the rect). mid: the token's middle, tr: its radius, sq_px: a square's side, n: the
# squares it covers. Spirits circle at the spell's reach from the token's edge; flames hug the token.
static func aura_place(aura: Dictionary, mid: Vector2, tr: float, sq_px: float, sq_feet: int, n := 1) -> Array:
	var half := tr * 2.05
	var ring := 0.0
	if str(aura.get("kind", "")) != "flames":
		var reach := (float(aura.get("feet", 15)) / maxf(1.0, float(sq_feet)) + n * 0.5) * sq_px
		half = reach * 1.12
		ring = reach / half
	return [Rect2(mid - Vector2(half, half), Vector2(half, half) * 2.0), ring, tr / half]

# Every look drawn once, 1 px and past its end, when a map first opens: a phone prepares (compiles)
# a shader the first time it draws one, which would stutter the first Fireball of the night. A few
# per frame (WARM_PER_FRAME), so opening the map doesn't pause for all of them at once; each rect
# goes after half a second. Once per run: a map closed partway leaves the rest for the next one.
const WARM_PER_FRAME := 3
static var _warm := {}  # look → done
static var _warming := false

static func warm_up(on: Control) -> void:
	if _warming or not is_instance_valid(on) or not on.is_inside_tree():
		return
	var todo := []
	for fx in LOOK_RAMP:
		if not _warm.has(str(fx)) and shader(str(fx)) != null:
			todo.append(str(fx))
	if todo.is_empty():
		return
	_warming = true
	var tree := on.get_tree()
	for i in range(0, todo.size(), WARM_PER_FRAME):
		if not is_instance_valid(on) or not on.is_inside_tree():
			break
		for fx in todo.slice(i, i + WARM_PER_FRAME):
			var r := ColorRect.new()
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.show_behind_parent = true
			r.size = Vector2(1, 1)
			var m := material(fx, "", {"shape": "sphere"})
			m.set_shader_parameter("age", 99.0)  # past its end: nothing shows
			r.material = m
			on.add_child(r, false, Node.INTERNAL_MODE_FRONT)
			_warm[fx] = true
			tree.create_timer(0.5).timeout.connect(_warm_gone.bind(r.get_instance_id()))
		await tree.process_frame
	_warming = false

# One done warming. By its id: the map may have closed since, and it with it (tests/text_size_check.gd
# failed now and then on this: "Lambda capture … was freed", three a frame).
static func _warm_gone(id: int) -> void:
	var r = instance_from_id(id)
	if r is Node:
		r.queue_free()

# Whether every look has been prepared (the tests).
static func warmed() -> bool:
	for fx in LOOK_RAMP:
		if not _warm.has(str(fx)) and shader(str(fx)) != null:
			return false
	return true
