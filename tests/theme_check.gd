# A character's theme, changed in the sheet's art menu, reaches everything else on screen: the turn
# order (ui/turn_ui.gd) and the table's messages (ui/table_banner.gd) (the user, 2026-12-08: "the
# char sheet chosen theme did not carry over to new visual elements"). And every text box made
# with K.field takes the theme's own field style.
#   godot --headless --path app -s res://tests/theme_check.gd
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
var fails := 0

func eq(what: String, cond: bool, got = "") -> void:
	print(("ok   " if cond else "FAIL ") + what + ("" if cond else "  " + str(got)))
	if not cond:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://core/import_ddb.gd").convert(JSON.parse_string(FileAccess.get_file_as_string("../samples/ddb-100000001.json")))))
	ch["display"] = {"theme": "obsidian"}
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(ch, "obsidian")
	var bn = load("res://ui/table_banner.gd").new()
	root.add_child(bn)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	for k in 3:
		await process_frame
	var holder := Control.new()
	root.add_child(holder)
	sh._set_theme("vellum", holder)
	await process_frame
	eq("the sheet is Vellum", sh.t.get("id") == "vellum", sh.t.get("id"))
	eq("the turn order follows", tu.t.get("id") == "vellum", tu.t.get("id"))
	eq("the table's messages follow", bn.theme_id == "vellum", bn.theme_id)
	var t := Themes.get_theme("vellum")
	var le := K.field(LineEdit.new(), t)
	var sb: StyleBoxFlat = le.get_theme_stylebox("normal")
	eq("a text box takes the theme's field fill", sb.bg_color.is_equal_approx(t.field.fill), sb.bg_color)
	eq("and its text colour", le.get_theme_color("font_color").is_equal_approx(t.text))
	le.free()
	# The DM's own themes: whole themes (every key the screens read), not offered for characters,
	# and the DM screen keeps its pick in the profile.
	var keys: Array = Themes.get_theme("obsidian").keys()
	for id in ["crimson_ledger", "cartographers_slate", "archivists_vellum"]:
		var th := Themes.get_theme(id)
		eq("%s: a whole theme" % id, th.get("id") == id and keys.all(func(k): return th.has(k) or k in ["stars"]), keys.filter(func(k): return not th.has(k)))
		eq("%s: not in the characters' list" % id, not (id in Themes.IDS) and id in Themes.DM_IDS)
	# The players' newer themes (2026-12-08): whole themes, offered for characters, each with its drawing.
	for id in ["amethyst", "lilac", "dragonscale", "arcanist", "inkmaps"]:
		var th := Themes.get_theme(id)
		eq("%s: a whole theme, in the characters' list" % id, th.get("id") == id and id in Themes.IDS and keys.all(func(k): return th.has(k) or k in ["stars"]), keys.filter(func(k): return not th.has(k)))
	eq("each new theme draws its own art", Themes.get_theme("amethyst").get("facets", false) and Themes.get_theme("dragonscale").get("scales", false)
		and Themes.get_theme("arcanist").get("sigil", false) and Themes.get_theme("inkmaps").get("inkmap", false))
	var DmHome = load("res://ui/dm_home.gd")
	eq("the DM screen reads its theme from the profile", DmHome.dm_theme({"display": {"theme": "cartographers_slate"}}) == "cartographers_slate")
	eq("a character's theme isn't a DM one: Obsidian", DmHome.dm_theme({"display": {"theme": "walnut"}}) == "obsidian")
	print("%d failed" % fails)
	quit(1 if fails else 0)
