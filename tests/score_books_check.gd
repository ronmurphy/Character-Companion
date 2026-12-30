# The six score books (Manuals of Bodily Health, Gainful Exercise and Quickness of Action; Tomes of Clear Thought,
# Leadership and Influence, and Understanding), SRD 5.1 pages 229-230, 247 and SRD 5.2.1 pages 229-230, 249-250.
# Through tests/all.sh (score_books): its own settings. -- OUT_DIR
extends "res://tests/item_powers_check.gd"

const ALL_BOOKS := 38

const LevelUp := preload("res://core/level_up.gd")
const Refresh := preload("res://core/refresh.gd")

func _run() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\treturn _roll_text(expr)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	ok("Manual of Golems is not a score book", ItemRules.score_book({"name": "Manual of Golems", "magic": true}) == "")
	for y in ["2014", "2024"]:
		_all_six(y)
		await _caps_and_items(y)
		await _card_ui(y)
	if ran != ALL_BOOKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_BOOKS is old)" % [ran, ALL_BOOKS])
		failed += 1
	print("score_books: %d failed" % failed)
	quit(1 if failed else 0)

func _all_six(y: String) -> void:
	var c := hero("Fighter", 5, [], y)
	for a in Rules.ABILS:
		c.abilities[a] = {"base": 18, "bonus": 0, "override": null}
	var ids := []
	for nm in ["Manual of Bodily Health", "Manual of Gainful Exercise", "Manual of Quickness of Action",
			"Tome of Clear Thought", "Tome of Leadership and Influence", "Tome of Understanding"]:
		ids.append(add(c, nm, false))
	var hp0 := int(Rules.compute(c).hitPoints.max)
	for id in ids:
		Play.read_book(c, id)
	var s := Rules.compute(c)
	ok(y + ": all six books add 2 to their score", Rules.ABILS.all(func(a): return int(s.abilities[a].score) == 20), Rules.own_scores(c))
	ok(y + ": Manual of Bodily Health raises hit points by 1 per level", int(s.hitPoints.max) == hp0 + 5, [hp0, s.hitPoints.max])
	var all_read: bool = (c.items as Array).all(func(it): return U.truthy(it.get("read")) and not U.truthy(it.get("magic")) and str(it.name).ends_with(" (read)") and SRD.worth(it, y) == 0 and not Play.read_book(c, str(it.id)).get("ok", false))
	ok(y + ": each read book loses its magic and can't be read again", all_read, c.items)
	var caps_ok: bool = Rules.ABILS.all(func(a): return Rules.score_cap(c, a) == (22 if y == "2014" else 20) and LevelUp.feat_cap(c, "", a) == (22 if y == "2014" else 20))
	ok(y + ": 2014 raises each score's maximum to 22; 2024 keeps ASI's 20", caps_ok)

