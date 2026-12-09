# The art themes, chosen per character (stored in the character file's `display.theme`).
# Each is a dictionary of colours, fonts and panel styles (see kit.gd's P() for the keys).
extends RefCounted

const K := preload("res://ui/kit.gd")

# In the order the theme picker shows them.
const IDS := ["obsidian", "walnut", "hearthstone", "journal", "vellum", "amethyst", "lilac", "dragonscale", "arcanist", "inkmaps"]
const NAMES := {"obsidian": "Obsidian & Astral", "walnut": "Candlelit Walnut", "hearthstone": "Hearthstone & Moss",
	"journal": "Field Journal", "vellum": "Vellum (light)",
	"amethyst": "Amethyst Geode", "lilac": "Lilac Dawn (light)", "dragonscale": "Dragon-Scale Bound",
	"arcanist": "Arcanist's Notebook", "inkmaps": "Ink-Stained Maps (light)",
	"crimson_ledger": "Crimson Ledger", "archivists_vellum": "Archivist's Vellum (light)", "cartographers_slate": "Cartographer's Slate"}
# The DM's own themes (the DM screen's Theme; the user, 2026-12-08: colours from Gemini, the
# textures and background drawings ours): not offered for characters.
const DM_IDS := ["obsidian", "crimson_ledger", "cartographers_slate", "archivists_vellum"]

static var _cache := {}

static func C(h: String) -> Color:
	return Color(h)

static func get_theme(id: String) -> Dictionary:
	if not (id in IDS) and not (id in DM_IDS):
		id = "obsidian"
	if not _cache.has(id):
		match id:
			"amethyst": _cache[id] = _amethyst()
			"lilac": _cache[id] = _lilac()
			"dragonscale": _cache[id] = _dragonscale()
			"arcanist": _cache[id] = _arcanist()
			"inkmaps": _cache[id] = _inkmaps()
			"crimson_ledger": _cache[id] = _crimson_ledger()
			"archivists_vellum": _cache[id] = _archivists_vellum()
			"cartographers_slate": _cache[id] = _cartographers_slate()
			"walnut": _cache[id] = _walnut()
			"hearthstone": _cache[id] = _hearthstone()
			"journal": _cache[id] = _journal()
			"vellum": _cache[id] = _vellum()
			_: _cache[id] = _obsidian()
		_cache[id]["id"] = id
		_cache[id]["name"] = NAMES[id]
	return _cache[id]

# ---------- the players' asks (2026-12-08): a player's purples, and three more ----------

# Amethyst Geode (a player's ask: "purples, especially amethyst"): deep violet, polished-gem panels, crystal
# clusters growing in from the corners (dark).
static func _amethyst() -> Dictionary:
	var gem := C("#b98ee8")
	return {
		"facets": true,
		"bg": {"fill": C("#1d1428"), "fill2": C("#110b19"), "grain": 3, "noise": 0.16},
		"fh": K.font("Alegreya", 700), "fb": K.font("SourceSans3", 500), "fn": K.font("SourceSans3", 600, true),
		"text": C("#f3ecfa"), "text2": C("#a99bb8"), "accent": gem, "danger": C("#e0607a"), "success": C("#6fc0a0"),
		"ring": {"border": gem, "bw": 2.2},
		"card": {"fill": C("#261b33"), "fill2": C("#1c1426"), "radius": 16, "border": Color(gem, 0.3), "bw": 1.2, "bevel": 3, "bevel_k": 0.16, "top_hi": Color(1, 1, 1, 0.08), "shadow": true, "shadow_a": 0.4},
		"chip": {"fill": C("#33264a"), "fill2": C("#271c38"), "radius": 12, "bevel": 4, "bevel_k": 0.3, "top_hi": Color(1, 1, 1, 0.1)},
		"abil_card": {"fill": C("#2b1f3b"), "fill2": C("#21182e"), "radius": 12, "bevel": 3, "bevel_k": 0.2, "border": Color(C("#c9b3e6"), 0.14), "bw": 1.0},
		"abil_card_prof": {"fill": C("#33244a"), "fill2": C("#271c38"), "radius": 12, "bevel": 3, "bevel_k": 0.2, "border": Color(gem, 0.75), "bw": 1.4},
		"round_btn_red": _round_btn(C("#e0607a")), "round_btn_green": _round_btn(C("#6fc0a0")),
		"roll_btn": {"fill": Color(gem, 0.12), "radius": 10, "border": Color(gem, 0.6), "bw": 1.2},
		"nav": {"fill": C("#170f20"), "top_hi": Color(gem, 0.55)},
		"sheet": {"fill": C("#2a1e39"), "fill2": C("#20172c"), "radius": 20, "border": Color(gem, 0.55), "bw": 1.2, "top_hi": Color(1, 1, 1, 0.1), "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#150f1d"), "radius": 10, "border": Color(gem, 0.4), "bw": 1.0},
	}

