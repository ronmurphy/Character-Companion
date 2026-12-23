# How the dice look: a set for each art theme, a few sets anyone can wear, and the skins earned by
# feats (the user's picks, 2026-12-21: mockups/shots/app/dice-looks-options.jpg B and
# dice-rewards-options.jpg). Plain data: the body's colour or picture, its finish, the numbers, the
# rims along the edges. ui/dice_mesh.gd makes the dice from it. A look's id goes to the others at
# the table with a roll ("theme:walnut", "metal", "dragon"), never a picture or code.
extends RefCounted

const ART := "res://art/dice/"  # the skins' pictures: drawn in code, ours

# An art theme's own set: the accent on the rims, and a body colour of its own (several dark themes
# came out alike in the picture).
const THEMES := {
	"obsidian": ["#1a2440", "#f0d9a4", "#d4a857"],
	"walnut": ["#4b2d19", "#f4e0b4", "#c89b54"],
	"hearthstone": ["#31482f", "#f0c8a0", "#c47d4e"],
	"journal": ["#5c281c", "#f6deb0", "#d48a3b"],
	"vellum": ["#f1e7d0", "#6e4218", "#b58a52"],
	"amethyst": ["#3a1d5e", "#eddcff", "#b98ee8"],
	"lilac": ["#e4d5f3", "#54298a", "#9a74c8"],
	"dragonscale": ["#143f2b", "#f4d29a", "#c98a3c"],
	"arcanist": ["#14306c", "#e4f3ff", "#8fc9f0"],
	"inkmaps": ["#efdfbd", "#8a3c1e", "#2f5d73"],
	"crimson_ledger": ["#611422", "#f4d596", "#b8843a"],
	"cartographers_slate": ["#21464d", "#f8d0b0", "#d98a5f"],
	"archivists_vellum": ["#f3ebd8", "#1f5a53", "#4d948b"],
}

# Sets where each kind of die has a look of its own, as the first D&D boxes' dice had (the user's own
# dice, 2026-12-23: mockups/dice-user/, "each die is a different color"). "d%" is a d100's tens.
# STARTER is what a character rolls until they choose ("that can be everyone's starter set"); it and
# the gummi ones are anyone's, the gemstones are earned (core/dice_feats.gd).
const STARTER := "starter"
const SETS := {
	"starter": {"name": "Starter", "all": {"rough": 0.32, "spec": 0.55, "num": "#ffffff"}, "each": {
		"d4": {"body": "#efc31c", "num": "#1b1b1f"}, "d6": {"body": "#dd4a1e"}, "d8": {"body": "#23893f"}, "d10": {"body": "#7a3aa8"},
		"d%": {"body": "#26272c"}, "d12": {"body": "#1f57c0"}, "d20": {"body": "#cfccc3", "num": "#141418"}}},
	"gummi": {"name": "Gummi", "all": {"gummi": true, "num": "#f3d27a"}, "each": {
		"d4": {"body": "#1273e0"}, "d6": {"body": "#ee2130"}, "d8": {"body": "#f98a12", "num": "#fff6d6"}, "d10": {"body": "#79d21c", "num": "#234d05"},
		"d%": {"body": "#f6c417", "num": "#6b3d04"}, "d12": {"body": "#0fb09a", "num": "#fff3c8"}, "d20": {"body": "#a01fa0"}}},
	"gems": {"name": "Gemstones", "all": {"rough": 0.2, "spec": 0.4, "num": "#f0c95a"}, "each": {
		"d4": {"tex": "gem_teal", "num": "#ffffff"}, "d6": {"tex": "gem_sodalite", "num": "#ffc928", "num_edge": "#2a1a04"}, "d8": {"tex": "gem_malachite", "num": "#0a0d0c"},
		"d10": {"tex": "gem_howlite", "num": "#0c0c0e"}, "d%": {"tex": "gem_jasper"}, "d12": {"tex": "gem_amethyst", "num": "#ffd76a"},
		"d20": {"tex": "gem_goldstone", "num": "#ffffff"}}},
}

# Anyone's from the start, but for the engraved gold, which is earned (core/dice_feats.gd).
const FREE := {
	"engraved": {"name": "Engraved gold", "body": "#0d0b08", "metal": 1.0, "rough": 0.2, "num": "#f5bd2e", "engraved": true, "num_k": 0.8},
	"glass": {"name": "Glass", "body": "#5a9efa6b", "rough": 0.04, "num": "#f7faff", "glass": true, "spec": 0.9},
	"metal": {"name": "Metal", "body": "#c3c8cf", "rough": 0.38, "metal": 1.0, "num": "#15171c"},
	"bone": {"name": "Bone", "body": "#e6dbc2", "rough": 0.85, "num": "#5a2318"},
	"astral": {"name": "Astral", "body": "#0f1436", "rough": 0.6, "spec": 0.15, "num": "#8ff0ff", "num_glow": true, "rim": "#8ff0ff", "rim_r": 0.022, "rim_glow": 1.2},
}

