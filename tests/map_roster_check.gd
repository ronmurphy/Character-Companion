# The DM's map roster in + Token (core/map_prep.gd, ui/map_view.gd _roster_star): the star on a
# picture adds the creature to this map's list and takes it off; "This map" opens first when the
# list has someone; each there with its HP and AC; a tap places it; another map has its own list;
# a player's picker has no stars and no "This map"; the list isn't in what the host sends players.
# godot --headless --path . -s res://tests/map_roster_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const MapPrep := preload("res://core/map_prep.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("m.png"))
	img.save_png(out.path_join("m2.png"))
	# The list itself.
	var r0 := {}
	ok("flip adds, flip again takes off", MapPrep.flip(r0, "bandit", "") and MapPrep.in_roster(r0, "bandit", "") and not MapPrep.flip(r0, "bandit", "") and MapPrep.roster(r0).is_empty())
	ok("a 2014 and a 2024 ogre are two entries", MapPrep.flip(r0, "ogre", "2014") and MapPrep.flip(r0, "ogre", "2024") and MapPrep.roster(r0).size() == 2 and not MapPrep.in_roster(r0, "ogre", ""))
	ok("bad entries and doubles dropped", MapPrep.roster({"roster": [{"key": "wolf", "ed": ""}, {"key": "wolf"}, "x", {"ed": "2014"}]}) == [{"key": "wolf", "ed": ""}])

	var rec := {"map": out.path_join("m.png"), "grid": {"across": 20, "down": 20}, "tokens": []}
	var rec2 := {"map": out.path_join("m2.png"), "grid": {"across": 20, "down": 20}, "tokens": []}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec, rec2]}
	var saves := [0]
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): saves[0] += 1
	root.add_child(mv)
	await process_frame
	ok("the first map is open", mv.current() == rec, mv.current().get("map"))
	await mv._open_picker()  # as + Token does: built once, kept, in the map's pop-up
	var pk: Control = mv._picker
	var grid: GridContainer = pk.find_child("MapRoster", true, false)
	var hint: Control = pk.find_child("MapRosterHint", true, false)
	var chip_texts := func() -> Array:
		var row: Control = pk.find_child("KindChips", true, false)
		return row.get_children().filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return (c.find_children("", "Label", true, false)[0] as Label).text)
	ok("an empty list: the picker opens on All, \"This map\" first in the chips", not grid.visible and chip_texts.call().slice(0, 2) == ["This map", "All"], chip_texts.call())
	var cell_of := func(key: String) -> Control:
		for c in pk.find_children("", "VBoxContainer", true, false):
			if c.has_meta("key") and c.get_meta("key") == key and c.get_parent() != grid and c.is_visible_in_tree():
				return c
		return null
	var bandit: Control = cell_of.call("bandit")
	ok("a bandit in the list", bandit != null)
	var star: Control = bandit.find_child("RosterStar", true, false)
	ok("every picture has a star for the DM", star != null and star.mouse_filter == Control.MOUSE_FILTER_STOP)
	tap(star)
	ok("its star puts it on this map's list, saved, not placed", MapPrep.in_roster(rec, "bandit", str(bandit.get_meta("year"))) and saves[0] == 1 and rec.tokens.is_empty(), [rec.get("roster"), saves[0], rec.tokens.size()])
	ok("the other map's list stays empty", MapPrep.roster(rec2).is_empty())
	tap(cell_of.call("wolf").find_child("RosterStar", true, false))
	await process_frame
	ok("the chip counts them", chip_texts.call()[0] == "This map 2", chip_texts.call())
	# Opened again: on the map's list, each with HP and AC.
	mv._close_pop()
	await mv._open_picker()
	var shown: Array = grid.get_children().filter(func(c): return not c.is_queued_for_deletion())
	ok("opened again: This map, the two of them", grid.visible and shown.map(func(c): return c.get_meta("key")) == ["bandit", "wolf"], shown.map(func(c): return c.get_meta("key")))
	var labels: Array = shown[0].find_children("", "Label", true, false).map(func(l): return l.text)
	ok("with its HP and AC", labels.has("HP 11 · AC 12"), labels)
	var sections_hidden: bool = pk.find_children("", "GridContainer", true, false).filter(func(g): return g != grid and g.visible).is_empty()
	ok("the rest of the list hidden", sections_hidden)
	pk.find_children("", "LineEdit", true, false)[0].text_changed.emit("wol")
	var live := func() -> Array: return grid.get_children().filter(func(c): return not c.is_queued_for_deletion())
	ok("the search works on it", live.call().filter(func(c): return c.visible).map(func(c): return c.get_meta("key")) == ["wolf"])
	pk.find_children("", "LineEdit", true, false)[0].text_changed.emit("")
	shown = live.call()
	tap(shown[1])
	ok("a tap places the wolf", rec.tokens.size() == 1 and str(rec.tokens[0].get("art", "")) == "wolf", rec.tokens)
	# The plain token's stat block (a search by its name) looks through everything.
	pk.get_meta("mode").call(true, "goblin")
	ok("a plain token's search: not the map's list", not grid.visible)
	await mv._open_picker()
	shown = grid.get_children().filter(func(c): return not c.is_queued_for_deletion())
	tap(shown[0].find_child("RosterStar", true, false))
	await process_frame
	shown = grid.get_children().filter(func(c): return not c.is_queued_for_deletion())
	ok("its star on the map's list takes it off", shown.map(func(c): return c.get_meta("key")) == ["wolf"] and not MapPrep.in_roster(rec, "bandit", ""), shown.map(func(c): return c.get_meta("key")))
	tap(shown[0].find_child("RosterStar", true, false))
	await process_frame
	ok("the last one off: the hint shows", hint.visible and grid.get_children().filter(func(c): return not c.is_queued_for_deletion()).is_empty())
	# Antigravity's review (2026-12-13): both years of one creature, a search kept with its capital,
	# the CR chip, and a search from All kept on All.
	MapPrep.flip(rec, "ogre", "2014")
	MapPrep.flip(rec, "ogre", "2024")
	MapPrep.flip(rec, "wolf", "")
	mv._close_pop()
	await mv._open_picker()
	var on_list := func(key: String) -> Array: return live.call().filter(func(c): return c.get_meta("key") == key)
	var ogres: Array = on_list.call("ogre")
	ok("both years of the ogre on This map: each shows its year", ogres.size() == 2 and ogres.all(func(c): return c.get_meta("tag").visible) and not on_list.call("wolf")[0].get_meta("tag").visible)
	var find: LineEdit = pk.find_children("", "LineEdit", true, false)[0]
	find.text = "Wol"  # as a year's swap opens it again with the search typed
	pk.get_meta("mode").call(false, "Wol")
	ok("a search with a capital, the picker opened again: still finds the wolf", grid.visible and live.call().filter(func(c): return c.visible).map(func(c): return c.get_meta("key")) == ["wolf"], live.call().filter(func(c): return c.visible).map(func(c): return c.get_meta("key")))
	find.text = ""
	find.text_changed.emit("")
	var tap_text := func(text: String) -> void:
		for l in pk.find_children("", "Label", true, false):
			if l.text == text and not l.is_queued_for_deletion() and l.is_visible_in_tree():
				var n: Node = l
				while n != null and not (n is PanelContainer):
					n = n.get_parent()
				tap(n)
				return
	tap_text.call("CR")
	tap_text.call("1 – 4")
	await process_frame
	ok("CR 1 – 4 on This map: the ogres (CR 2), not the wolf", live.call().filter(func(c): return c.visible).map(func(c): return c.get_meta("key")) == ["ogre", "ogre"], live.call().filter(func(c): return c.visible).map(func(c): return c.get_meta("key")))
	tap_text.call("CR")
	tap_text.call("Any")
	await process_frame
	tap(pk.find_child("KindChips", true, false).get_children().filter(func(c): return not c.is_queued_for_deletion())[1])  # All
	await process_frame
	find.text = "Goblin"
	pk.get_meta("mode").call(false, "Goblin")
	await process_frame
	ok("a search on All, the picker opened again: still on All, the goblin found", not grid.visible and cell_of.call("goblin") != null)
	mv._close_pop()
	mv.free()  # its kept picker with it
	# A player's own map: no stars, no "This map".
	var me := {"identity": {"name": "Eri"}, "maps": [{"map": out.path_join("m.png"), "grid": {"across": 20, "down": 20}, "tokens": []}]}
	var pv = MapView.new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(pv)
	await process_frame
	var pp: Control = pv._build_picker()
	pv.add_child(pp)
	pp.get_meta("mode").call(false, "")
	pp.get_meta("redo").call()
	await process_frame
	ok("a player's picker: no stars", pp.find_children("RosterStar", "", true, false).is_empty())
	var texts: Array = pp.find_children("", "Label", true, false).map(func(l): return l.text)
	ok("a player's picker: no This map", not texts.any(func(x): return str(x).begins_with("This map")))
	pp.free()
	pv.free()
	# What the table's players get of a map: never its roster (the messages themselves:
	# tests/encounter_check.gd).
	var wire: Dictionary = load("res://core/map_photo.gd").table_record({"map": "m.png", "roster": [{"key": "wolf", "ed": ""}], "tokens": []})
	ok("the table's players never get the roster", not wire.has("roster") and wire.has("tokens"), wire.keys())
	quit(failed)