# Lilac Dawn (the same purples, in daylight): pale lilac stone, deep amethyst ink, the same crystals (light).
static func _lilac() -> Dictionary:
	var gem := C("#6b3fa0")
	var ink := C("#3b2a4f")
	return {
		"facets": true,
		"bg": {"fill": C("#eee7f4"), "fill2": C("#ddd1ea"), "grain": 3, "noise": 0.08},
		"fh": K.font("Alegreya", 700), "fb": K.font("SourceSans3", 500), "fn": K.font("SourceSans3", 600, true),
		"text": C("#241a2e"), "text2": C("#5f5270"), "accent": gem, "danger": C("#b3344e"), "success": C("#2f7a5b"),
		"ring": {"border": gem, "bw": 2.2},
		"card": {"fill": C("#f8f4fb"), "fill2": C("#eee6f5"), "radius": 16, "border": Color(gem, 0.28), "bw": 1.2, "bevel": 2, "bevel_k": 0.1, "top_hi": Color(1, 1, 1, 0.6), "shadow": true, "shadow_a": 0.14},
		"chip": {"fill": C("#e2d6ee"), "fill2": C("#d5c6e4"), "radius": 12, "bevel": 2, "bevel_k": 0.14, "top_hi": Color(1, 1, 1, 0.5)},
		"abil_card": {"fill": C("#f5f0fa"), "fill2": C("#ebe2f3"), "radius": 12, "border": Color(ink, 0.18), "bw": 1.0},
		"abil_card_prof": {"fill": C("#efe5f8"), "fill2": C("#e4d6f1"), "radius": 12, "border": Color(gem, 0.7), "bw": 1.4},
		"round_btn_red": _round_btn(C("#b3344e")), "round_btn_green": _round_btn(C("#2f7a5b")),
		"roll_btn": {"fill": Color(gem, 0.1), "radius": 10, "border": Color(gem, 0.6), "bw": 1.2},
		"nav": {"fill": C("#e3d9ee"), "top_hi": Color(gem, 0.4)},
		"sheet": {"fill": C("#fbf8fd"), "fill2": C("#f1eaf7"), "radius": 20, "border": Color(gem, 0.5), "bw": 1.2, "top_hi": Color(1, 1, 1, 0.65), "shadow": true, "shadow_a": 0.22, "shadow_size": 16},
		"field": {"fill": C("#ebe3f3"), "radius": 10, "border": Color(ink, 0.3), "bw": 1.0},
	}

