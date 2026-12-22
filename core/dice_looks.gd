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

# Anyone's, from the start.
const FREE := {
	"glass": {"name": "Glass", "body": "#5a9efa6b", "rough": 0.04, "num": "#f7faff", "glass": true, "spec": 0.9},
	"metal": {"name": "Metal", "body": "#c3c8cf", "rough": 0.38, "metal": 1.0, "num": "#15171c"},
	"bone": {"name": "Bone", "body": "#e6dbc2", "rough": 0.85, "num": "#5a2318"},
	"astral": {"name": "Astral", "body": "#0f1436", "rough": 0.6, "spec": 0.15, "num": "#8ff0ff", "num_glow": true, "rim": "#8ff0ff", "rim_r": 0.022, "rim_glow": 1.2},
}

# Earned (core/dice_feats.gd says how). In the order they're listed.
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

# The id to roll with: the character's own choice (ch.dice.look), or its art theme's set. One this
# app doesn't know (a newer app's at the table) rolls as the plain theme.
static func id_for(ch: Dictionary, theme_id: String) -> String:
	var d = ch.get("dice")
	var id := str(d.get("look", "")) if d is Dictionary else ""
	return id if known(id) else "theme:" + (theme_id if THEMES.has(theme_id) else "obsidian")

static func known(id: String) -> bool:
	return FREE.has(id) or SKINS.has(id) or (id.begins_with("theme:") and THEMES.has(id.substr(6)))

static func name_of(id: String) -> String:
	if FREE.has(id):
		return FREE[id].name
	return SKINS[id].name if SKINS.has(id) else "Theme's own"

# Everything needed to draw it, the gaps filled in: {id, body, tex, rough, metal, spec, num,
# num_glow, rim, rim_r (0: none), rim_metal, rim_rough, rim_glow, glass}.
static func look(id: String) -> Dictionary:
	if not known(id):
		id = "theme:obsidian"
	var l := {"id": id, "body": "#ffffff", "tex": "", "rough": 0.45, "metal": 0.0, "spec": 0.5, "num": "#ffffff", "num_glow": false,
		"rim": "#ffffff", "rim_r": 0.0, "rim_metal": 0.75, "rim_rough": 0.35, "rim_glow": 0.0, "glass": false}
	if FREE.has(id):
		l.merge(FREE[id], true)
	elif SKINS.has(id):
		l.merge(SKINS[id], true)
		l.tex = ART + id + ".png"
	else:
		var c: Array = THEMES[id.substr(6)]
		l.merge({"body": c[0], "num": c[1], "rim": c[2], "rim_r": 0.04}, true)
	for k in ["body", "num", "rim"]:
		l[k] = Color(str(l[k]))
	return l