func _caps_and_items(y: String) -> void:
	var c := hero("Fighter", 5, [], y)
	c.abilities["str"] = {"base": 20, "bonus": 0, "override": null}
	var b1 := add(c, "Manual of Gainful Exercise", false)
	Play.read_book(c, b1)
	var after1 := int(Rules.compute(c).abilities.str.score)
	c.abilities["str"]["base"] = 27  # 27 + 2 = 29 before the next manual
	var b2 := add(c, "Manual of Gainful Exercise", false)
	Play.read_book(c, b2)
	var after2 := int(Rules.compute(c).abilities.str.score)
	var b3 := add(c, "Manual of Gainful Exercise", false)
	var ref := Play.read_book(c, b3)
	ok(y + ": past 20 to 22, 29 to 30, and refused at 30", after1 == 22 and after2 == 30 and not ref.get("ok", false) and not U.truthy(Play.item(c, b3).get("read")), [after1, after2, ref])

	var stack := hero("Fighter", 5, [], y)
	stack.abilities["dex"] = {"base": 16, "bonus": 0, "override": null}
	var st_id := add(stack, "Manual of Quickness of Action", false)
	Play.set_quantity(stack, st_id, 2)
	Play.read_book(stack, st_id)
	ok(y + ": reading one of two leaves the other magical", int(Play.item(stack, st_id).quantity) == 1 and U.truthy(Play.item(stack, st_id).get("magic"))
		and stack.items.size() == 2 and U.truthy(stack.items[1].get("read")) and int(Rules.compute(stack).abilities.dex.score) == 18, stack.items)

	# Undo: the score, the book and the stack as they were.
	var un := hero("Fighter", 5, [], y)
	un.abilities["dex"] = {"base": 16, "bonus": 0, "override": null}
	var un_id := add(un, "Manual of Quickness of Action", false)
	var was_un := un.duplicate(true)
	var got_un := Play.read_book(un, un_id)
	ok(y + ": Undo gives the score and the book's magic back, once", Play.unread_book(un, got_un) and un.items == was_un.items
		and int(Rules.compute(un).abilities.dex.score) == 16 and not Play.unread_book(un, got_un), [un.items, was_un.items])
	Play.set_quantity(un, un_id, 2)
	got_un = Play.read_book(un, un_id)
	ok(y + ": Undo puts the read one back on its stack", Play.unread_book(un, got_un) and un.items.size() == 1
		and int(Play.item(un, un_id).quantity) == 2 and int(Rules.compute(un).abilities.dex.score) == 16, un.items)

	# Reading at 18 raises the score to 20; at the next ASI, 2014's raised maximum lets it reach 22, while 2024 stops at 20.
	var f: Dictionary = Maker.make({"year": y, "class": "Fighter", "level": 3})
	f.abilities["str"] = {"base": 18, "bonus": 0, "override": null}
	f["modifiers"] = (f.modifiers as Array).filter(func(m): return str(m.get("subType", "")) != "strength-score")
	Play.read_book(f, add(f, "Manual of Gainful Exercise", false))
	Maker.level(f, {"class": "Fighter", "up": {"str": 2}}, false)
	ok(y + ": ASI after reading at 18: " + ("reaches 22 in 2014" if y == "2014" else "stops at 20 in 2024"), int(Rules.own_scores(f).str) == (22 if y == "2014" else 20), Rules.own_scores(f))

	# On the level-up window itself, tapping Up_str twice at STR 20 after a book works in 2014 and stops in 2024.
	var f2: Dictionary = Maker.make({"year": y, "class": "Fighter", "level": 3})
	f2.abilities["str"] = {"base": 18, "bonus": 0, "override": null}
	f2["modifiers"] = (f2.modifiers as Array).filter(func(m): return str(m.get("subType", "")) != "strength-score")
	Play.read_book(f2, add(f2, "Manual of Gainful Exercise", false))
	var sh = await sheet_of(f2)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _frames()
	var chip: Control = root.find_child("Up_str", true, false)
	tap(chip)
	await _frames()
	chip = root.find_child("Up_str", true, false)
	tap(chip)
	await _frames()
	var shown := str((root.find_child("Up_str", true, false) as Control).find_children("*", "Label", true, false)[0].text)
	ok(y + ": level-up window chip after a book: " + shown, shown.contains("→ 22") == (y == "2014"), shown)
	for n in root.get_children():
		if n != sh and n is Control:
			n.queue_free()
	sh.queue_free()
	await _frames()

	# Worn items that say "to a maximum of 20" (Belt of Dwarvenkind) and "Set by" (Gauntlets of Ogre Power).
	var w := hero("Fighter", 5, [], y)
	w.abilities["con"] = {"base": 18, "bonus": 0, "override": null}
	w.abilities["str"] = {"base": 16, "bonus": 0, "override": null}
	add(w, "Belt of Dwarvenkind")
	var gaunt := add(w, "Gauntlets of Ogre Power")
	Play.read_book(w, add(w, "Manual of Bodily Health", false))
	var con1 := int(Rules.compute(w).abilities.con.score)
	Play.read_book(w, add(w, "Manual of Bodily Health", false))
	var con2 := int(Rules.compute(w).abilities.con.score)
	Play.read_book(w, add(w, "Manual of Gainful Exercise", false))
	var str_on := int(Rules.compute(w).abilities.str.score)
	Play.set_equipped(w, gaunt, false)
	var str_off := int(Rules.compute(w).abilities.str.score)
	ok(y + ": Belt of Dwarvenkind still stops at 20; a second manual reaches 22", con1 == 20 and con2 == 22, [con1, con2])
	ok(y + ": Gauntlets of Ogre Power keep 19 while worn, 18 of your own when off", str_on == 19 and str_off == 18, [str_on, str_off])

	# Refresh from D&D Beyond keeps the read book and its +2, and doesn't double if D&D Beyond raised the score since.
	var ddb := hero("Wizard", 5, [], y)
	ddb.abilities["int"] = {"base": 18, "bonus": 0, "override": null}
	var fresh := ddb.duplicate(true)
	ddb.items.append({"id": "ddb-tome", "name": "Tome of Clear Thought", "type": "Wondrous Item", "rarity": "very rare", "magic": true, "quantity": 1, "weight": 5})
	fresh.items.append({"id": "ddb-tome", "name": "Tome of Clear Thought", "type": "Wondrous Item", "rarity": "very rare", "magic": true, "quantity": 1, "weight": 5})
	ddb["ddbBase"] = {"items": {"ddb-tome": {"equipped": false, "attuned": false, "quantity": 1, "used": 0, "containerId": null}}}
	fresh["ddbBase"] = ddb.ddbBase.duplicate(true)
	Play.read_book(ddb, "ddb-tome")
	var merged := Refresh.merge(ddb, fresh)
	var fresh_raised := fresh.duplicate(true)
	fresh_raised.abilities["int"]["base"] = 20
	var merged_raised := Refresh.merge(ddb, fresh_raised)
	ok(y + ": Refresh keeps the read tome and its +2, without doubling", int(Rules.compute(merged).abilities["int"].score) == 20
		and U.truthy(Play.item(merged, "ddb-tome").get("read")) and int(Rules.compute(merged_raised).abilities["int"].score) == 20, [Rules.compute(merged).abilities["int"], Rules.compute(merged_raised).abilities["int"]])