# Dragon-Scale Bound: a spellbook bound in green dragon hide, bronze stitching, scales at the edges (dark).
static func _dragonscale() -> Dictionary:
	var bronze := C("#c98a3c")
	return {
		"scales": true,
		"bg": {"fill": C("#15221b"), "fill2": C("#0b130f"), "grain": 4, "noise": 0.2},
		"fh": K.font("Fraunces", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#eef0e6"), "text2": C("#9fae9c"), "accent": bronze, "danger": C("#d9573f"), "success": C("#7fb069"),
		"ring": {"border": bronze, "bw": 2.5},
		"card": {"fill": C("#1d2b23"), "fill2": C("#16211b"), "radius": 14, "grain": 4, "noise": 0.15, "stitch": Color(bronze, 0.55), "stitch_inset": 6, "shadow": true, "shadow_a": 0.4},
		"chip": {"fill": C("#28392f"), "fill2": C("#1d2b23"), "radius": 12, "grain": 4, "noise": 0.2, "bevel": 3, "bevel_k": 0.25},
		"abil_card": {"fill": C("#22322a"), "fill2": C("#1a261f"), "radius": 12, "grain": 4, "noise": 0.14, "border": Color(C("#9fae9c"), 0.16), "bw": 1.0},
		"abil_card_prof": {"fill": C("#26382e"), "fill2": C("#1c2a22"), "radius": 12, "grain": 4, "noise": 0.14, "stitch": Color(bronze, 0.85), "stitch_inset": 4},
		"round_btn_red": _round_btn(C("#d9573f")), "round_btn_green": _round_btn(C("#7fb069")),
		"roll_btn": {"fill": Color(bronze, 0.12), "radius": 10, "border": Color(bronze, 0.58), "bw": 1.2},
		"nav": {"fill": C("#101a15"), "fill2": C("#0b130f"), "grain": 4, "noise": 0.16, "top_hi": Color(bronze, 0.5)},
		"sheet": {"fill": C("#20302a"), "fill2": C("#18251f"), "radius": 18, "grain": 4, "noise": 0.15, "stitch": Color(bronze, 0.6), "stitch_inset": 7, "shadow": true, "shadow_a": 0.62, "shadow_size": 18},
		"field": {"fill": C("#0f1814"), "radius": 10, "border": Color(bronze, 0.38), "bw": 1.0},
	}

# Arcanist's Notebook: midnight graph paper, silver-blue ink, a spell circle drawn behind (dark).
static func _arcanist() -> Dictionary:
	var silver := C("#8fc9f0")
	return {
		"sigil": true,
		"bg": {"fill": C("#111a2e"), "fill2": C("#0a1020"), "grain": 1, "noise": 0.02},
		"fh": K.font("Lora", 700), "fb": K.font("SourceSans3", 500), "fn": K.font("SourceSans3", 600, true),
		"text": C("#eaf0fb"), "text2": C("#8e9bb8"), "accent": silver, "danger": C("#e06a6a"), "success": C("#6cc4a4"),
		"ring": {"border": silver, "bw": 2.0},
		"card": {"fill": C("#16213a"), "fill2": C("#121b30"), "radius": 14, "border": Color(silver, 0.28), "bw": 1.0, "top_hi": Color(silver, 0.12), "shadow": true, "shadow_a": 0.38},
		"chip": {"fill": C("#1e2b48"), "fill2": C("#18233b"), "radius": 12, "top_hi": Color(silver, 0.14)},
		"abil_card": {"fill": C("#1a2540"), "fill2": C("#152036"), "radius": 12, "border": Color(silver, 0.16), "bw": 1.0},
		"abil_card_prof": {"fill": C("#1e2b4a"), "fill2": C("#18233c"), "radius": 12, "border": Color(silver, 0.7), "bw": 1.3, "top_hi": Color(silver, 0.18)},
		"round_btn_red": _round_btn(C("#e06a6a")), "round_btn_green": _round_btn(C("#6cc4a4")),
		"roll_btn": {"fill": Color(silver, 0.1), "radius": 10, "border": Color(silver, 0.55), "bw": 1.2},
		"nav": {"fill": C("#0d1426"), "top_hi": Color(silver, 0.5)},
		"sheet": {"fill": C("#18233e"), "fill2": C("#131c33"), "radius": 18, "border": Color(silver, 0.5), "bw": 1.2, "top_hi": Color(silver, 0.14), "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#0d1426"), "radius": 10, "border": Color(silver, 0.38), "bw": 1.0},
	}

