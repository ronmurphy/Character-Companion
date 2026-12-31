# The DM's loot tables (core/map_prep.gd, ui/loot_page.gd; my pick B of
# mockups/shots/app/loot-table-options.jpg, from the user's idea as a DM, 2026-12-13): a table per
# map, rows with how many and a chance; an encounter names one, and its creatures beaten roll it
# into the fight's loot claim; Roll it now gives it out at the table; the Rewards roll one in.
# godot --headless --path . -s res://tests/loot_table_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const MapPrep := preload("res://core/map_prep.gd")
const LootPage := preload("res://ui/loot_page.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Loot := preload("res://core/loot.gd")
const DmRail := preload("res://ui/dm_rail.gd")
const EncPlace := preload("res://ui/enc_place.gd")
const MPh := preload("res://core/map_photo.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if n != null else []

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _rng(seed_: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	return r

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _said(n: Node, text: String) -> bool:
	return n != null and n.find_children("*", "Label", true, false).any(func(l): return str(l.text) == text)

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]

	# ---- 1. the rows, typed in a line ----
	var rows := MapPrep.parse_rows("2d6 gp, Potion of Healing, 1d4 Arrows, 3 x Torch, 1d4+1 SP, , 0 Rope")
	ok("1. typed: 2d6 gp, a potion, 1d4 arrows, 3 torches, 1d4+1 sp (the empty one left out)", rows.size() == 6 and rows[0] == {"what": "gp", "n": "2d6", "chance": 100}
		and rows[1] == {"what": "Potion of Healing", "n": "1", "chance": 100} and rows[2].n == "1d4" and rows[2].what == "Arrows"
		and rows[3].n == "3" and rows[3].what == "Torch" and rows[4] == {"what": "sp", "n": "1d4+1", "chance": 100}, rows)
	ok("1. …shown as 2d6 gp, Potion of Healing, 1d4 × Arrows", MapPrep.row_text(rows[0]) == "2d6 gp" and MapPrep.row_text(rows[1]) == "Potion of Healing" and MapPrep.row_text(rows[2]) == "1d4 × Arrows")
	var big := MapPrep.parse_rows("1000 gp, 10gp, 2d6gp, 250 sp.")
	ok("1. 1000 gp is 1000 (not 1); 10gp and 2d6gp without a space are coins (Antigravity, batch 6)", big.size() == 4 and big[0] == {"what": "gp", "n": "1000", "chance": 100}
		and big[1] == {"what": "gp", "n": "10", "chance": 100} and big[2] == {"what": "gp", "n": "2d6", "chance": 100} and big[3] == {"what": "sp", "n": "250", "chance": 100}, big)
	var typed := MapPrep.parse_rows("long sword, short sword, long bow, 2 potions of healing, acid, 1d4 arrows, plate armour, a goblin's ear")
	ok("1. typed the way a DM types: the app's own names (the user, 2026-12-14: long sword had no picture)", typed.map(func(x): return x.what) ==
		["Longsword", "Shortsword", "Longbow", "Potion of Healing", "Acid (vial)", "arrows", "Plate Armor", "a goblin's ear"] and typed[3].n == "2" and typed[5].n == "1d4",
		typed.map(func(x): return [x.n, x.what]))
	ok("1. …so each comes with its picture", ["Longsword", "Shortsword", "Longbow"].all(func(n): return Loot.art_of(n) != ""))
	var old_row := MapPrep.roll_loot({"rows": [{"what": "long sword", "n": "1", "chance": 100}]}, _rng(3))
	ok("1. a row typed before (long sword) is rolled as Longsword, so it comes with its stats", old_row.items == [{"what": "Longsword", "qty": 1}], old_row)
	ok("1. how many that isn't a number or dice: 1", MapPrep._n_text("lots") == "1" and MapPrep._n_text("0d6") == "1" and MapPrep._n_text("2D8") == "2d8")
	var rng := _rng(5)
	var lo := 99
	var hi := 0
	for i in 400:
		var q := MapPrep.roll_n("2d6", rng)
		lo = mini(lo, q)
		hi = maxi(hi, q)
	ok("1. 2d6 rolls 2 to 12", lo == 2 and hi == 12, [lo, hi])
	var lo2 := 99
	var hi2 := 0
	for i in 400:
		var q := MapPrep.roll_n("1d4+1", rng)
		lo2 = mini(lo2, q)
		hi2 = maxi(hi2, q)
	ok("1. 1d4+1 rolls 2 to 5; 3 is 3", lo2 == 2 and hi2 == 5 and MapPrep.roll_n("3", rng) == 3, [lo2, hi2])

	# ---- 2. a table: its chances, kept tidy ----
	var rec := {"map": "x.png", "grid": {"across": 20, "down": 20}, "tokens": []}
	var lt := MapPrep.new_loot(rec)
	lt.name = "Bandit stash"
	lt.rows = [{"what": "gp", "n": "2d6", "chance": 100}, {"what": "Potion of Healing", "n": "1", "chance": 10}, {"what": "Rope", "n": "1", "chance": 33}]
	MapPrep.put_loot(rec, lt)
	var kept := MapPrep.loot_table(rec, str(lt.id))
	ok("2. kept with the map; a chance that isn't one of the five: Always", kept.name == "Bandit stash" and kept.rows.size() == 3 and int(kept.rows[2].chance) == 100, kept)
	var gp_ok := true
	var potions := 0
	for i in 1000:
		var got := MapPrep.roll_loot(kept, rng)
		var gp := int(got.coins.get("gp", 0))
		if gp < 2 or gp > 12:
			gp_ok = false
		if got.items.any(func(x): return x.what == "Potion of Healing"):
			potions += 1
	ok("2. Always: 2d6 gp every time; 10%: about 1 in 10 (of 1000)", gp_ok and potions > 60 and potions < 140, potions)
	var many := []
	for i in 40:
		many.append({"what": "Thing %d" % i, "n": "1", "chance": 100})
	kept.rows = many
	MapPrep.put_loot(rec, kept)
	ok("2. at most %d rows" % MapPrep.ROWS_MOST, MapPrep.loot_table(rec, str(lt.id)).rows.size() == MapPrep.ROWS_MOST)
	kept.rows = [{"what": "gp", "n": "2d6", "chance": 100}, {"what": "Potion of Healing", "n": "1", "chance": 100}]
	MapPrep.put_loot(rec, kept)
	var en := MapPrep.new_encounter(rec)
	en.name = "Ambush"
	en.who = [{"key": "bandit", "ed": "", "n": 2}]
	en.box = [2, 2, 4, 4]
	en.loot = str(lt.id)
	MapPrep.put_encounter(rec, en)
	ok("2. an encounter names it", MapPrep.encounter(rec, str(en.id)).loot == str(lt.id) and MapPrep.loot_used_by(rec, str(lt.id)).size() == 1)
	var copy: Dictionary = rec.duplicate(true)
	MapPrep.drop_loot(copy, str(lt.id))
	ok("2. deleted: no encounter names it any more", MapPrep.loot_tables(copy).is_empty() and MapPrep.encounter(copy, str(en.id)).loot == "")

	var MPh = load("res://core/map_photo.gd")
	ok("2. never sent: the players' copy of the map has no loot tables", not MPh.table_record(rec).has("loot") and rec.has("loot"))

	# ---- 3. a roll into a record: items into the claim, coins to the party ----
	var r := {"foes": [], "pool": [], "loot": []}
	var said := Loot.add_roll(r, {"coins": {"gp": 7}, "items": [{"what": "Potion of Healing", "qty": 2}]}, "Bandit stash")
	ok("3. into the claim (from: the table), coins to the party", r.pool.size() == 1 and r.pool[0].kind == "table" and r.pool[0].src == "Bandit stash" and int(r.pool[0].qty) == 2
		and r.pool[0].on and r.loot.size() == 1 and r.loot[0].to == "party" and int(r.loot[0].coins.gp) == 7 and said == "7 gp, 2 × Potion of Healing", [r, said])
	r["pool"] = Loot.refresh(r)
	ok("3. kept when the DM ticks a creature (the claim follows the creatures)", r.pool.any(func(e): return e.kind == "table"))
	ok("3. nothing came: said so", Loot.add_roll({}, {"coins": {}, "items": []}, "x") == "nothing this time")

	# ---- 4. the map: the DM on a laptop, hosting with Eri ----
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("l.png"))
	rec["map"] = out.path_join("l.png")
	rec["tokens"] = [{"id": "eri", "name": "Eri", "owner": "devE", "c": 10, "r": 10}]
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "l.png"
	net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"}}
	var me: String = net.device_id()
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1100, 760)
	await _frames(4)
	# A row while picking one: nothing left behind (a spacer made, then replaced by the share, stayed
	# until the app closed: the laptop's console, 2026-12-21, "ObjectDB instances were leaked at exit").
	var orphans_at := Node.get_orphan_node_ids().size()
	var prow: Control = LootPage._row(mv, {"name": "Pick", "pick": "1", "rows": MapPrep.parse_rows("2d6 gp, Potion of Healing")}, 0, func(): pass)
	prow.free()
	ok("a row of a Pick one table: nothing left behind", Node.get_orphan_node_ids().size() == orphans_at, Node.get_orphan_node_ids().size() - orphans_at)
	var RewardsLog = load("res://ui/rewards_log.gd")
	RewardsLog._adder(mv, {"id": "r1"}, "loot", "What", func(_a, _b): pass).free()
	ok("Rewards, + Add loot: nothing left behind (the XP's box)", Node.get_orphan_node_ids().size() == orphans_at, Node.get_orphan_node_ids().size() - orphans_at)
	mv.set_meta("rw_ask", "r1")
	RewardsLog._given(mv, null, {"id": "r1", "title": "A fight", "sent": {}}).free()
	mv.remove_meta("rw_ask")
	ok("Rewards, Take back asked: nothing left behind", Node.get_orphan_node_ids().size() == orphans_at, Node.get_orphan_node_ids().size() - orphans_at)
	DmRail.set_mode("prep")
	mv._rebuild_bar()
	await _frames()
	var rail: Control = null
	for c in mv.get_children():
		if c.has_meta("cc_rail") and not c.is_queued_for_deletion():
			rail = c
	var lc: Control = rail.find_child("LootChip", true, false) if rail != null else null
	ok("4. Prep's rail: Loot, after Tools", lc != null and rail.find_child("WallsChip", true, false) != null)
	if lc != null:
		tap(lc)
	await _frames()
	var page: Node = mv.get_node_or_null("LootPage")
	var card: Control = page.find_child("LootCard", true, false) if page != null else null
	ok("4. a tap: the loot page, beside the rail", card != null and card.position.x >= mv.rail_rect().end.x, [card.position if card else null, mv.rail_rect()])
	ok("4. …on Bandit stash, its 2 rows", page != null and page.find_child("LootRow0", true, false) != null and page.find_child("LootRow1", true, false) != null and page.find_child("LootRow2", true, false) == null)
	ok("4. …the Loot chip lit, the page kept when the bar is built again", mv.get_node_or_null("LootPage") != null)
	tap(page.find_child("LootNew", true, false))
	await _frames()
	page = mv.get_node_or_null("LootPage")
	ok("4. + A table: Loot 2, picked, empty", MapPrep.loot_tables(rec).size() == 2 and MapPrep.loot_tables(rec)[1].name == "Loot 2" and page.find_child("LootRow0", true, false) == null
		and _said(page, "Nothing in it yet."), MapPrep.loot_tables(rec))
	var nm: LineEdit = page.find_child("LootName", true, false)
	nm.text = "Captain's chest"
	nm.text_submitted.emit(nm.text)
	await _frames()
	page = mv.get_node_or_null("LootPage")
	var le: LineEdit = page.find_child("LootRows", true, false)
	le.text = "3d6 gp, Shortsword, 1d4 Arrows"
	tap(page.find_child("LootRowsAdd", true, false))
	await _frames()
	page = mv.get_node_or_null("LootPage")
	var t2: Dictionary = MapPrep.loot_tables(rec)[1]
	ok("4. renamed, and three rows typed in", t2.name == "Captain's chest" and t2.rows.size() == 3 and page.find_child("LootRow2", true, false) != null, t2)
	tap(page.find_child("LootRow1", true, false).find_child("Chance", true, false))
	await _frames()
	page = mv.get_node_or_null("LootPage")
	ok("4. a tap on Always: 75%", int(MapPrep.loot_tables(rec)[1].rows[1].chance) == 75 and _said(page.find_child("LootRow1", true, false), "75%"))
	tap(page.find_child("LootRow2", true, false).find_child("RowGone", true, false))
	await _frames()
	page = mv.get_node_or_null("LootPage")
	ok("4. ✕: the arrows gone", MapPrep.loot_tables(rec)[1].rows.size() == 2)
	var before: int = net.rewards().size()
	tap(page.find_child("LootTry", true, false))
	await _frames()
	ok("4. A try: said, nothing given", net.rewards().size() == before and str(mv._note_node.find_children("", "Label", true, false)[0].text).begins_with("A try of Captain's chest:"))
	tap(page.find_child("LootRollNow", true, false))
	await _frames()
	var found: Array = net.rewards().filter(func(x): return str(x.get("id", "")).begins_with("found-"))
	ok("4. Roll it now: a record in the Rewards, Eri's, with the chest's gold; the page shut", found.size() == 1 and found[0].who.size() == 1 and found[0].who[0].dev == "devE"
		and found[0].loot.size() == 1 and found[0].title.begins_with("Captain's chest") and mv.get_node_or_null("LootPage") == null, found)
	net.rewards().clear()

	# ---- 5. the encounter's card picks it; brought in, beaten: rolled into the fight's claim ----
	EncPlace.edit(mv, str(en.id))
	await _frames()
	var ee: Node = mv.find_child("EncEdit", true, false)
	var pick_none: Control = ee.find_child("EncLoot_none", true, false) if ee != null else null
	ok("5. the encounter's card: its loot, Bandit stash picked", ee != null and pick_none != null and ee.find_child("EncLoot_" + str(lt.id), true, false) != null)
	if pick_none != null:
		tap(pick_none)
	await _frames()
	tap(ee.find_child("BtnSave", true, false))
	await _frames()
	ok("5. None, saved: the encounter rolls nothing", MapPrep.encounter(rec, str(en.id)).loot == "")
	var en2 := MapPrep.encounter(rec, str(en.id))
	en2.loot = str(lt.id)
	MapPrep.put_encounter(rec, en2)
	if mv.area_place != null:
		mv.area_place._finish()
	var put: Array = EncPlace.start(mv, str(en.id)).bring(_rng(3))
	ok("5. brought in: each knows its encounter", put.size() == 2 and put.all(func(tk): return str(tk.get("enc", "")) == str(en.id)), put)
	for tk in put:
		tk["hp"] = 0
	var list := [{"id": "eri", "dev": "devE", "name": "Eri"}]
	for tk in put:
		list.append({"id": str(tk.id), "name": str(tk.name), "art": "bandit"})
	net._fight_over({"id": "f1", "at": 0.0, "list": list})
	var fr: Array = net.rewards()
	var tpool: Array = fr[0].pool.filter(func(e): return e.kind == "table") if fr.size() else []
	ok("5. both beaten: the table rolled once into the claim (Bandit stash (Ambush)), its gold to the party", fr.size() == 1 and tpool.size() == 1 and tpool[0].src == "Bandit stash (Ambush)"
		and fr[0].loot.size() == 1, fr)
	net.rewards().clear()
	put[0]["hp"] = 7
	put[1]["hp"] = 7
	net.combat_log.append({"k": "hit", "by_dev": "devE", "to_id": str(put[0].id), "taken": 3, "at": Time.get_unix_time_from_system()})
	net._fight_over({"id": "f2", "at": 0.0, "list": list})
	fr = net.rewards()
	ok("5. none beaten: nothing rolled", fr.size() == 1 and fr[0].pool.filter(func(e): return e.kind == "table").is_empty() and fr[0].loot.is_empty(), fr)

	# ---- 6. the Rewards: roll a table into the claim ----
	if mv.get_node_or_null("RewardsLog") == null:  # (the fight's end may have opened it)
		load("res://ui/rewards_log.gd").toggle(mv)
	await _frames()
	var rl: Node = mv.get_node_or_null("RewardsLog")
	var roll_c: Control = rl.find_child("RollTable_" + str(lt.id), true, false) if rl != null else null
	ok("6. the Rewards' claim: Roll a table, this map's", roll_c != null)
	var n0: int = fr[0].pool.size()
	if roll_c != null:
		tap(roll_c)
	await _frames()
	ok("6. …a tap: in the claim, and said", fr[0].pool.size() == n0 + 1 and fr[0].loot.size() == 1, fr[0])
	load("res://ui/rewards_log.gd").toggle(mv)

	# ---- 7. a phone: Loot in ••• ----
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	var more := ""
	for c in mv._bar.find_children("*", "", true, false):
		if c is Control and str(c.tooltip_text).begins_with("More: "):
			more = str(c.tooltip_text)
	ok("7. a phone: Loot on the bar or in •••", mv._bar.find_child("LootChip", true, false) != null or "Loot" in more, more)
	mv.phone = false
	mv._rebuild_bar()
	await _frames()

	# ---- 8. the page follows the map shown; one page at a time; a name being typed (Antigravity, batch 6) ----
	var img2 := Image.create(320, 320, false, Image.FORMAT_RGB8)
	img2.save_png(out.path_join("m2.png"))
	var rec2 := {"map": out.path_join("m2.png"), "grid": {"across": 10, "down": 10}, "tokens": [], "loot": [{"id": "lt9", "name": "Crypt hoard", "rows": [{"what": "gp", "n": "50", "chance": 100}]}]}
	dm.maps.append(rec2)
	LootPage.toggle(mv)
	await _frames()
	ok("8. the loot page open on the first map: its tables", mv.get_node_or_null("LootPage") != null and mv.get_node("LootPage").find_child("LootTab_lt9", true, false) == null)
	mv._which = "m2.png"
	mv.refresh()
	await _frames()
	page = mv.get_node_or_null("LootPage")
	ok("8. another map shown: the page has its tables (Crypt hoard), not the last map's", page != null and page.find_child("LootTab_lt9", true, false) != null, page != null)
	# The host's copy of the map takes the record's place (_got_map): what's done now goes to it.
	var fresh: Dictionary = rec2.duplicate(true)
	dm.maps[dm.maps.find(rec2)] = fresh
	tap(page.find_child("LootNew", true, false))
	await _frames()
	ok("8. …its record replaced: + A table goes into the map shown now", MapPrep.loot_tables(fresh).size() == 2 and MapPrep.loot_tables(rec2).size() == 1, [MapPrep.loot_tables(fresh).size(), MapPrep.loot_tables(rec2).size()])
	page = mv.get_node_or_null("LootPage")
	var nm2: LineEdit = page.find_child("LootName", true, false)
	nm2.text = "The vault"  # typed, not yet saved (Enter not pressed)
	var lt_id: String = str(MapPrep.loot_tables(fresh)[1].id)
	tap(page.find_child("LootTry", true, false))
	await _frames()
	ok("8. a name still being typed: A try saves it first", str(MapPrep.loot_table(fresh, lt_id).name) == "The vault", MapPrep.loot_table(fresh, lt_id))
	CombatLog.toggle(mv)
	await _frames()
	ok("8. History opened: the loot page shuts (one page at a time)", mv.get_node_or_null("CombatLog") != null and mv.get_node_or_null("LootPage") == null)
	CombatLog.toggle(mv)
	await _frames()

	# ---- 9. the DM at someone else's table (Antigravity, batch 6) ----
	net.role = "guest"
	net._dm = me
	net.shared_file = "m2.png"
	fresh["tokens"] = [{"id": "z1", "name": "Zombie", "art": "zombie", "c": 2, "r": 2, "enc": "en1"}]
	net._got_tokens("m2.png", [{"id": "z1", "name": "Zombie", "art": "zombie", "c": 3, "r": 2}])
	ok("9. the host's tokens back: the guest DM keeps which encounter each came in with", str(fresh.tokens[0].get("enc", "")) == "en1" and int(fresh.tokens[0].c) == 3, fresh.tokens)
	# The whole map sent again (a reconnect, someone joining): kept too (batch 7).
	net._got_map({"rec": {"file": "m2.png", "grid": {"across": 20, "down": 20}, "tokens": [{"id": "z1", "name": "Zombie", "art": "zombie", "c": 4, "r": 2}]}, "data": ""})
	var again: Array = net.ch.maps.filter(func(x): return x is Dictionary and MPh.map_file(x) == "m2.png")
	ok("9. the whole map sent again: the guest DM still knows the zombie came with Encounter en1", again.size() == 1 and again[0] != fresh and str(again[0].tokens[0].get("enc", "")) == "en1" and int(again[0].tokens[0].c) == 4,
		again[0].tokens if again.size() else again)
	fresh = again[0] if again.size() else fresh
	net._guest_players = [{"name": "Hosty", "device": "Host's tablet", "host": true, "id": "devH"}, {"name": "DM", "device": "x", "id": me, "dm": true}]
	var gid: String = net.reward_found({"id": "lt9", "name": "Crypt hoard", "rows": [{"what": "gp", "n": "50", "chance": 100}]})
	var gr: Array = net.rewards().filter(func(x): return str(x.get("id", "")) == gid)
	ok("9. Roll it now at someone else's table: the host who plays gets a share", gid != "" and gr.size() == 1 and gr[0].who.size() == 1 and gr[0].who[0].dev == "devH", gr)
	net.rewards().clear()
	net._guest_players = []
	net._dm = ""

	# ---- 10. the loot page's edges (Antigravity, batch 7) ----
	# A double tap on Delete: its toast's Undo still brings the table back.
	net.role = "host"
	net.shared_file = "m2.png"
	if not LootPage.is_open(mv):
		LootPage.toggle(mv)
	await _frames()
	var lp: Node = mv.get_node("LootPage")
	var sel10 := str(lp.get_meta("sel", ""))
	var name10 := str(MapPrep.loot_table(mv.current(), sel10).get("name", ""))
	var del10: Control = lp.find_child("LootDelete", true, false)
	tap(del10)
	tap(del10)  # the same frame: not drawn again yet
	tap(lp.find_child("LootTry", true, false))  # nor A try on the deleted table
	await _frames()
	ok("10. (deleted)", sel10 != "" and MapPrep.loot_table(mv.current(), sel10).is_empty(), sel10)
	var und: Node = mv.find_child("NoteUndo", true, false)
	var had_undo := und != null
	if had_undo:
		tap(und)
	await _frames()
	ok("10. a double tap on Delete, then Undo: the table is back", had_undo and str(MapPrep.loot_table(mv.current(), sel10).get("name", "")) == name10 and name10 != "",
		[name10, MapPrep.loot_tables(mv.current()).map(func(x): return x.name)])
	LootPage.toggle(mv)
	await _frames()
	# Opened before any table (no TableNet yet), then hosting: Roll it now gives it out.
	root.remove_child(net)
	LootPage.toggle(mv)
	await _frames()
	root.add_child(net)
	net.role = "host"
	net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"}}
	var lt10 := MapPrep.loot_table(mv.current(), str(mv.get_node("LootPage").get_meta("sel", "")))  # the one the page shows
	if lt10.rows.is_empty():
		lt10.rows = [{"what": "gp", "n": "5", "chance": 100}]
		MapPrep.put_loot(mv.current(), lt10)
	var n_before: int = net.rewards().size()
	tap(mv.get_node("LootPage").find_child("LootRollNow", true, false))
	await _frames()
	ok("10. the page opened before hosting, then hosting: Roll it now gives it out", net.rewards().size() == n_before + 1, net.rewards().size())
	net.rewards().clear()
	if LootPage.is_open(mv):
		LootPage.toggle(mv)
	await _frames()
	# A player made the DM at someone else's table opens it; the host gives the DM to someone else: shut.
	var pl := {"identity": {"name": "Eri"}, "maps": [mv.current().duplicate(true)]}
	net.ch = pl
	net.role = "guest"
	net._dm = me
	var pv = MapView.new().setup(pl, Themes.get_theme("obsidian"))
	pv.on_save = func(): pass
	root.add_child(pv)
	pv.size = Vector2(1100, 760)
	await _frames(4)
	LootPage.toggle(pv)
	await _frames()
	ok("10. (a player made the DM: the loot page open)", LootPage.is_open(pv) and pv._dm_here())
	net._dm = "devE"
	pv._net_changed()
	await _frames()
	ok("10. the DM given to someone else: the loot page shuts", not LootPage.is_open(pv))
	pv.free()
	net._dm = ""
	net.ch = dm

	# ---- 11. typing with the app's items, ? for the rest, Pick one with weights (the user's picks, 2026-12-14) ----
	net.role = "host"
	if not LootPage.is_open(mv):
		LootPage.toggle(mv)
	await _frames()
	var pg: Node = mv.get_node("LootPage")
	var sel11 := str(pg.get_meta("sel", ""))
	var le11: LineEdit = pg.find_child("LootRows", true, false)
	le11.text = "Shortbow, long s"
	le11.text_changed.emit(le11.text)
	await _frames()
	var sug: Control = pg.find_child("LootSuggest", true, false)
	var names11: Array = sug.find_children("Suggest_*", "", true, false).map(func(c): return str(c.name)) if sug != null else []
	ok("11. typing \"long s\": the app's items under the box, Longsword first", sug != null and sug.visible and names11.size() >= 2 and names11[0] == "Suggest_Longsword", names11)
	if sug != null and sug.find_child("Suggest_Longsword", true, false) != null:
		tap(sug.find_child("Suggest_Longsword", true, false))
	await _frames()
	ok("11. a tap puts it in, ready for the next", le11.text == "Shortbow, Longsword, " and not sug.visible, le11.text)
	le11.text += "2 potion of he"
	le11.text_changed.emit(le11.text)
	await _frames()
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	le11.gui_input.emit(tab)
	await _frames()
	ok("11. Tab takes the top one; the how-many stays", le11.text == "Shortbow, Longsword, 2 Potion of Healing, ", le11.text)
	le11.text += "a goblin's ear"
	le11.text_changed.emit(le11.text)
	le11.text_submitted.emit(le11.text)
	await _frames()
	var cur11 := MapPrep.loot_table(mv.current(), sel11)
	ok("11. Add: Shortbow, Longsword, 2 Potion of Healing and a goblin's ear", cur11.rows.slice(-4).map(func(x): return [x.n, x.what]) ==
		[["1", "Shortbow"], ["1", "Longsword"], ["2", "Potion of Healing"], ["1", "a goblin's ear"]], cur11.rows.map(func(x): return x.what))
	var nr11: int = cur11.rows.size()
	var ear: Node = pg.find_child("LootRow%d" % (nr11 - 1), true, false)
	var sword: Node = pg.find_child("LootRow%d" % (nr11 - 3), true, false)
	ok("11. a goblin's ear is marked ? (not one of the app's items: no picture, no stats); the Longsword isn't",
		ear != null and ear.find_child("Unknown", true, false) != null and sword != null and sword.find_child("Unknown", true, false) == null)
	# Pick one: the switch, a weight, the picks.
	tap(pg.find_child("LootHow", true, false))
	await _frames()
	cur11 = MapPrep.loot_table(mv.current(), sel11)
	ok("11. Pick one: the table picks once; each row has a weight (×1) and its share", str(cur11.get("pick", "")) == "1" and pg.find_child("Weight", true, false) != null
		and pg.find_child("Chance", true, false) == null and str(pg.find_child("Share", true, false).text) == "%d%%" % roundi(100.0 / nr11), [cur11.get("pick"), nr11])
	tap(pg.find_child("LootRow0", true, false).find_child("Weight", true, false))
	await _frames()
	tap(pg.find_child("LootPicks", true, false))
	await _frames()
	cur11 = MapPrep.loot_table(mv.current(), sel11)
	ok("11. a tap on a weight: ×2; on the picks: 2", MapPrep.weight(cur11.rows[0]) == 2 and str(cur11.pick) == "2" and _labels(pg.find_child("LootRow0", true, false)).has("×2"),
		[cur11.rows[0], cur11.get("pick")])
	tap(pg.find_child("LootHow", true, false))
	await _frames()
	cur11 = MapPrep.loot_table(mv.current(), sel11)
	ok("11. back to Each on its own: the chances again (the weights kept for next time)", not cur11.has("pick") and pg.find_child("Chance", true, false) != null and MapPrep.weight(cur11.rows[0]) == 2)
	LootPage.toggle(mv)
	await _frames()
	# The rolls.
	var wt := {"pick": "1", "rows": [{"what": "Longsword", "n": "1", "chance": 100, "w": 3}, {"what": "Dagger", "n": "1", "chance": 25}]}
	var rng11 := _rng(11)
	var longs := 0
	for i in 2000:
		var r11 := MapPrep.roll_loot(wt, rng11)
		if r11.items.size() == 1 and r11.items[0].what == "Longsword":
			longs += 1
	ok("11. Pick one: ×3 against ×1 picks it about 3 times in 4 (its chance doesn't count)", longs > 1400 and longs < 1600, longs)
	wt.pick = "2"
	var two := MapPrep.roll_loot(wt, rng11)
	ok("11. 2 picks of 2 rows: each once", two.items.size() == 2 and two.items[0].what != two.items[1].what, two)
	var kept11: Array = MapPrep.loot_tables({"loot": [{"id": "x", "name": "x", "pick": "1d3", "rows": [{"what": "Dagger", "w": 5}, {"what": "Club", "w": 7}]}]})
	ok("11. kept tidy: the picks, a weight; a weight that isn't one of them is 1", kept11 == [{"id": "x", "name": "x", "pick": "1d3", "rows": [{"what": "Dagger", "n": "1", "chance": 100, "w": 5}, {"what": "Club", "n": "1", "chance": 100}]}], kept11)

	# ---- 12. Antigravity's batch 8, and the user's yeses (2026-12-14) ----
	var SRD12 = load("res://core/srd_items.gd")
	root.size = Vector2i(1100, 760)  # the window the size of the map, so a pushed press lands on it
	var commas := MapPrep.parse_rows("Longsword, +1, Lantern, hooded, 2 rope, hempen, Ball Bearings (bag of 1,000), longsword, +1 shield", "2014")
	ok("12. names with a comma stay one row: Longsword, +1; Lantern, hooded; 2 Rope, hempen (50 feet); Ball Bearings (bag of 1,000)",
		commas.map(func(x): return [x.n, x.what]) == [["1", "Longsword, +1"], ["1", "Lantern, hooded"], ["2", "Rope, hempen (50 feet)"], ["1", "Ball Bearings (bag of 1,000)"],
		["1", "Longsword"], ["1", "+1 shield"]], commas.map(func(x): return [x.n, x.what]))
	ok("12. each year's own name: Flame Tongue Longsword in 2024, Flame Tongue (Longsword) in 2014",
		MapPrep.parse_rows("Flame Tongue Longsword", "2024")[0].what == "Flame Tongue Longsword" and MapPrep.parse_rows("Flame Tongue Longsword", "2014")[0].what == "Flame Tongue (Longsword)"
		and MapPrep.roll_loot({"rows": [{"what": "Flame Tongue Longsword", "n": "1", "chance": 100}]}, _rng(1), "2024").items[0].what == "Flame Tongue Longsword")
	var fam: Array = ["belt of giant strength", "ioun stone", "flame tongue", "weapon of warning", "armor of resistance"].map(func(q): return SRD12.known(q, "2014") + "|" + SRD12.known(q, "2024"))
	ok("12. a family's name isn't made its first one (belt of giant strength isn't the Cloud one); acid is still Acid (vial)",
		fam.all(func(f): return not f.contains("(")) and SRD12.known("acid", "2024") == "Acid (vial)", fam)
	var r12 := {"pool": [], "loot": []}
	Loot.add_roll(r12, {"items": [{"what": "Flame Tongue (Longsword)", "qty": 1}]}, "t")
	ok("12. rolled at a 2014 table, a 2024 player is given Flame Tongue Longsword (with its stats)", Loot.name_in(r12.pool[0], "2024") == "Flame Tongue Longsword"
		and Loot.name_in(r12.pool[0], "2014") == "Flame Tongue (Longsword)" and not SRD12.find(Loot.name_in(r12.pool[0], "2024"), "2024").is_empty(), r12.pool[0])
	# The page: Arrows has a picture (not ?), a known item with none has its letter, nothing left over.
	var rec12: Dictionary = mv.current()
	var t12 := MapPrep.new_loot(rec12)
	t12.name = "Batch 8"
	t12.rows = [{"what": "Arrows", "n": "1d4", "chance": 100}, {"what": "Barrel", "n": "1", "chance": 100}, {"what": "a goblin's ear", "n": "1", "chance": 100},
		{"what": "long sword", "n": "1", "chance": 100}]
	MapPrep.put_loot(rec12, t12)
	if not LootPage.is_open(mv):
		LootPage.toggle(mv)
	await _frames()
	var pg12: Node = mv.get_node("LootPage")
	pg12.set_meta("sel", str(t12.id))
	LootPage.fill(mv)
	await _frames()
	var rowpic := func(i: int, what: String) -> bool:
		var rw: Node = pg12.find_child("LootRow%d" % i, true, false)
		return rw != null and rw.find_child(what, true, false) != null
	ok("12. 1d4 Arrows: its picture, not ? (Antigravity); Barrel: its letter, not blank; a goblin's ear: ?",
		not rowpic.call(0, "Unknown") and not rowpic.call(0, "NoPicture") and rowpic.call(1, "NoPicture") and not rowpic.call(1, "Unknown") and rowpic.call(2, "Unknown"))
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in 4:
		LootPage.fill(mv)
		await _frames()
	ok("12. drawing a ? row leaves nothing behind (Antigravity: a picture made, then dropped, each time)",
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, [orphans, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	# Saved: the old row gets the app's name.
	tap(pg12.find_child("LootRow0", true, false).find_child("Chance", true, false))
	await _frames()
	ok("12. saved: the old \"long sword\" row is Longsword in the map's record now", MapPrep.loot_table(mv.current(), str(t12.id)).rows[3].what == "Longsword",
		MapPrep.loot_table(mv.current(), str(t12.id)).rows.map(func(x): return x.what))
	# Typing "Lantern, h": Lantern, hooded is offered (the comma is part of it).
	var le12: LineEdit = pg12.find_child("LootRows", true, false)
	var sug12: Control = pg12.find_child("LootSuggest", true, false)
	var below: Control = pg12.find_child("LootRollNow", true, false)
	var below_at := below.global_position
	le12.grab_focus()
	le12.text = "2 Lantern, h"
	le12.text_changed.emit(le12.text)
	await _frames()
	var names12: Array = sug12.find_children("Suggest_*", "", true, false).map(func(c): return str(c.name))
	ok("12. \"Lantern, h\": Lantern, hooded is offered (Antigravity: the part after the comma was looked up alone)", sug12.visible and names12.has("Suggest_Lanternhooded"), names12)
	ok("12. the list floats over the page: Roll it now hasn't moved; the list is under the box",
		sug12.top_level and below.global_position == below_at and sug12.global_position.y >= le12.get_global_rect().end.y and sug12.size.x >= le12.size.x,
		[below_at, below.global_position, sug12.global_position, le12.get_global_rect()])
	# Enter, as a keyboard sends it: the top one first; then, with none shown, the line is added.
	le12.text = "2 potion of he"
	le12.caret_column = le12.text.length()
	le12.text_changed.emit(le12.text)
	await _frames()
	for down in [true, false]:
		var k12 := InputEventKey.new()
		k12.keycode = KEY_ENTER
		k12.physical_keycode = KEY_ENTER
		k12.pressed = down
		root.push_input(k12)
	await _frames()
	ok("12. Enter takes the top one (the user's yes); the how-many stays", le12.text == "2 Potion of Healing, " and not sug12.visible, le12.text)
	var nrows12: int = MapPrep.loot_table(mv.current(), str(t12.id)).rows.size()
	for down in [true, false]:
		var k12b := InputEventKey.new()
		k12b.keycode = KEY_ENTER
		k12b.physical_keycode = KEY_ENTER
		k12b.pressed = down
		root.push_input(k12b)
	await _frames()
	var cur12 := MapPrep.loot_table(mv.current(), str(t12.id))
	ok("12. Enter again, with nothing offered: the line is added", cur12.rows.size() == nrows12 + 1 and cur12.rows[-1].what == "Potion of Healing" and cur12.rows[-1].n == "2",
		cur12.rows.map(func(x): return [x.n, x.what]))
	# The comma name picked, then added: one row.
	pg12 = mv.get_node("LootPage")
	le12 = pg12.find_child("LootRows", true, false)
	sug12 = pg12.find_child("LootSuggest", true, false)
	le12.grab_focus()
	le12.text = "Lantern, h"
	le12.text_changed.emit(le12.text)
	await _frames()
	var lan: Node = sug12.find_child("Suggest_Lanternhooded", true, false)
	var lan_r: Rect2 = lan.get_global_rect() if lan != null else Rect2()
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = down
		mb.position = lan_r.get_center()
		mb.global_position = lan_r.get_center()
		root.push_input(mb, true)
	await _frames()
	ok("12. a real tap on Lantern, hooded puts it in", le12.text == "Lantern, hooded, ", [le12.text, lan_r])
	le12.text_submitted.emit(le12.text)
	await _frames()
	cur12 = MapPrep.loot_table(mv.current(), str(t12.id))
	ok("12. …and it's added as one row, not Lantern and hooded", cur12.rows[-1].what == "Lantern, hooded" and cur12.rows[-2].what == "Potion of Healing", cur12.rows.map(func(x): return x.what))
	# Left: a tap elsewhere on the page shuts the list, so it's never over a button.
	pg12 = mv.get_node("LootPage")
	le12 = pg12.find_child("LootRows", true, false)
	sug12 = pg12.find_child("LootSuggest", true, false)
	le12.grab_focus()
	le12.text = "long s"
	le12.text_changed.emit(le12.text)
	await _frames()
	var was_up := sug12.visible
	var nm_r: Rect2 = pg12.find_child("LootName", true, false).get_global_rect()
	for down in [true, false]:
		var mb2 := InputEventMouseButton.new()
		mb2.button_index = MOUSE_BUTTON_LEFT
		mb2.pressed = down
		mb2.position = nm_r.get_center()
		mb2.global_position = nm_r.get_center()
		root.push_input(mb2, true)
	await _frames()
	ok("12. a tap on another box shuts the list", was_up and not sug12.visible, [was_up, sug12.visible])
	# …and a tap on something that isn't a box (a button, the words): the box keeps the keyboard.
	le12.grab_focus()
	le12.text = "long sw"
	le12.text_changed.emit(le12.text)
	await _frames()
	var was_up2 := sug12.visible
	var words12: Control = null
	for l in pg12.find_children("*", "Label", true, false):
		if str(l.text).begins_with("Each row is rolled on its own"):
			words12 = l
	var w_r: Rect2 = words12.get_global_rect() if words12 != null else Rect2()
	for down in [true, false]:
		var mb3 := InputEventMouseButton.new()
		mb3.button_index = MOUSE_BUTTON_LEFT
		mb3.pressed = down
		mb3.position = w_r.get_center()
		mb3.global_position = w_r.get_center()
		root.push_input(mb3, true)
	await _frames()
	ok("12. a tap elsewhere on the page (not a box) shuts it too, so it's never over a button", was_up2 and words12 != null and not sug12.visible, [was_up2, words12 != null, sug12.visible])

	# ---- 13. Antigravity's batch 9, the sort button, the downsides (2026-12-14) ----
	var two_y := [MapPrep.parse_rows("Dragon Slayer, Longsword", "2024"), MapPrep.parse_rows("Oathbow, Longbow", "2014")]
	ok("13. two things stay two, though the other year has \"Dragon Slayer (Longsword)\" or \"Oathbow (Longbow)\"",
		two_y.map(func(rs): return rs.map(func(x): return x.what)) == [["Dragon Slayer", "Longsword"], ["Oathbow", "Longbow"]], two_y.map(func(rs): return rs.map(func(x): return x.what)))
	var caps := [MapPrep.parse_rows("2 X Longsword, +1", "2014"), MapPrep.parse_rows("1D4 Lantern, hooded", "2014")]
	ok("13. a capital X or D in how many: 2 Longsword, +1 and 1d4 Lantern, hooded, each one row",
		caps.map(func(rs): return rs.map(func(x): return [x.n, x.what])) == [[["2", "Longsword, +1"]], [["1d4", "Lantern, hooded"]]], caps.map(func(rs): return rs.map(func(x): return [x.n, x.what])))
	var RL = load("res://ui/rewards_log.gd")
	var disc: Control = RL._item_pic(mv.t, "", 30, false, "Barrel")
	ok("13. the Rewards' claim: an item with no picture has its letter too", disc.name == "NoPicture")
	disc.free()
	# A key, a press and a wheel turn, as the window sends them.
	var key13 := func(code: Key) -> void:
		for down in [true, false]:
			var kev := InputEventKey.new()
			kev.keycode = code
			kev.physical_keycode = code
			kev.pressed = down
			root.push_input(kev)
	var press13 := func(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
		for down in [true, false]:
			var mbe := InputEventMouseButton.new()
			mbe.button_index = button
			mbe.pressed = down
			mbe.position = at
			mbe.global_position = at
			root.push_input(mbe, true)
	var open13 := func(text: String) -> Array:  # [the page, its box, the list]
		var pg_: Node = mv.get_node("LootPage")
		var le_: LineEdit = pg_.find_child("LootRows", true, false)
		var up_: Node = le_.get_parent()  # in view, as a tap on it would have it
		while up_ != null and not (up_ is ScrollContainer):
			up_ = up_.get_parent()
		if up_ != null:
			(up_ as ScrollContainer).ensure_control_visible(le_)
		await process_frame
		await process_frame
		le_.grab_focus()
		le_.text = text
		le_.caret_column = text.length()
		le_.text_changed.emit(text)
		return [pg_, le_, pg_.find_child("LootSuggest", true, false)]
	# 1d4 arrows: Enter adds them as typed, not Arrows (20).
	var o13: Array = await open13.call("1d4 arrows")
	await _frames()
	var hint13: bool = _labels(o13[2]).has("Tab") and not _labels(o13[2]).has("Enter")
	var n13: int = MapPrep.loot_table(mv.current(), str(t12.id)).rows.size()
	key13.call(KEY_ENTER)
	await _frames()
	var cur13 := MapPrep.loot_table(mv.current(), str(t12.id))
	ok("13. \"1d4 arrows\" and Enter: 1d4 arrows, not 1d4 Arrows (20) (Antigravity); the list says Tab, not Enter",
		hint13 and cur13.rows.size() == n13 + 1 and cur13.rows[-1].n == "1d4" and str(cur13.rows[-1].what).to_lower() == "arrows", [hint13, cur13.rows.map(func(x): return [x.n, x.what])])
	# Shut by a button (a chip stops the press), the map, a wheel turn, Escape.
	var shut_by := {}
	for how in ["chip", "map", "wheel", "escape"]:
		o13 = await open13.call("long s")
		await _frames()
		var up: bool = o13[2].visible
		var try_r: Rect2 = o13[0].find_child("LootTry", true, false).get_global_rect()
		var box_r: Rect2 = o13[2].get_global_rect()
		match how:
			"chip":
				var at13: Vector2 = try_r.get_center() if not box_r.has_point(try_r.get_center()) else o13[0].find_child("LootSort", true, false).get_global_rect().get_center()
				press13.call(at13)
			"map":
				press13.call(Vector2(1060, 300))
			"wheel":
				press13.call(o13[0].find_child("LootName", true, false).get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
			"escape":
				key13.call(KEY_ESCAPE)
		await _frames()
		var pg_now: Node = mv.get_node_or_null("LootPage")
		var sug_now: Node = pg_now.find_child("LootSuggest", true, false) if pg_now != null else null
		shut_by[how] = up and (sug_now == null or not sug_now.visible)
	ok("13. the list shuts on a button, the map, a wheel turn and Escape (Antigravity: only a box or the words did)", shut_by.values().all(func(b): return b), shut_by)
	ok("13. …and Escape only shut the list, not the page", LootPage.is_open(mv))
	# A long table scrolled to its end: the list goes over the box, on the screen.
	var long13 := MapPrep.loot_table(mv.current(), str(t12.id))
	while long13.rows.size() < 18:
		long13.rows.append({"what": "Dagger", "n": "1", "chance": 100})
	MapPrep.put_loot(mv.current(), long13)
	LootPage.fill(mv)
	await _frames()
	var sc13: ScrollContainer = null
	var p13: Node = mv.get_node("LootPage").find_child("LootRows", true, false)
	while p13 != null and not (p13 is ScrollContainer):
		p13 = p13.get_parent()
	sc13 = p13
	sc13.scroll_vertical = 100000
	await _frames()
	o13 = await open13.call("potion of h")
	await _frames()
	var view13: Rect2 = sc13.get_global_rect()
	ok("13. at the end of a long table the list stays on the page, over the box (Antigravity: it went off the bottom)",
		o13[2].visible and o13[2].get_global_rect().end.y <= view13.end.y + 1 and o13[2].get_global_rect().end.y <= o13[1].get_global_rect().position.y + 1,
		[o13[2].get_global_rect(), o13[1].get_global_rect(), view13])
	sc13.scroll_vertical = 0
	await _frames()
	ok("13. scrolled away from the box: the list shuts", not o13[2].visible)
	# The sort button: most likely first, rarest first, as added.
	LootPage.sort_by = 0  # (a tap above may have been on it)
	var srt := MapPrep.new_loot(mv.current())
	srt.name = "Sorted"
	srt.rows = [{"what": "Dagger", "n": "1", "chance": 25}, {"what": "Club", "n": "1", "chance": 100}, {"what": "Sling", "n": "1", "chance": 10}, {"what": "Oathbow (Longbow)", "n": "1", "chance": 50}]
	MapPrep.put_loot(mv.current(), srt)
	var pg13: Node = mv.get_node("LootPage")
	pg13.set_meta("sel", str(srt.id))
	LootPage.fill(mv)
	await _frames()
	var seen_order := func() -> Array:
		var inner13: Node = mv.get_node("LootPage").find_child("LootInner", true, false)
		return inner13.get_children().filter(func(c): return str(c.name).begins_with("LootRow") and str(c.name) != "LootRows").map(func(c): return int(str(c.name).trim_prefix("LootRow")))
	var orders := [seen_order.call()]
	for k13 in 3:
		tap(mv.get_node("LootPage").find_child("LootSort", true, false))
		await _frames()
		orders.append(seen_order.call())
	ok("13. the sort icon: as added, most likely first, rarest first, as added again (the user's idea)", orders == [[0, 1, 2, 3], [1, 3, 0, 2], [2, 0, 3, 1], [0, 1, 2, 3]], orders)
	var ob: Node = mv.get_node("LootPage").find_child("LootRow3", true, false)
	ok("13. Oathbow (Longbow) at a 2014 table says \"2024 only\"; a Club doesn't", ob != null and ob.find_child("OtherYear", true, false) != null
		and mv.get_node("LootPage").find_child("LootRow1", true, false).find_child("OtherYear", true, false) == null)
	LootPage.toggle(mv)
	await _frames()

	# ---- 14. Antigravity's batch 10 (2026-12-14) ----
	LootPage.toggle(mv)
	await _frames()
	mv.get_node("LootPage").set_meta("sel", str(t12.id))
	LootPage.fill(mv)
	await _frames()
	o13 = await open13.call("Longsword, +")
	await _frames()
	var hint14: bool = _labels(o13[2]).has("Enter")
	key13.call(KEY_ENTER)
	await _frames()
	var le14: LineEdit = mv.get_node("LootPage").find_child("LootRows", true, false)
	ok("14. \"Longsword, +\" and Enter: Longsword, +1 is taken (not a Longsword and a ?)", hint14 and le14.text == "Longsword, +1, ", [hint14, le14.text])
	var cut14 := MapPrep.loot_table(mv.current(), str(t12.id))
	cut14.rows.append({"what": "Spell Scroll (3", "n": "1", "chance": 100})
	MapPrep.put_loot(mv.current(), cut14)
	LootPage.fill(mv)
	await _frames()
	var last14: Node = mv.get_node("LootPage").find_child("LootRow%d" % (cut14.rows.size() - 1), true, false)
	ok("14. a row \"Spell Scroll (3\" is ?, not the scroll's picture", last14 != null and last14.find_child("Unknown", true, false) != null)
	# A phone turned on its side: the page shrinks with it, and the list never covers the box.
	var big14: Vector2 = mv.size
	mv.size = Vector2(844, 360)
	await _frames()
	var card14: Control = mv.get_node("LootPage").find_child("LootCard", true, false)
	ok("14. the map made short: the page fits in it (Antigravity: it stayed as tall as before)", card14.get_global_rect().end.y <= mv.get_global_rect().end.y + 1, [card14.get_global_rect(), mv.get_global_rect()])
	var sc14: ScrollContainer = null
	var n14: Node = mv.get_node("LootPage").find_child("LootRows", true, false)
	while n14 != null and not (n14 is ScrollContainer):
		n14 = n14.get_parent()
	sc14 = n14
	sc14.scroll_vertical = 100000
	await _frames()
	o13 = await open13.call("potion of h")
	await _frames()
	var b14: Rect2 = o13[2].get_global_rect()
	ok("14. short and scrolled to the end: the list is on the screen and not over the box", o13[2].visible and not b14.intersects(o13[1].get_global_rect()) and b14.position.y >= -1,
		[b14, o13[1].get_global_rect()])
	mv.size = big14
	await _frames()
	LootPage.toggle(mv)
	await _frames()

	net.peers = {}
	net.role = ""
	mv.free()
	net.free()
	print("loot_table_check: %d failed" % failed)
	quit(1 if failed else 0)