# Earned (core/dice_feats.gd says how), each with a picture of its own. In the order they're listed.
const SKINS := {
	"dragon": {"name": "Dragon scale", "num": "#f0c060", "rim": "#c98a3c", "rim_r": 0.035, "metal": 0.5, "rough": 0.4},
	"steel": {"name": "Honed steel", "num": "#15171c", "metal": 1.0, "rough": 0.32},
	"cracked": {"name": "Cracked bone", "num": "#5a2318", "rough": 0.85},
	"phoenix": {"name": "Phoenix", "num": "#ffe08a", "rim": "#ff8a2a", "rim_r": 0.03, "metal": 0.1, "rough": 0.45},
	"goldleaf": {"name": "Gold leaf", "num": "#3a2408", "metal": 0.45, "rough": 0.25},
	"molten": {"name": "Molten", "num": "#ffd36a", "rim": "#e8430c", "rim_r": 0.03, "rough": 0.6},
	"runes": {"name": "Arcane runes", "num": "#c8f4ff", "rim": "#3fd0ff", "rim_r": 0.025, "rough": 0.5},
	"stone": {"name": "Warded stone", "num": "#efe7d2", "rough": 0.9},
	"stars": {"name": "Starfield", "num": "#8ff0ff", "num_glow": true, "rim": "#8ff0ff", "rim_r": 0.022, "rim_glow": 1.2, "rough": 0.6},
	"wood": {"name": "Wood grain", "num": "#f6e6c4", "rim": "#5a3418", "rim_r": 0.03, "rim_metal": 0.0, "rough": 0.7},
	"bloodmoon": {"name": "Blood moon", "num": "#ff5a68", "rim": "#c4142a", "rim_r": 0.03, "metal": 0.2, "rough": 0.3},
	"marble": {"name": "Marble", "num": "#2f3a4a", "rough": 0.18},
}

# The id to roll with: the character's own choice (ch.dice.look), the starter set until they choose, or
# their art theme's ("theme": it follows the theme when that changes). One this app doesn't know (a
# newer app's) rolls as the theme's.
static func id_for(ch: Dictionary, theme_id: String) -> String:
	var d = ch.get("dice")
	var id := str(d.get("look", "")) if d is Dictionary else ""
	if id == "":
		return STARTER
	return id if known(id) else "theme:" + (theme_id if THEMES.has(theme_id) else "obsidian")

static func known(id: String) -> bool:
	return SETS.has(id) or FREE.has(id) or SKINS.has(id) or (id.begins_with("theme:") and THEMES.has(id.substr(6)))

static func name_of(id: String) -> String:
	if SETS.has(id):
		return SETS[id].name
	if FREE.has(id):
		return FREE[id].name
	return SKINS[id].name if SKINS.has(id) else "Theme's own"

# Everything needed to draw it, the gaps filled in: {id, body, tex, rough, metal, spec, num,
# num_glow, num_edge (their outline, none as usual), num_k (the numbers' size, 1 as usual), rim, rim_r (0: none), rim_metal, rim_rough, rim_glow,
# glass, gummi (a soft see-through candy), engraved (metal lines over a dark ground)}. kind: which die
# of a set ("d%": a d100's tens); the d20 when it isn't said.
static func look(id: String, kind := "d20") -> Dictionary:
	if not known(id):
		id = "theme:obsidian"
	var l := {"id": id, "body": "#ffffff", "tex": "", "rough": 0.45, "metal": 0.0, "spec": 0.5, "num": "#ffffff", "num_glow": false,
		"num_edge": "#00000000", "rim": "#ffffff", "rim_r": 0.0, "rim_metal": 0.75, "rim_rough": 0.35, "rim_glow": 0.0, "glass": false,
		"gummi": false, "engraved": false, "num_k": 1.0}
	if SETS.has(id):
		var s: Dictionary = SETS[id]
		l.merge(s.all, true)
		l.merge(s.each.get(kind, s.each.d20), true)
		l.id = "%s %s" % [id, kind]
		if l.tex != "":
			l.tex = ART + l.tex + ".png"
	elif FREE.has(id):
		l.merge(FREE[id], true)
	elif SKINS.has(id):
		l.merge(SKINS[id], true)
		l.tex = ART + id + ".png"
	else:
		var c: Array = THEMES[id.substr(6)]
		l.merge({"body": c[0], "num": c[1], "rim": c[2], "rim_r": 0.04}, true)
	for k in ["body", "num", "num_edge", "rim"]:
		l[k] = Color(str(l[k]))
	return l
