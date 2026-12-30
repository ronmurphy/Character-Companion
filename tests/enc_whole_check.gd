# Everything on the DM's map, added up (core/enc_budget.gd whole, ui/enc_whole.gd): the tokens really there and the
# encounters still waiting; not the fallen, nor the players, nor NPCs unless they're Hostile; the card on + Token's
# Encounters tab, and the list it opens.
# godot --headless --path . -s res://tests/enc_whole_check.gd -- OUT_DIR   (CC_TABLE_CFG: a file of its own)
extends SceneTree

const Budget := preload("res://core/enc_budget.gd")
const MapPrep := preload("res://core/map_prep.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control, times := 1) -> void:
	for i in times:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			c.gui_input.emit(ev)

func wait(n := 4) -> void:
	for i in n:
		await process_frame

func words(c: Node) -> String:
	return " | ".join(c.find_children("*", "Label", true, false).map(func(l): return l.text))

func tok(id: String, key: String, enc := "", more := {}) -> Dictionary:
	return {"id": id, "name": id, "art": key, "ed": "2024", "c": 1, "r": 1, "hp": 9, "hp_max": 9}.merged({"enc": enc} if enc != "" else {}).merged(more, true)

func enc(id: String, name: String, who: Array, in_: bool) -> Dictionary:
	return {"id": id, "name": name, "in": in_, "room": "", "box": [1, 1, 4, 4], "who": who.map(func(x): return {"key": x[0], "ed": "2024", "n": x[1]})}

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Image.create(320, 320, false, Image.FORMAT_RGB8).save_png(out.path_join("b.png"))
	# Skeleton 50 XP, wight 700, ogre 450, wolf 50.
	var rec := {"map": out.path_join("b.png"), "grid": {"across": 20, "down": 20}, "roster": [{"key": "skeleton", "ed": "2024"}],
		"npcs": [{"id": "n1", "name": "Bertha", "key": "commoner", "mood": "friendly"}, {"id": "n2", "name": "Aldo", "key": "commoner", "mood": "indifferent"}, {"id": "n3", "name": "Vex", "key": "ogre", "ed": "2024", "mood": "hostile"}],
		"encounters": [enc("en1", "Base", [["skeleton", 3]], true), enc("en2", "Crypt", [["wight", 1], ["skeleton", 2]], false), enc("en3", "Gate", [["wolf", 2]], true), enc("en4", "Empty", [], false)]}
	rec["tokens"] = range(5).map(func(i): return tok("s%d" % i, "skeleton", "en1")) \
		+ [tok("s9", "skeleton", "en1", {"hp": 0}), tok("w1", "wolf", "en3", {"hp": 0}), tok("w2", "wolf", "en3", {"hp": -2}),
		tok("o1", "ogre"), tok("lost", "wolf", "en-gone", {"hide": true}),
		tok("b", "commoner", "", {"npc": "n1"}), tok("a", "commoner", "", {"npc": "n2"}), tok("v", "ogre", "", {"npc": "n3"}),
		tok("me", "wight", "", {"owner": "phone-1"}), tok("fam", "wolf", "", {"of": "me"}), {"id": "p", "name": "Door", "c": 2, "r": 2}]
	# ---- the count ----
	var w := Budget.whole(rec, rec.tokens)
	var row := func(id: String) -> Dictionary:
		for r in w.rows:
			if r.id == id:
				return r
		return {}
	ok("Base: the five there now, not the three planned nor the fallen one", int(row.call("en1").sum.n) == 5 and int(row.call("en1").sum.xp) == 250 and int(row.call("en1").fell) == 1, row.call("en1"))
	ok("Crypt, not brought in: its plan, 800 XP", int(row.call("en2").sum.n) == 3 and int(row.call("en2").sum.xp) == 800 and not row.call("en2").in, row.call("en2"))
	ok("Gate: both down, nothing left", int(row.call("en3").sum.n) == 0 and int(row.call("en3").fell) == 2, row.call("en3"))
	ok("in no encounter: the ogre, the Hostile NPC, and a hidden wolf whose encounter was removed", int(row.call("").sum.n) == 3 and int(row.call("").sum.xp) == 950 and w.rows[-1].id == "", row.call(""))
	ok("all of it: 11 creatures, 2,000 XP, the wight the toughest", int(w.all.n) == 11 and int(w.all.xp) == 2000 and str(w.all.top_key) == "wight", w.all)
	ok("  4 kinds, each once", int(w.all.kinds) == 4, w.all)
	ok("said aside: 3 fallen, the 2 NPCs who aren't Hostile; no player, familiar or plain token", int(w.fell) == 3 and int(w.npcs) == 2, w)
	ok("nothing on the map: no rows, no XP", Budget.whole({}, []).rows == [] and int(Budget.whole({}, []).all.n) == 0)
	ok("counting changed nothing in the map", int(MapPrep.encounter(rec, "en2").who[1].n) == 2 and rec.tokens.size() == 16)
	# ---- what each gets ----
	ok("5,550 XP for six at level 5: 925 each, 12%", Budget.each_line(5550, 6, 5) == "925 XP each for 6 players: 12% of the way from level 5 to 6.", Budget.each_line(5550, 6, 5))
	ok("enough for a level or more: said", Budget.each_line(1200, 4, 1) == "300 XP each for 4 players: enough to go from level 1 to 2." and Budget.each_line(3600, 4, 1).ends_with("from level 1 to 3."), Budget.each_line(3600, 4, 1))
	ok("one player; a hair; level 20", Budget.each_line(150, 1, 1) == "150 XP for 1 player: 50% of the way from level 1 to 2." and Budget.each_line(50, 5, 10).contains("under 1%") and Budget.each_line(500, 5, 20) == "100 XP each for 5 players.", [Budget.each_line(150, 1, 1), Budget.each_line(50, 5, 10), Budget.each_line(500, 5, 20)])

	# ---- the card ----
	Budget.keep({"players": 4, "level": 3}, "last")  # Low 600, Moderate 900, High 1,600
	var mv = MapView.new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	await wait()
	await mv._open_picker()
	await wait()
	var pk: Control = mv._picker
	ok("on the Tokens tab: no card", not (pk.find_child("MapWhole", true, false) as Control).visible)
	tap(pk.find_child("Tab_encounters", true, false))
	await wait()
	var card: Control = pk.find_child("WholeCard", true, false)
	ok("on Encounters: the whole map on top", card != null and card.is_visible_in_tree() and card.get_parent().get_index() < pk.find_child("MapEncounters", true, false).get_index())
	ok("  its XP, how many, each one's part, the toughest and all at once", words(card) == "Whole map: 2,000 XP | 11 creatures › | 500 XP each for 4 players: 27% of the way from level 3 to 4. | Toughest: Wight, CR 3. All at once it would be harder than High.", words(card))
	var chips := {}
	for c in pk.find_child("MapEncounters", true, false).get_children():
		if c.has_meta("id"):
			chips[str(c.get_meta("id"))] = words(c)
	ok("each encounter's own: how many are up, how hard, its XP", chips.en1 == "Base · 5 | brought in, 1 beaten | Low | 250 XP" and chips.en2 == "Crypt · 3 | in a box | Moderate | 800 XP", chips)
	ok("  a beaten one and an empty one: no XP", chips.en3 == "Gate | beaten" and chips.en4 == "Empty · 0 | in a box", chips)
	# ---- the list ----
	tap(card)
	await wait()
	var list: Control = mv.find_child("EncWhole", true, false)
	ok("a tap: the list, a row each", list != null and list.is_visible_in_tree() and list.find_children("Whole_*", "", true, false).size() == 5, words(mv))
	var said := func(n: String) -> String: return words(list.find_child(n, true, false))
	ok("  their words", said.call("Whole_en1") == "Base › | 5 creatures · toughest CR 1/4 · 1 beaten | Low | 250 XP" and said.call("Whole_en2") == "Crypt › | 3 creatures · toughest CR 3 · not brought in yet | Moderate | 800 XP"
		and said.call("Whole_en3") == "Gate › | beaten" and said.call("Whole_en4") == "Empty › | nobody in it yet" and said.call("Whole_none") == "Not in an encounter | 3 creatures · toughest CR 2 | High | 950 XP", words(list))
	var total := func() -> String: return (list.find_child("WholeWords", true, false) as Label).text
	ok("  the total, and what isn't in it", (list.find_child("WholeTotal", true, false) as Label).text == "Whole map: 2,000 XP" and total.call().contains("Not counted: 3 beaten, 2 NPCs not marked Hostile."), total.call())
	tap(list.find_child("Party_level", true, false).find_child("More", true, false), 4)
	await wait()
	ok("four levels up: all at once a Low fight, and each word follows", total.call().begins_with("All at once it would be a Low fight. 500 XP each for 4 players: 4% of the way from level 7 to 8.") and said.call("Whole_en2").contains("Low"), total.call())
	ok("  kept for the next time", Budget.party(null) == {"players": 4, "level": 7, "from": "you"}, Budget.party(null))
	tap(list.find_child("WholeBack", true, false))
	await wait(6)
	ok("‹ Encounters: the tab again, its card for the new party", not is_instance_valid(list) or not list.is_visible_in_tree())
	card = pk.find_child("WholeCard", true, false)
	ok("  ", card != null and card.is_visible_in_tree() and words(card).contains("from level 7 to 8"), words(card) if card != null else null)
	tap(card)
	await wait()
	tap(mv.find_child("EncWhole", true, false).find_child("Whole_en2", true, false))
	await wait()
	ok("a tap on an encounter opens it on the map", mv.area_place != null and is_instance_valid(mv.area_place) and str(mv.area_place.e.id) == "en2")
	mv.area_place._finish()
	await wait()
	# ---- an upright phone: the card stays on the screen, on either tab ----
	mv._close_pop()
	mv.size = Vector2(390, 800)
	await mv._open_picker()
	await wait(6)
	for tb in ["Tab_tokens", "Tab_encounters"]:
		tap(pk.find_child(tb, true, false))
		await wait(6)
		var right: float = pk.get_parent().get_parent().get_global_rect().end.x
		ok("a phone, %s: + Token's card ends on the screen" % tb, pk.is_visible_in_tree() and right > 300 and right <= 390, right)
	mv._close_pop()
	mv.size = Vector2(900, 900)
	# ---- nothing to add up ----
	rec.tokens.clear()
	rec.encounters = [enc("en4", "Empty", [], false)]
	await mv._open_picker()
	await wait()
	ok("nobody on the map or planned: no card", not (pk.find_child("MapWhole", true, false) as Control).visible and pk.find_child("MapEncounters", true, false).visible)
	mv.queue_free()
	await wait()
	# ---- a player's own + Token ----
	var pv = MapView.new().setup({"kind": "", "identity": {"name": "Eri"}, "maps": [rec.merged({"tokens": [tok("s1", "skeleton")]}, true)]}, Themes.get_theme("obsidian"))
	root.add_child(pv)
	pv.size = Vector2(900, 900)
	await wait()
	await pv._open_picker()
	await wait()
	ok("a player never sees it", not (pv._picker.find_child("MapWhole", true, false) as Control).visible)
	pv.queue_free()
	await wait()
	print("enc_whole: %d failed" % failed)
	quit(1 if failed else 0)