func _card_ui(y: String) -> void:
	var net = Net.get_net(self)
	var me := hero("Wizard", 5, [], y)
	me.abilities["int"] = {"base": 18, "bonus": 0, "override": null}
	var tome := add(me, "Tome of Clear Thought", false)
	var sh = await sheet_of(me)
	net.fight = {"on": true, "id": "f1", "round": 1, "list": [{"id": "eri", "name": "Eri", "dev": net.my_id()}]}
	sh._item_pop(tome)
	await _frames()
	var fight_words := root.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	ok(y + ": item card hides Read it during a fight", not fight_words.has("Read it") and fight_words.any(func(s): return s.contains("not during a fight")), fight_words)
	sh._close_pop()
	await _frames()
	net.fight = {}
	sh.said = ""
	sh._item_pop(tome)
	await _frames()
	var btn_lbls := root.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Read it")
	ok(y + ": item card offers Read it outside a fight", btn_lbls.size() == 1)
	if btn_lbls.size():
		tap(_up(btn_lbls[0]))
		await _frames(4)
	sh._item_pop(tome)
	await _frames()
	var after_words := root.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	var told := " ".join(after_words)
	ok(y + ": tapping Read it raises INT to 20, says century, and offers it no more", int(Rules.compute(me).abilities["int"].score) == 20
		and told.contains("Intelligence 18 → 20") and told.contains("century") and not after_words.has("Read it"), after_words)
	sh._close_pop()
	await _frames()
	var undo := root.find_child("ToastUndo", true, false)
	ok(y + ": its message has Undo, and it takes the +2 back", undo != null)
	if undo != null:
		tap(undo)
		await _frames(4)
	sh._item_pop(tome)
	await _frames()
	ok(y + ": after Undo the book can be read again", int(Rules.compute(me).abilities["int"].score) == 18
		and root.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "Read it"), Rules.compute(me).abilities["int"])
	sh._close_pop()
	sh.queue_free()
	await _frames()