# Ink-Stained Maps: warm map paper, sepia ink, a red route; a coastline and ink blots behind (light).
static func _inkmaps() -> Dictionary:
	var sepia := C("#9a4a2a")
	var ink := C("#3a2c1e")
	return {
		"inkmap": true,
		"bg": {"fill": C("#e9dcc0"), "fill2": C("#d8c6a0"), "grain": 4, "noise": 0.1},
		"fh": K.font("Merriweather", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#2a2118"), "text2": C("#6a5a45"), "accent": sepia, "danger": C("#a8322a"), "success": C("#3d6e45"),
		"ring": {"border": sepia, "bw": 2.0},
		"card": {"fill": C("#f2e7cf"), "fill2": C("#e7d8b8"), "radius": 12, "grain": 4, "noise": 0.08, "stitch": Color(ink, 0.3), "stitch_inset": 5, "dash": 4.0, "shadow": true, "shadow_a": 0.18},
		"chip": {"fill": C("#e2d2b0"), "fill2": C("#d5c39d"), "radius": 10, "grain": 4, "noise": 0.08, "bevel": 2, "bevel_k": 0.12},
		"abil_card": {"fill": C("#f0e4c9"), "fill2": C("#e5d5b3"), "radius": 12, "grain": 4, "noise": 0.07, "border": Color(ink, 0.22), "bw": 1.0},
		"abil_card_prof": {"fill": C("#f3e3c4"), "fill2": C("#e8d3ac"), "radius": 12, "grain": 4, "noise": 0.07, "border": Color(sepia, 0.7), "bw": 1.4},
		"round_btn_red": _round_btn(C("#a8322a")), "round_btn_green": _round_btn(C("#3d6e45")),
		"roll_btn": {"fill": Color(sepia, 0.1), "radius": 10, "border": Color(sepia, 0.6), "bw": 1.2},
		"nav": {"fill": C("#ddcca7"), "fill2": C("#d1bd95"), "grain": 4, "noise": 0.08, "top_hi": Color(ink, 0.35)},
		"sheet": {"fill": C("#f5ebd5"), "fill2": C("#eadcbe"), "radius": 18, "grain": 4, "noise": 0.07, "stitch": Color(sepia, 0.45), "stitch_inset": 7, "dash": 4.0, "shadow": true, "shadow_a": 0.25, "shadow_size": 16},
		"field": {"fill": C("#eadfc6"), "radius": 10, "border": Color(ink, 0.35), "bw": 1.0},
	}

# ---------- the DM's themes ----------

# Crimson Ledger: candlelit oxblood leather, brass stitching, a ruled ledger behind (dark).
# A deeper, antique brass than Obsidian's gold (the user, 2026-12-08), so the two don't look alike.
static func _crimson_ledger() -> Dictionary:
	var brass := C("#b8843a")
	return {
		"ledger": true,
		"bg": {"fill": C("#1d1416"), "fill2": C("#110c0e"), "grain": 4, "noise": 0.22},
		"fh": K.font("Fraunces", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#f5efe6"), "text2": C("#a8989b"), "accent": brass, "danger": C("#e05a47"), "success": C("#5ca67c"),
		"ring": {"border": brass, "bw": 2.0},
		"card": {"fill": C("#2a1c1f"), "fill2": C("#1e1517"), "radius": 14, "grain": 4, "noise": 0.16, "stitch": Color(brass, 0.5), "stitch_inset": 6, "shadow": true, "shadow_a": 0.4},
		"chip": {"fill": C("#34232a"), "fill2": C("#261a1d"), "radius": 10, "grain": 4, "noise": 0.18, "bevel": 3, "bevel_k": 0.22},
		"abil_card": {"fill": C("#2a1c1f"), "fill2": C("#21171a"), "radius": 12, "grain": 4, "noise": 0.14, "border": Color(C("#b09da0"), 0.16), "bw": 1.0},
		"abil_card_prof": {"fill": C("#33222a"), "fill2": C("#271a1f"), "radius": 12, "grain": 4, "noise": 0.14, "stitch": Color(brass, 0.8), "stitch_inset": 4},
		"round_btn_red": _round_btn(C("#e05a47")), "round_btn_green": _round_btn(C("#5ca67c")),
		"roll_btn": {"fill": Color(brass, 0.12), "radius": 10, "border": Color(brass, 0.58), "bw": 1.2},
		"nav": {"fill": C("#170f12"), "fill2": C("#110c0e"), "grain": 4, "noise": 0.18, "top_hi": Color(brass, 0.5)},
		"sheet": {"fill": C("#2e1f23"), "fill2": C("#22171a"), "radius": 18, "grain": 4, "noise": 0.15, "stitch": Color(brass, 0.6), "stitch_inset": 7, "shadow": true, "shadow_a": 0.62, "shadow_size": 18},
		"field": {"fill": C("#150f11"), "radius": 10, "border": Color(brass, 0.38), "bw": 1.0},
	}

# Cartographer's Slate: sea-chart slate, copper dividers, a chart grid and compass rose (dark).
static func _cartographers_slate() -> Dictionary:
	var copper := C("#d98a5f")
	return {
		"chart": true,
		"bg": {"fill": C("#152024"), "fill2": C("#0c1315"), "grain": 3, "noise": 0.3},
		"fh": K.font("Lora", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#edf2f0"), "text2": C("#8fa3a6"), "accent": copper, "danger": C("#d95b5b"), "success": C("#58a898"),
		"ring": {"border": copper, "bw": 2.0},
		"card": {"fill": C("#1b282c"), "fill2": C("#152024"), "radius": 14, "grain": 3, "noise": 0.14, "border": Color(copper, 0.3), "bw": 1.2, "shadow": true, "shadow_a": 0.36},
		"chip": {"fill": C("#2a3a40"), "fill2": C("#1c292e"), "radius": 12, "grain": 3, "noise": 0.28, "bevel": 4, "bevel_k": 0.35},
		"abil_card": {"fill": C("#24343a"), "fill2": C("#1a272b"), "radius": 12, "grain": 3, "noise": 0.25, "bevel": 4, "bevel_k": 0.3},
		"abil_card_prof": {"fill": C("#24343a"), "fill2": C("#1a272b"), "radius": 12, "grain": 3, "noise": 0.25, "bevel": 4, "bevel_k": 0.3, "border": copper, "bw": 1.5},
		"round_btn_red": _round_btn(C("#d95b5b")), "round_btn_green": _round_btn(C("#58a898")),
		"roll_btn": {"fill": Color(copper, 0.11), "radius": 10, "border": Color(copper, 0.56), "bw": 1.2},
		"nav": {"fill": C("#101a1d"), "fill2": C("#0c1315"), "grain": 3, "noise": 0.25, "top_hi": Color(copper, 0.5)},
		"sheet": {"fill": C("#1f2e33"), "fill2": C("#182428"), "radius": 18, "grain": 3, "noise": 0.14, "border": Color(copper, 0.55), "bw": 1.5, "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#10181b"), "radius": 10, "border": Color(copper, 0.36), "bw": 1.0},
	}

# Archivist's Vellum: sunlit vellum, walnut ink, verdigris; ruled margins and corner flourishes (light).
static func _archivists_vellum() -> Dictionary:
	var verdigris := C("#2b6e66")
	var ink := C("#4a3d2f")
	return {
		"corners": true,
		"bg": {"fill": C("#efe8d8"), "fill2": C("#e2d8c2"), "grain": 4, "noise": 0.07},
		"fh": K.font("Alegreya", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#231c15"), "text2": C("#5e5347"), "accent": verdigris, "danger": C("#b83b2b"), "success": C("#2d7a53"),
		"ring": {"border": verdigris, "bw": 2.0},
		"card": {"fill": C("#f8f3e8"), "fill2": C("#efe7d6"), "radius": 12, "grain": 4, "noise": 0.05, "stitch": Color(ink, 0.28), "stitch_inset": 5, "dash": 3.0, "shadow": true, "shadow_a": 0.14},
		"chip": {"fill": C("#e4dac6"), "fill2": C("#d8ccb4"), "radius": 10, "grain": 4, "noise": 0.06, "bevel": 2, "bevel_k": 0.12},
		"abil_card": {"fill": C("#f6f0e3"), "fill2": C("#ede4d1"), "radius": 12, "grain": 4, "noise": 0.05, "border": Color(ink, 0.2), "bw": 1.0},
		"abil_card_prof": {"fill": C("#ebf2ee"), "fill2": C("#dfe9e3"), "radius": 12, "grain": 4, "noise": 0.05, "border": Color(verdigris, 0.65), "bw": 1.3},
		"round_btn_red": _round_btn(C("#b83b2b")), "round_btn_green": _round_btn(C("#2d7a53")),
		"roll_btn": {"fill": Color(verdigris, 0.12), "radius": 10, "border": Color(verdigris, 0.62), "bw": 1.2},
		"nav": {"fill": C("#dfd5c0"), "fill2": C("#d3c7ae"), "grain": 4, "noise": 0.06, "top_hi": Color(ink, 0.35)},
		"sheet": {"fill": C("#fbf7ee"), "fill2": C("#f1e9da"), "radius": 18, "grain": 4, "noise": 0.05, "stitch": Color(verdigris, 0.45), "stitch_inset": 7, "dash": 3.0, "shadow": true, "shadow_a": 0.25, "shadow_size": 16},
		"field": {"fill": C("#e8decb"), "radius": 10, "border": Color(ink, 0.35), "bw": 1.0},
	}

static func _round_btn(col: Color, a := 0.14) -> Dictionary:
	return {"fill": Color(col, a), "radius": 26, "border": Color(col, 0.6), "bw": 1.2}

static func _obsidian() -> Dictionary:
	var gold := C("#d4a857")
	return {
		"stars": true,
		"bg": {"fill": C("#131820"), "fill2": C("#0d1117"), "grain": 1, "noise": 0.015},
		"fh": K.font("Lora", 700), "fb": K.font("IBMPlexSans", 500), "fn": K.font("IBMPlexSans", 600, true),
		"text": C("#f4f1ea"), "text2": C("#949db0"), "accent": gold, "danger": C("#d0604f"), "success": C("#5aa3a4"),
		"ring": {"border": gold, "bw": 2.0},
		"card": {"fill": C("#1b222d"), "fill2": C("#181e28"), "radius": 16, "border": Color(gold, 0.18), "bw": 1.0, "top_hi": Color(1, 1, 1, 0.07), "shadow": true, "shadow_a": 0.3},
		"chip": {"fill": C("#232b38"), "fill2": C("#1e2530"), "radius": 12, "top_hi": Color(1, 1, 1, 0.08)},
		"abil_card": {"fill": C("#1b222d"), "radius": 12, "border": Color(C("#9aa3b2"), 0.12), "bw": 1.0},
		"abil_card_prof": {"fill": C("#202733"), "radius": 12, "border": Color(gold, 0.55), "bw": 1.2},
		"round_btn_red": _round_btn(C("#d0604f")), "round_btn_green": _round_btn(C("#5aa3a4")),
		"roll_btn": {"fill": Color(gold, 0.1), "radius": 10, "border": Color(gold, 0.55), "bw": 1.2},
		"nav": {"fill": C("#0f141b"), "top_hi": Color(gold, 0.5)},
		"sheet": {"fill": C("#1e2633"), "fill2": C("#1a212c"), "radius": 20, "border": Color(gold, 0.5), "bw": 1.0, "top_hi": Color(1, 1, 1, 0.1), "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#11161e"), "radius": 10, "border": Color(gold, 0.35), "bw": 1.0},
	}

static func _walnut() -> Dictionary:
	var brass := C("#c89b54")
	return {
		"bg": {"fill": C("#36271c"), "fill2": C("#22180f"), "grain": 2, "noise": 0.28},
		"fh": K.font("Fraunces", 600), "fb": K.font("Fraunces", 500), "fn": K.font("Fraunces", 600, true),
		"text": C("#f2e8d5"), "text2": C("#b3a58e"), "accent": brass, "danger": C("#cf5a4f"), "success": C("#79a882"),
		"ring": {"border": brass, "bw": 2.5},
		"card": {"fill": C("#2c2219"), "fill2": C("#211913"), "radius": 14, "border": Color(brass, 0.6), "bw": 1.2, "grain": 4, "noise": 0.12, "bevel": 4, "bevel_k": 0.2, "shadow": true, "shadow_a": 0.4},
		"chip": {"fill": C("#33281e"), "fill2": C("#271e16"), "radius": 11, "border": Color(brass, 0.45), "bw": 1.0, "bevel": 3, "bevel_k": 0.2},
		"abil_card": {"fill": C("#2c2219"), "fill2": C("#231b14"), "radius": 11, "border": Color(brass, 0.25), "bw": 1.0, "grain": 4, "noise": 0.1},
		"abil_card_prof": {"fill": C("#3a2c1e"), "fill2": C("#2b2117"), "radius": 11, "border": brass, "bw": 1.5, "bevel": 3, "bevel_k": 0.25},
		"round_btn_red": _round_btn(C("#cf5a4f"), 0.16), "round_btn_green": _round_btn(C("#79a882"), 0.16),
		"roll_btn": {"fill": Color(brass, 0.16), "radius": 9, "border": Color(brass, 0.7), "bw": 1.2},
		"nav": {"fill": C("#1d1510"), "fill2": C("#150f0b"), "top_hi": Color(brass, 0.9)},
		"sheet": {"fill": C("#2e2319"), "fill2": C("#221a12"), "radius": 18, "border": brass, "bw": 1.5, "grain": 4, "noise": 0.12, "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#1a130d"), "radius": 9, "border": Color(brass, 0.5), "bw": 1.0},
	}

static func _hearthstone() -> Dictionary:
	var copper := C("#c47d4e")
	var moss := C("#5a8f69")
	return {
		"runes": true,
		"bg": {"fill": C("#2c302e"), "fill2": C("#1a1d1c"), "grain": 3, "noise": 0.45},
		"fh": K.font("Alegreya", 700), "fb": K.font("Alegreya", 600), "fn": K.font("Alegreya", 700, true),
		"text": C("#eae6df"), "text2": C("#a3aaa4"), "accent": copper, "danger": C("#d0604f"), "success": C("#7fbf8f"),
		"ring": {"border": copper, "bw": 3.0},
		"card": {"fill": C("#2b2823"), "fill2": C("#22201c"), "radius": 10, "border": moss, "bw": 2.0, "grain": 3, "noise": 0.15, "shadow": true, "shadow_a": 0.4},
		"chip": {"fill": C("#55595a"), "fill2": C("#3a3e3c"), "radius": 12, "grain": 3, "noise": 0.35, "bevel": 5, "bevel_k": 0.45, "shadow": true, "shadow_a": 0.35},
		"abil_card": {"fill": C("#4e5350"), "fill2": C("#363a38"), "radius": 14, "grain": 3, "noise": 0.35, "bevel": 6, "bevel_k": 0.45},
		"abil_card_prof": {"fill": C("#4e5350"), "fill2": C("#363a38"), "radius": 14, "grain": 3, "noise": 0.35, "bevel": 6, "bevel_k": 0.45, "border": copper, "bw": 2.0},
		"round_btn_red": _round_btn(C("#d0604f"), 0.18), "round_btn_green": _round_btn(C("#7fbf8f"), 0.18),
		"roll_btn": {"fill": C("#262a28"), "radius": 10, "border": Color(copper, 0.75), "bw": 1.2},
		"nav": {"fill": C("#1f2221"), "fill2": C("#171918"), "grain": 3, "noise": 0.3, "top_hi": Color(copper, 0.8)},
		"sheet": {"fill": C("#2f2c27"), "fill2": C("#24221e"), "radius": 16, "border": moss, "bw": 2.0, "grain": 3, "noise": 0.15, "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#1c1e1d"), "radius": 9, "border": Color(copper, 0.55), "bw": 1.0},
	}

