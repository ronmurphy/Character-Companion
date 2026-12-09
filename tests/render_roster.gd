# Design options for the character list and "Add a character", as pictures for the user to
# pick from. Renders mockups/shots/app/roster-*.png at 2x. Needs a window:
#   godot --path app -s res://tests/render_roster.gd
# Only Tamsin is real; the other three characters are made up to fill the list.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")

const W := 412
const H := 915
const CHARS := [
	{"name": "Tamsin Vale", "sub": "Eladrin · Warlock 4", "theme": "obsidian", "hp": [18, 31], "ac": 17, "when": "tonight"},
	{"name": "Thrain Ironvein", "sub": "Dwarf · Fighter 5", "theme": "hearthstone", "hp": [44, 44], "ac": 18, "when": "last week"},
	{"name": "Mira Thistledown", "sub": "Halfling · Rogue 3", "theme": "journal", "hp": [15, 21], "ac": 14, "when": "2 weeks ago"},
	{"name": "Oren Vale", "sub": "Human · Cleric 2", "theme": "walnut", "hp": [17, 17], "ac": 16, "when": "in October"},
]

var t: Dictionary

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	t = Themes.get_theme("obsidian")
	var out_dir := ProjectSettings.globalize_path("res://").path_join("../mockups/shots/app/")
	DirAccess.make_dir_recursive_absolute(out_dir)
	for opt in ["roster-a-cards", "roster-b-continue", "roster-c-tiles", "roster-d-add-sheet"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(int(W * K.S), int(H * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var scr := Control.new()
		scr.size = Vector2(vp.size)
		vp.add_child(scr)
		scr.add_child(K.background(t))
		var m := MarginContainer.new()
		K.full(m)
		for side in ["left", "right"]:
			m.add_theme_constant_override("margin_" + side, int(16 * K.S))
		m.add_theme_constant_override("margin_top", int(30 * K.S))
		m.add_theme_constant_override("margin_bottom", int(18 * K.S))
		scr.add_child(m)
		var v := K.VB(12)
		m.add_child(v)
		match opt:
			"roster-a-cards": _cards(v)
			"roster-b-continue": _continue(v)
			"roster-c-tiles": _tiles(v)
			"roster-d-add-sheet":
				_cards(v)
				_add_sheet(scr)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out_dir + opt + ".png")
		print("saved ", opt)
		vp.queue_free()
		await process_frame
	quit()

func _title(v: VBoxContainer, text: String) -> void:
	v.add_child(K.HB(10, [K.expand(K.L(text, t.fh, 26, t.text)), K.center_v(K.L("Settings", t.fb, 14, t.text2))]))

func _add_button(label := "Add a character") -> Control:
	var p := {"fill": Color(t.accent, 0.06), "radius": 16, "stitch": Color(t.accent, 0.7), "stitch_inset": 1.5, "dash": 9}
	var hb := K.HB(10, [K.center_v(K.icon("plus", t.accent, 18)), K.L(label, t.fb, 16, t.accent)])
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	return K.P(p, hb, [0, 16, 0, 16])

func _hp_text(c: Dictionary, th: Dictionary) -> Control:
	return K.HB(4, [K.icon("heart", th.danger, 13), K.L("%d/%d" % c.hp, th.fn, 14, th.text), K.gap(0, 6), K.icon("shield", th.accent, 13), K.L(str(c.ac), th.fn, 14, th.text)])

# A: every character a card in its own art theme.
func _cards(v: VBoxContainer) -> void:
	_title(v, "Your characters")
	for c in CHARS:
		var th := Themes.get_theme(c.theme)
		var info := K.VB(2, [K.L(c.name, th.fh, 19, th.text), K.L(c.sub, th.fb, 13, th.text2), _hp_text(c, th)])
		v.add_child(K.P(th.card, K.HB(14, [K.center_v(K.monogram(c.name, 56, th)), K.expand(info), K.center_v(K.icon("chevron", th.accent, 16))]), [14, 12, 12, 12]))
	v.add_child(_add_button())

# B: the last-played character up front, the others smaller.
func _continue(v: VBoxContainer) -> void:
	_title(v, "Game night")
	var c: Dictionary = CHARS[0]
	var th := Themes.get_theme(c.theme)
	var hero := K.VB(10)
	hero.add_child(K.L("CONTINUE · played " + c.when, th.fb, 11, th.text2))
	hero.add_child(K.HB(14, [K.monogram(c.name, 72, th), K.center_v(K.VB(2, [K.L(c.name, th.fh, 24, th.text), K.L(c.sub + " · The Celestial", th.fb, 14, th.text2)]))]))
	hero.add_child(K.HB(10, [K.L("HP 18 / 31", th.fn, 15, th.text), K.center_v(K.bar(18.0 / 31.0, Color(th.text2, 0.2), th.danger, 7))]))
	var chips := K.HB(6)
	for x in [["AC", "17"], ["PACT", "0/2"], ["HEAL", "4/5"], ["FEY STEP", "1/1"]]:
		chips.add_child(K.expand(K.P(th.chip, K.VB(0, [K.L(x[0], th.fb, 10, th.text2, HORIZONTAL_ALIGNMENT_CENTER), K.L(x[1], th.fn, 18, th.text, HORIZONTAL_ALIGNMENT_CENTER)]), [2, 6, 2, 6])))
	hero.add_child(chips)
	var open := K.P({"fill": th.accent, "fill2": Color(th.accent.darkened(0.12)), "radius": 12, "top_hi": Color(1, 1, 1, 0.2)}, K.L("Open sheet", th.fb, 17, th.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	hero.add_child(open)
	v.add_child(K.P(th.card, hero, [16, 14, 16, 16]))
	v.add_child(K.gap(4))
	v.add_child(K.L("OTHER CHARACTERS", t.fb, 11, t.text2))
	for i in range(1, CHARS.size()):
		var o: Dictionary = CHARS[i]
		var oth := Themes.get_theme(o.theme)
		var row := K.HB(12, [K.monogram(o.name, 40, oth), K.expand(K.VB(0, [K.L(o.name, oth.fh, 16, oth.text), K.L(o.sub + " · " + o.when, oth.fb, 12, oth.text2)])), K.center_v(_hp_text(o, oth))])
		v.add_child(K.P(oth.card, row, [12, 8, 12, 8]))
	v.add_child(_add_button())

# C: a grid of tall tiles, each in its theme, like a shelf of character books.
func _tiles(v: VBoxContainer) -> void:
	_title(v, "Your characters")
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", int(12 * K.S))
	g.add_theme_constant_override("v_separation", int(12 * K.S))
	for c in CHARS:
		var th := Themes.get_theme(c.theme)
		var p: Dictionary = th.card.duplicate()
		p["fill"] = th.bg.fill
		p["fill2"] = th.bg.fill2
		p["grain"] = th.bg.get("grain", 0)
		p["noise"] = th.bg.get("noise", 0.0)
		p["border"] = Color(th.accent, 0.6)
		p["bw"] = 1.5
		var col := K.VB(6, [K.gap(4), K.center(K.monogram(c.name, 84, th)), K.gap(2), K.L(c.name, th.fh, 17, th.text, HORIZONTAL_ALIGNMENT_CENTER),
			K.L(c.sub, th.fb, 12, th.text2, HORIZONTAL_ALIGNMENT_CENTER), K.center(_hp_text(c, th)), K.gap(2)])
		g.add_child(K.expand(K.P(p, col, [8, 14, 8, 14])))
	var add := _add_button("Add")
	add.size_flags_vertical = Control.SIZE_FILL
	g.add_child(add)
	v.add_child(g)

# The "Add a character" sheet (the same for every option).
func _add_sheet(scr: Control) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	K.full(dim)
	scr.add_child(dim)
	var v := K.VB(12)
	v.add_child(K.L("Add a character", t.fh, 22, t.text))
	v.add_child(K.L("FROM D&D BEYOND", t.fb, 11, t.text2))
	var field := K.P(t.field, K.L("dndbeyond.com/characters/100000001", t.fb, 15, t.text), [12, 12, 12, 12])
	v.add_child(field)
	v.add_child(K.L("The character must be public: on D&D Beyond, Edit → Home → Character Privacy → Public.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var imp := K.HB(8, [K.center_v(K.icon("link", t.bg.fill2, 16)), K.L("Import", t.fb, 17, t.bg.fill2)])
	imp.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(K.P({"fill": t.accent, "fill2": Color(t.accent.darkened(0.12)), "radius": 12, "top_hi": Color(1, 1, 1, 0.2)}, imp, [0, 12, 0, 12]))
	v.add_child(K.gap(2))
	v.add_child(K.line(Color(t.accent, 0.3)))
	v.add_child(K.L("OR", t.fb, 11, t.text2))
	for x in [["file", "Open a file", "a .dndv.json or a D&D Beyond .json you saved"], ["star", "Try the sample", "Tamsin Vale, Warlock 4"]]:
		var row := K.HB(12, [K.center_v(K.icon(x[0], t.accent, 18)), K.expand(K.VB(0, [K.L(x[1], t.fb, 16, t.text), K.L(x[2], t.fb, 12, t.text2)])), K.center_v(K.icon("chevron", t.text2, 14))])
		v.add_child(K.P(t.chip, row, [12, 10, 12, 10]))
	var card := K.P(t.sheet, v, [20, 18, 20, 22])
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		holder.add_theme_constant_override("margin_" + side, int(8 * K.S))
	holder.add_child(card)
	scr.add_child(holder)
