# The DM's NPC lists (core/map_prep.gd, ui/npc_page.gd, ui/dm_card.gd npc_box; my pick A of
# mockups/shots/app/npc-list-options.jpg, the user's yes 2026-12-15: "the tokens needs to be able to
# be on the map for all to see"): a list per map, each NPC a name, a line, a free-rules stat block,
# a mood, what the players call them and the DM's notes; Put on the map makes a token everyone sees,
# named as the players know them; the rest only on the DM's card.
# godot --headless --path . -s res://tests/npc_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const MapPrep := preload("res://core/map_prep.gd")
const NpcPage := preload("res://ui/npc_page.gd")
const DmRail := preload("res://ui/dm_rail.gd")
const MPh := preload("res://core/map_photo.gd")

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

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _said(n: Node, text: String) -> bool:
	return n != null and n.find_children("*", "Label", true, false).any(func(l): return str(l.text) == text)

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]

	# ---- 1. the list, kept tidy ----
	var rec := {"map": "x.png", "grid": {"across": 20, "down": 20}, "tokens": [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}]}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := MapPrep.new_npc(rec, "2014", rng)
	ok("1. a new one: a name from the app's list, a Commoner, Indifferent", str(n.name) != "" and n.key == "commoner" and n.mood == "indifferent" and n.ed == "2014", n)
	n.name = "Mara"
	n.who = "Innkeeper, the Rusty Flagon"
	n.mood = "grumpy"
	n.notes = "Knows where the bandits hide."
	MapPrep.put_npc(rec, n)
	var kept := MapPrep.npc(rec, str(n.id))
	ok("1. kept with the map; a mood that isn't one of the three: Indifferent", kept.name == "Mara" and kept.who.begins_with("Innkeeper") and kept.mood == "indifferent", kept)
	ok("1. the players call them by their name, else what the DM typed", MapPrep.shown_name(kept) == "Mara" and MapPrep.shown_name({"name": "Mara", "shown": "The innkeeper"}) == "The innkeeper")
	var names := {}
	for i in 30:
		names[MapPrep.npc_name(rec)] = true
	ok("1. A name: never one the map has already (Mara, Eri)", not names.has("Mara") and not names.has("Eri") and not names.has(""), names.keys())
	rec["npcs"].append({"id": str(n.id), "name": "Twin"})
	rec["npcs"].append({"name": "No id"})
	ok("1. one of each id, none without one", MapPrep.npcs(rec).size() == 1, MapPrep.npcs(rec))
	ok("1. never sent: the players' copy of the map has no NPC list", not MPh.table_record(rec).has("npcs") and rec.has("npcs"))
	var copy: Dictionary = rec.duplicate(true)
	MapPrep.drop_npc(copy, str(n.id))
	ok("1. deleted", MapPrep.npcs(copy).is_empty())
	var people := NpcPage.blocks("2014").map(func(b): return b.key)
	ok("1. the stat blocks to pick from: the free rules' people (Commoner, Noble, Spy), no wolves", "commoner" in people and "noble" in people and "spy" in people and not ("wolf" in people), people.size())
	ok("1. …2024's too (Priest Acolyte, Tough)", "priest-acolyte" in NpcPage.blocks("2024").map(func(b): return b.key) and "tough" in NpcPage.blocks("2024").map(func(b): return b.key))

	# ---- 2. the page: the DM on a laptop, hosting with Eri ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("n.png"))
	rec["map"] = out.path_join("n.png")
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "n.png"
	net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"}}
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1200, 800)
	await _frames(4)
	DmRail.set_mode("prep")
	mv._rebuild_bar()
	await _frames()
	var rail: Control = null
	for c in mv.get_children():
		if c.has_meta("cc_rail") and not c.is_queued_for_deletion():
			rail = c
	var nc: Control = rail.find_child("NpcChip", true, false) if rail != null else null
	ok("2. Prep's rail: NPCs, after Loot", nc != null and rail.find_child("LootChip", true, false) != null and DmRail.order("NPCs", "prep") == DmRail.order("Loot", "prep") + 1)
	ok("2. Play: in •••", DmRail.place("NPCs", "play") == "more" and DmRail.place("NPCs", "fight") == "more")
	if nc != null:
		tap(nc)
	await _frames()
	var page: Node = mv.get_node_or_null("NpcPage")
	var card: Control = page.find_child("NpcCard", true, false) if page != null else null
	ok("2. a tap: the NPC page, beside the rail", card != null and card.position.x >= mv.rail_rect().end.x, [card.position if card else null, mv.rail_rect()])
	ok("2. …on Mara: her row lit, her card with two columns", page != null and page.find_child("NpcRow_" + str(n.id), true, false) != null and page.find_child("NpcName", true, false).text == "Mara"
		and page.find_child("NpcList", true, false).get_parent() is HBoxContainer)
	# Typed in the boxes: saved when the box is left.
	var shown: LineEdit = page.find_child("NpcShown", true, false)
	shown.text = "The innkeeper"
	shown.text_submitted.emit(shown.text)
	var notes: TextEdit = page.find_child("NpcNotes", true, false)
	notes.text = "Knows where the bandits hide. Tells for 10 gp."
	notes.focus_exited.emit()
	await _frames()
	ok("2. what the players see and the notes, saved", MapPrep.npc(rec, str(n.id)).shown == "The innkeeper" and MapPrep.npc(rec, str(n.id)).notes.ends_with("10 gp."), MapPrep.npc(rec, str(n.id)))
	page = mv.get_node_or_null("NpcPage")
	tap(page.find_child("NpcMood_friendly", true, false))
	await _frames()
	ok("2. Friendly: saved", MapPrep.npc(rec, str(n.id)).mood == "friendly")
	page = mv.get_node_or_null("NpcPage")
	tap(page.find_child("NpcBlock", true, false))
	await _frames()
	page = mv.get_node_or_null("NpcPage")
	var noble: Control = page.find_child("NpcBlock_noble", true, false)
	ok("2. the stat block's chip: the people to pick from", noble != null and page.find_child("NpcBlock_commoner", true, false) != null)
	var find: LineEdit = page.find_child("NpcBlockFind", true, false)
	find.text = "red drag"
	find.text_changed.emit(find.text)
	await _frames()
	ok("2. any creature, typed: Red Dragon Wyrmling among them", page.find_child("NpcBlock_red-dragon-wyrmling", true, false) != null and page.find_child("NpcBlock_commoner", true, false) == null)
	find.text = "zzz"
	find.text_changed.emit(find.text)
	await _frames()
	ok("2. …none by that name: said so", _said(page, "No creature by that name in the 2014 rules."))
	find.text = ""
	find.text_changed.emit(find.text)
	await _frames()
	noble = page.find_child("NpcBlock_noble", true, false)
	ok("2. …emptied: the people again", noble != null and not noble.is_queued_for_deletion())
	if noble != null:
		tap(noble)
	await _frames()
	page = mv.get_node_or_null("NpcPage")
	ok("2. Noble picked; the list shut again", MapPrep.npc(rec, str(n.id)).key == "noble" and page.find_child("NpcBlocks", true, false) == null)
	# Put on the map: a token everyone sees, named as the players know her.
	var toks_before: int = rec.tokens.size()
	tap(page.find_child("NpcPut", true, false))
	await _frames()
	var at := MapPrep.npc_token(rec, str(n.id))
	var tk: Dictionary = rec.tokens[at] if at >= 0 else {}
	ok("2. Put on the map: her token, the Noble's, named The innkeeper", rec.tokens.size() == toks_before + 1 and at >= 0 and tk.get("art") == "noble" and tk.get("name") == "The innkeeper", tk)
	ok("2. …its card not opened over the page", mv._sel < 0 and mv.get_node_or_null("NpcPage") != null)
	ok("2. …beside the page, not under it", at >= 0 and mv._square_center(Vector2i(int(tk.c), int(tk.r))).x > card.position.x + card.size.x, [tk.get("c"), card.size])
	var sent: Dictionary = MPh.table_record(rec)
	ok("2. …on the players' map too (her name as they know it), her list not", sent.tokens.any(func(x): return x.get("name") == "The innkeeper" and x.get("art") == "noble") and not sent.has("npcs"))
	page = mv.get_node_or_null("NpcPage")
	ok("2. the page says she's on the map: Off the map instead", page.find_child("NpcPut", true, false) == null and page.find_child("NpcOff", true, false) != null)
	# The DM's card for her token.
	mv._sel = at
	mv._show_token_bar()
	await _frames()
	var box: Control = mv.find_child("NpcBox", true, false)
	ok("2. her token's card: Mara, Friendly, the line and the notes", box != null and _said(box, "Mara") and _said(box, "Friendly") and _said(box, "Innkeeper, the Rusty Flagon")
		and _said(box, "Knows where the bandits hide. Tells for 10 gp."), mv.find_children("NpcBox", "", true, false).size())
	ok("2. …no die for a new name for her (her name is the DM's)", mv.find_child("NameDie", true, false) == null and mv.find_child("NewName", true, false) == null)
	var tell: Control = box.find_child("NpcTell", true, false) if box != null else null
	ok("2. Tell them: Mara", tell != null)
	if tell != null:
		tap(tell)
	await _frames()
	at = MapPrep.npc_token(rec, str(n.id))
	ok("2. …the token says Mara now, for everyone", at >= 0 and rec.tokens[at].name == "Mara" and MapPrep.npc(rec, str(n.id)).shown == "", rec.tokens[at] if at >= 0 else null)
	box = mv.find_child("NpcBox", true, false)
	if box != null:
		tap(box.find_child("NpcCardMood", true, false))
	await _frames()
	ok("2. the card's mood: a tap, the next (Indifferent)", MapPrep.npc(rec, str(n.id)).mood == "indifferent")
	# A name typed in the list renames the token, when it still has the name the players knew.
	page = mv.get_node_or_null("NpcPage")
	var nm: LineEdit = page.find_child("NpcName", true, false) if page != null else null
	if nm != null:
		nm.text = "Marabel"
		nm.text_submitted.emit(nm.text)
	await _frames()
	at = MapPrep.npc_token(rec, str(n.id))
	ok("2. renamed Marabel: the list and her token", MapPrep.npc(rec, str(n.id)).name == "Marabel" and at >= 0 and rec.tokens[at].name == "Marabel")
	page = mv.get_node_or_null("NpcPage")
	ok("2. …her row says it at once", page != null and _said(page.find_child("NpcRow_" + str(n.id), true, false), "Marabel"))
	# + An NPC, then Delete with its Undo.
	tap(page.find_child("NpcNew", true, false))
	await _frames()
	ok("2. + An NPC: a second, picked", MapPrep.npcs(rec).size() == 2 and str(mv.get_node("NpcPage").get_meta("sel")) == str(MapPrep.npcs(rec)[1].id))
	page = mv.get_node_or_null("NpcPage")
	tap(page.find_child("NpcDelete", true, false))
	await _frames()
	ok("2. Delete: gone, with an Undo", MapPrep.npcs(rec).size() == 1 and mv._note_node != null)
	# Off the map: the token goes, she stays on the list.
	page = mv.get_node_or_null("NpcPage")
	var off: Control = page.find_child("NpcOff", true, false)
	if off != null:
		tap(off)
	await _frames()
	ok("2. Off the map: her token gone, she stays on the list", MapPrep.npc_token(rec, str(n.id)) < 0 and MapPrep.npcs(rec).size() == 1)
	# Delete while the notes are being typed: what's typed counts, so Undo brings it back too.
	page = mv.get_node_or_null("NpcPage")
	var notes2: TextEdit = page.find_child("NpcNotes", true, false)
	notes2.text = "Typed, then deleted at once."
	tap(page.find_child("NpcDelete", true, false))
	await _frames()
	ok("2. Delete while typing: gone", MapPrep.npcs(rec).is_empty())
	var und: Node = mv.find_child("NoteUndo", true, false)
	if und != null:
		tap(und)
	await _frames()
	ok("2. …Undo: back, with the notes typed before Delete", MapPrep.npcs(rec).size() == 1 and MapPrep.npcs(rec)[0].notes == "Typed, then deleted at once.", MapPrep.npcs(rec))
	# The DM at someone else's table: the host keeps the token's NPC (the review, 2026-12-15).
	var guest_tok := {"id": "g1", "name": "Wren", "art": "spy", "ed": "2014", "npc": "np9", "c": 2, "r": 2}
	net._dm_tokens([guest_tok], [])
	var on_host: Array = rec.tokens.filter(func(x): return str(x.get("id", "")) == "g1")
	ok("2. a guest DM's NPC token on the host: its NPC kept, so it comes back with it", on_host.size() == 1 and str(on_host[0].get("npc", "")) == "np9", on_host)
	rec.tokens = rec.tokens.filter(func(x): return str(x.get("id", "")) != "g1")
	# A player who can't act (Stunned): the sheet's buttons stop too (core/table_net.gd act_block).
	var ch_was = net.ch
	net.dm = "devE"  # someone else is the DM: this device is a player
	net.ch = {"id": "p1", "state": {"conditions": [{"name": "Stunned", "level": null}]}}
	ok("2. a Stunned player: no attack, no spell, no reaction; moving isn't for act_block to stop", net.act_block("attack").begins_with("Stunned:") and net.act_block("cast").begins_with("Stunned:")
		and net.act_block("reaction").begins_with("Stunned:") and net.act_block("move") == "", [net.act_block("attack"), net.act_block("move")])
	net.ch = ch_was
	net.dm = ""
	# One page at a time: Loot shuts the NPCs.
	load("res://ui/loot_page.gd").toggle(mv)
	await _frames()
	ok("2. Loot opened: the NPC page shuts", mv.get_node_or_null("NpcPage") == null and mv.get_node_or_null("LootPage") != null)
	load("res://ui/loot_page.gd").toggle(mv)
	NpcPage.toggle(mv)
	await _frames()
	page = mv.get_node_or_null("NpcPage")
	ok("2. …and the other way", page != null and mv.get_node_or_null("LootPage") == null)
	# A narrow window: one column.
	mv.size = Vector2(480, 800)
	await _frames(4)
	page = mv.get_node_or_null("NpcPage")
	ok("2. narrow: the list above her card", page != null and page.find_child("NpcList", true, false) != null and page.find_child("NpcList", true, false).get_parent() is VBoxContainer)
	# Not the DM any more: it shuts.
	net.role = ""
	dm["kind"] = "player"
	NpcPage.follow(mv)
	await _frames()
	ok("2. not the DM: the page shuts", mv.get_node_or_null("NpcPage") == null)

	mv.queue_free()
	await _frames()
	print("npc: %d failed" % failed)
	quit(1 if failed else 0)