static func _journal() -> Dictionary:
	var amber := C("#d48a3b")
	var thread := C("#8a7a5a")
	return {
		"bg": {"fill": C("#1f1b16"), "fill2": C("#131110"), "grain": 4, "noise": 0.2},
		"fh": K.font("Merriweather", 700), "fb": K.font("SourceSans3", 600), "fn": K.font("SourceSans3", 700, true),
		"text": C("#f3ead8"), "text2": C("#ada18e"), "accent": amber, "danger": C("#d4594a"), "success": C("#86c493"),
		"ring": {"border": C("#8a7a5a"), "bw": 3.0},
		"card": {"fill": C("#2c2720"), "fill2": C("#231f19"), "radius": 16, "grain": 4, "noise": 0.2, "stitch": Color(thread, 0.7), "stitch_inset": 6, "shadow": true, "shadow_a": 0.35},
		"chip": {"fill": C("#3a3427"), "fill2": C("#2c271f"), "radius": 12, "grain": 4, "noise": 0.2, "bevel": 3, "bevel_k": 0.25},
		"abil_card": {"fill": C("#3a3427"), "fill2": C("#2b251c"), "radius": 14, "grain": 4, "noise": 0.25, "stitch": Color(thread, 0.55), "stitch_inset": 4, "dash": 6},
		"abil_card_prof": {"fill": C("#40392b"), "fill2": C("#2e281e"), "radius": 14, "grain": 4, "noise": 0.25, "stitch": Color(amber, 0.85), "stitch_inset": 4, "dash": 6},
		"round_btn_red": _round_btn(C("#d4594a"), 0.15), "round_btn_green": _round_btn(C("#86c493"), 0.15),
		"roll_btn": {"fill": Color(amber, 0.18), "radius": 10, "border": Color(amber, 0.55), "bw": 1.0},
		"nav": {"fill": C("#1a1713"), "fill2": C("#131110"), "grain": 4, "noise": 0.15, "top_hi": Color(amber, 0.7)},
		"sheet": {"fill": C("#2e2921"), "fill2": C("#25211a"), "radius": 18, "grain": 4, "noise": 0.2, "stitch": Color(thread, 0.75), "stitch_inset": 7, "shadow": true, "shadow_a": 0.6, "shadow_size": 18},
		"field": {"fill": C("#191612"), "radius": 9, "border": Color(amber, 0.45), "bw": 1.0},
	}

static func _vellum() -> Dictionary:
	var ink := C("#8c5a2b")
	return {
		"bg": {"fill": C("#ebe2d0"), "fill2": C("#ddd1bb"), "grain": 4, "noise": 0.07},
		"fh": K.font("Fraunces", 650), "fb": K.font("SourceSans3", 600), "fn": K.font("SourceSans3", 700, true),
		"text": C("#2a2118"), "text2": C("#6e5f4b"), "accent": ink, "danger": C("#a63a2e"), "success": C("#3f7d58"),
		"ring": {"border": ink, "bw": 2.0}, "mono_fill": C("#f6ead6"),
		"card": {"fill": C("#f8f3e9"), "fill2": C("#f3ecdf"), "radius": 16, "border": C("#d6c3a0"), "bw": 1.0, "shadow": true, "shadow_a": 0.12},
		"chip": {"fill": C("#fbf7ef"), "radius": 12, "border": C("#dccbab"), "bw": 1.0},
		"abil_card": {"fill": C("#f8f3e9"), "radius": 12, "border": C("#dccbab"), "bw": 1.0},
		"abil_card_prof": {"fill": C("#f6ead6"), "radius": 12, "border": ink, "bw": 1.4},
		"round_btn_red": _round_btn(C("#a63a2e"), 0.08), "round_btn_green": _round_btn(C("#3f7d58"), 0.08),
		"roll_btn": {"fill": Color(ink, 0.08), "radius": 10, "border": Color(ink, 0.55), "bw": 1.2},
		"nav": {"fill": C("#f6f0e4"), "top_hi": Color(ink, 0.5)},
		"sheet": {"fill": C("#fbf7ef"), "fill2": C("#f4ecdd"), "radius": 20, "border": C("#cdb894"), "bw": 1.0, "shadow": true, "shadow_a": 0.25, "shadow_size": 18},
		"field": {"fill": C("#ffffff"), "radius": 10, "border": C("#cdb894"), "bw": 1.0},
	}
