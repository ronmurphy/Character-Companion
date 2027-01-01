# Magic items' own powers in play (core/item_spells.gd POWERS, item_play.gd, item_rules.gd, ui/sheet.gd): what was
# left of section 13 after its first round (docs/srd/13-magic-items.md, 2026-12-25).
# With tests/magic_items_check.gd's helpers. Through tests/all.sh (item_powers): its own settings. -- OUT_DIR
extends "res://tests/magic_items_check.gd"

const POWER_CHECKS := 150

const SaveEdge := preload("res://core/save_edge.gd")

var Sub := GDScript.new()

func _run() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar horn := 0\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\treturn [str(horn), horn] if expr == \"1d100\" else _roll_text(expr)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	for y in ["2014", "2024"]:
		await _powers(y)
		await _staffs(y)
		await _weapons(y)
		await _saved(y)
		await _kept(y)
	if ran != POWER_CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or POWER_CHECKS is old)" % [ran, POWER_CHECKS])
		failed += 1
	print("item_powers: %d failed" % failed)
	quit(1 if failed else 0)

func sheet_of(me: Dictionary) -> Node:
	var net = Net.get_net(self)
	table_of(net, me)
	net.map_in = true
	net.lock_off = true
	var sh = Sub.new().setup(me)
	root.add_child(sh)
	await _frames()
	return sh

# The item's power, used: the "who's in it?" card answered as it comes, all ticked. The attacks sent to the DM.
func use(sh: Node, me: Dictionary, spell: String, n := 1) -> Array:
	var net = Net.get_net(self)
	sent(net)
	sh.said = ""
	sh.cast_from_item(opt(me, spell), n)
	for k in 60:
		await process_frame
		for c in root.get_children():
			if c is Control and c.get("_modal") == true and not c.is_queued_for_deletion() and c.get("_cast") != null:
				await _frames(3)
				tap(c._cast)
				await _frames(16)
				return attacks_in(sent(net))
	return attacks_in(sent(net))

func left(me: Dictionary, id: String) -> int:
	return int(Play.item(me, id).charges.used)

func _powers(y: String) -> void:
	var old := y == "2014"
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], y)
	var mace := add(me, "Mace of Terror")
	var ray := add(me, "Wand of Paralysis")
	var ram := add(me, "Ring of the Ram")
	add(me, "Horn of Blasting")
	var sh = await sheet_of(me)
	var r := await use(sh, me, "Wave of Terror")
	ok(y + " Mace of Terror: each creature in 30 ft on the DM's card, a DC 15 Wisdom save or Frightened for a minute; 1 charge", r.size() == 3 and r[0].save_ab == "wis" and int(r[0].dc) == 15
		and r[0].cond == ["Frightened"] and int(r[0].cond_left) == 10 and r[0].save_only and left(me, mace) == 1, [r, Play.item(me, mace).charges])
	ok("…what it may do then, this year's", str(r[0].cond_note).contains("No opportunity attacks") != old and str(r[0].cond_note).contains("30 ft") == old, r[0])
	ok("…and it saves again at the end of each of its turns: the DM gets the line", r[0].get("cond_again") == "WIS save, DC 15" and not str(r[0].cond_note).contains("repeats"), r[0])
	r = await use(sh, me, "Paralyzing Ray")
	ok(y + " Wand of Paralysis: the one aimed at, Constitution or Paralyzed", r.size() == 1 and r[0].to_id == "g1" and r[0].save_ab == "con" and r[0].cond == ["Paralyzed"] and left(me, ray) == 1, r)
	ok("…it saves again at the end of each of its turns", r.size() == 1 and r[0].get("cond_again") == "CON save, DC 15" and str(r[0].get("cond_note", "")) == "", r)
	# The others of Duet's list, 2027-01-01, 2.
	for n in ["Haunting Tune", "Terrify"] + (["Cone of Fear"] if old else []):
		var sc: Dictionary = ItemSpells.power_of(n, y).sc
		ok("…%s too" % n, sc.get("resave", false) == true and int(sc.turns) == 10 and not str(sc.get("note", "")).contains("repeats"), sc)
	ok("…no more than 3 at once", ItemSpells.most(opt(me, "Ram's Head")) == 3)
	for i in 20:  # (a natural 1 sends nothing)
		seed(i)
		Play.set_charges_used(me, ram, 0)
		r = await use(sh, me, "Ram's Head", 3)
		if r.size():
			break
	ok(y + " Ring of the Ram, 3 charges: d20 + 7, 6d10 force, pushed 15 ft", r.size() == 1 and int(r[0].roll) == int(r[0].rolls[1].d) + 7 and str(r[0].rolls[-1].t).contains("6d10") and r[0].type == "force"
		and r[0].fail == "pushed 15 ft away from you" and left(me, ram) == 3, r)
	ok("…none of them a spell cast on your turn (the one-spell rules)", net.my_turn().get("spells", []).is_empty() and not net.my_turn().has("spell"), net.my_turn())
	sh.horn = 21
	r = await use(sh, me, "Thunderous Blast", 0)
	ok(y + " Horn of Blasting: a cone, thunder, half on a save, Deafened", r.size() == 2 and r[0].half and r[0].cond == ["Deafened"] and int(r[0].dc) == 15 and str(r[0].rolls[-1].t).contains("5d6" if old else "5d8"), r)
	ok("…21 on the d100: the horn holds", sh.said.contains("It holds") and not opt(me, "Thunderous Blast").is_empty(), sh.said)
	net.combat_log.clear()
	sh.horn = 20
	await use(sh, me, "Thunderous Blast", 0)
	var hurt: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "hit" and str(e.get("to", "")) == "Eri")
	ok("…20: it explodes, 10d6 %s to you, and it's gone" % ("fire" if old else "force"), hurt.size() == 1 and int(hurt[0].dmg) >= 10 and hurt[0].type == ("fire" if old else "force") and opt(me, "Thunderous Blast").is_empty(), hurt)
	sh.queue_free()

	# Beads, a talisman, the Wand of Fear, a rod.
	me = hero("Barbarian", 5, [], y)
	var neck := add(me, "Necklace of Fireballs")
	Play.item(me, neck)["charges"] = {"max": 6, "used": 0}
	add(me, "Talisman of Pure Good")
	add(me, "Rod of Rulership")
	sh = await sheet_of(me)
	Effects.set_on(me, "Rage", true)
	r = await use(sh, me, "Fireball", 3)
	ok(y + " Necklace of Fireballs, three beads, thrown while raging: 10d6 fire, a DC 15 Dexterity save, three beads fewer", r.size() == 3 and r[0].save_ab == "dex" and int(r[0].dc) == 15 and r[0].half and str(r[0].rolls[-1].t).contains("10d6")
		and left(me, neck) == 3, [r, Play.item(me, neck).charges])
	ok("…thrown 60 ft, not cast: 150 ft is the spell's", int(opt(me, "Fireball").sp.range.feet) == 60 and opt(me, "Fireball").sp.power == true)
	ok("…%s at once" % ("as many as it has" if old else "no more than 12d6: five"), ItemSpells.most(opt(me, "Fireball").merged({"left": 9}, true)) == (9 if old else 5))
	r = await use(sh, me, "Flaming Fissure" if old else "Pure Rebuke")
	ok(y + " Talisman of Pure Good: a DC 20 Dexterity save, or destroyed", r.size() == 1 and r[0].save_ab == "dex" and int(r[0].dc) == 20 and str(r[0].fail).contains("destroyed"), r)
	ok("…a fiend's save", SaveEdge.kind("Pure Rebuke", y).get("dis", []) == ([] if old else ["fiend", "undead"]))
	r = await use(sh, me, "Command Obedience", 0)  # (no charges: as ui/sheet.gd asks for it)
	ok("Rod of Rulership: each a DC 15 Wisdom save, or Charmed", r.size() > 0 and r.all(func(x): return x.save_ab == "wis" and int(x.dc) == 15 and x.cond == ["Charmed"]), r)
	ok("…once a dawn", int(me.state.itemDawn.get(str(opt(me, "Command Obedience").key), 0)) == 1 and (await use(sh, me, "Command Obedience", 0)).is_empty(), me.state.get("itemDawn"))
	sh.queue_free()
	me = hero("Wizard", 5, [], y)
	add(me, "Wand of Fear")
	ok(y + " Wand of Fear: %s" % ("its cone, 2 charges" if old else "the spells only"), opt(me, "Cone of Fear").is_empty() != old and (not old or int(opt(me, "Cone of Fear").cost) == 2 and int(opt(me, "Cone of Fear").sp.range.aoeValue) == 60))

	if not old:
		ok("…its Fear is a 60-foot cone, the spell's own 30", int(load("res://core/area.gd").of_spell(opt(me, "Fear").sp).size) == 60 and int(load("res://core/srd_spells.gd").find("Fear", y).range.aoeValue) == 30, opt(me, "Fear").sp.range)
	# What an item casts on you alone asks nobody for a save (Duet's list, 2027-01-01, 1).
	add(me, "Boots of Levitation")
	add(me, "Cloak of the Bat")
	sh = await sheet_of(me)
	for n in ["Levitate", "Polymorph"]:
		r = await use(sh, me, n, 0)
		ok("…%s on yourself, a goblin aimed at: cast, and the goblin isn't asked" % n, r.is_empty() and sh.said.contains(n) and not sh.said.contains("failed"), [r, sh.said])
	sh.queue_free()

	# On a weapon: poison waiting for a hit; a javelin that's a bolt.
	me = hero("Fighter", 5, [], y)
	var dag := add(me, "Dagger of Venom")
	var jav := add(me, "Javelin of Lightning")
	sh = await sheet_of(me)
	ok(y + " Dagger of Venom, no poison on it: nothing said of one", not atk(me, "Dagger of Venom").has("riders"), atk(me, "Dagger of Venom").get("riders"))
	ok("…%s to coat it" % ("an action" if old else "a bonus action"), ItemPlay.switches(me)[0].e.on == ("action" if old else "bonus") and ItemPlay.set_switch(me, Play.item(me, dag), true) == "")
	var swing := func(n: String) -> Array:
		for i in 40:
			seed(300 + i)
			sent(net)
			await sh.rail_attack(atk(me, n))
			var a := attacks_in(sent(net))
			if a.size() and not a[0].get("nat1", false):
				return a
		return []
	var said := func(n: String, id: String, miss: bool):
		net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % n, "to": "Goblin", "by_dev": net.device_id(), "miss": miss, "down": false, "undone": false, "taken": 0 if miss else 6})
		net.combat_changed.emit()
	await swing.call("Dagger of Venom")
	said.call("Dagger of Venom", "d1" + y, true)
	await _frames(12)
	ok("…a miss: still on the blade", attacks_in(sent(net)).is_empty() and ItemPlay.is_on(me, dag))
	await swing.call("Dagger of Venom")
	said.call("Dagger of Venom", "d2" + y, false)
	await _frames(12)
	r = attacks_in(sent(net))
	ok("…a hit: 2d10 poison and Poisoned, all of it on a DC 15 Constitution save; the blade is clean", r.size() == 1 and r[0].save and r[0].save_ab == "con" and int(r[0].dc) == 15 and not r[0].half and int(r[0].dmg) >= 2
		and r[0].type == "poison" and r[0].cond == ["Poisoned"] and int(r[0].cond_left) == 10 and not ItemPlay.is_on(me, dag), r)
	ok("…once a dawn", ItemPlay.set_switch(me, Play.item(me, dag), true).contains("dawn") and not ItemPlay.is_on(me, dag))
	Play.long_rest(me)
	ok("…a long rest brings it back", ItemPlay.set_switch(me, Play.item(me, dag), true) == "")
	ok(y + " Javelin of Lightning in hand: no lightning of its own", not atk(me, "Javelin of Lightning").has("riders"))
	net.turn = {}
	r = await use(sh, me, "Bolt of Lightning", 0)
	ok(y + " …hurled: a line, 4d6 lightning, DC 13 Dexterity, %s" % ("not the one it's thrown at" if old else "the target too"), r.map(func(x): return x.to_id) == (["g3"] if old else ["g1", "g3"]) and int(r[0].dc) == 13 and r[0].half
		and str(r[0].rolls[-1].t).contains("4d6"), r)
	ok("…%s" % ("then its own throw: 4d6 more on the hit" if old else "in place of one attack"), ItemPlay.is_on(me, jav) == old and int(net.my_turn().get("attacks", 0)) == (0 if old else 1) and not net.my_turn().get("action", false), net.my_turn())
	if old:
		r = await swing.call("Javelin of Lightning")
		ok("…that throw carries it, and the bolt is over", r.size() == 1 and str(r[0].get("rolls", [])).contains("4d6") and not ItemPlay.is_on(me, jav), r)
	else:
		sh.item_switch(jav, true)
		ok("…lightning instead of piercing, when they say so", str(atk(me, "Javelin of Lightning").damage).ends_with("Lightning"), atk(me, "Javelin of Lightning").damage)
	ok("…once a dawn", int(opt(me, "Bolt of Lightning").left) == 0)
	# Drunk by mistake.
	var pot := add(me, "Potion of Poison", false)
	net.combat_log.clear()
	sh.said = ""
	sh._item_pop(pot)
	sh._use_item(false)
	await _frames()
	var h: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "hit")
	ok(y + " Potion of Poison: %s poison to you, and a DC 13 Constitution save of yours" % ("3d6" if old else "4d6"), h.size() == 2 and h[0].type == "poison" and int(h[0].dmg) >= (3 if old else 4) and sh.said.contains("3d6" if old else "4d6")
		and h[1].save_ab == "con" and int(h[1].dc) == 13 and h.all(func(e): return e.to == "Eri"), [h, sh.said])
	sh.queue_free()
	await _frames()

# ---------- staffs and the rod as weapons ----------

func _staffs(y: String) -> void:
	var old := y == "2014"
	var c := hero("Wizard", 5, [], y)
	for n in ["Charming", "Withering", "Fire", "Frost", "Healing", "Swarming Insects", "the Python"]:
		add(c, "Staff of " + n)
	var got: Array = Rules.compute(c).attacks.map(func(a): return str(a.name)).filter(func(n): return n.begins_with("Staff"))
	ok(y + " staffs that are a quarterstaff: %s" % ("Charming and Withering say so" if old else "all of them"), got.size() == (2 if old else 7), got)
	ok("…1d6, or 1d8 in two hands", str(atk(c, "Staff of Withering").damage).begins_with("1d8"), atk(c, "Staff of Withering"))
	c = hero("Fighter", 5, [], y)
	add(c, "Rod of Lordly Might")
	ok(y + " Rod of Lordly Might: a +3 mace", int(atk(c, "Rod of Lordly Might").get("toHit", 0)) == 9 and str(atk(c, "Rod of Lordly Might").damage).begins_with("1d6+6") and not atk(c, "Rod of Lordly Might").has("riders"), atk(c, "Rod of Lordly Might"))
	var sh = await sheet_of(c)
	var rod: String = str(c.items[-1].id)
	sh.item_switch(rod, true)
	await _frames()
	var ask := _labels(_label("Rod of Lordly Might · which button?").get_parent())
	tap(_up(ask.filter(func(l): return l.text == "Battleaxe")[0]))
	await _frames(8)
	var now := atk(c, "Rod of Lordly Might")
	ok("…a button, a bonus action: a +3 battleaxe", ItemPlay.switches(c)[0].e.on == "bonus" and int(now.toHit) == 9 and str(now.damage).contains("+6 Slashing") and not now.has("riders"), now)
	for x in ItemPlay.records(c):
		x["form"] = "Longsword"
	now = atk(c, "Rod of Lordly Might")
	ok("…the fiery blade: 2d6 fire, no +3", int(now.toHit) == 6 and str(now.damage).contains("+3 Slashing") and now.riders.map(func(x): return [x.dice, x.type]) == [["2d6", "fire"]], now)
	sh.item_switch(rod, false)
	ok("…pressed again: a mace", str(atk(c, "Rod of Lordly Might").damage).begins_with("1d6+6"))
	sh.queue_free()

# ---------- weapons and shields ----------

func hit_on(n: String, me: Dictionary, sh: Node) -> Dictionary:
	var net = Net.get_net(self)
	for i in 40:
		seed(700 + i)
		sent(net)
		net.turn = {}
		await sh.rail_attack(atk(me, n))
		var a := attacks_in(sent(net))
		if a.size() and not a[0].get("nat1", false):
			return a[0]
	return {}

func _weapons(y: String) -> void:
	var old := y == "2014"
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], y)
	add(me, "Scimitar of Speed")
	var dance := "Dancing Sword (Longsword)" if old else str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Dancing "))[0].name)
	var ds := add(me, dance)
	var sh = await sheet_of(me)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	ui.set_character(me, "obsidian")
	await _frames()
	var rows := func() -> Array: return ui._bonus_opts().filter(func(e): return str(e.kind) == "item_atk")
	ok(y + " Scimitar of Speed and Dancing Sword: an attack each in the Bonus list", rows.call().size() == 2 and rows.call().all(func(e): return e.group == "Attacks" and e.ok), rows.call())
	ok("…the sword flies: 35 ft away is near enough, the scimitar 5", rows.call().map(func(e): return load("res://ui/target_pick.gd").attack_reach(e.attack)) == [5, 35])
	net.lock_off = false
	net.turn = {}
	sent(net)
	ui._bonus_do(rows.call()[0], "Attack")
	await _frames(12)
	ok("…made: the bonus action, no attack of the Action", net.my_turn().get("bonus", false) and int(net.my_turn().get("attacks", 0)) == 0, net.my_turn())
	net.lock_off = true
	Play.set_attuned(me, ds, false)
	ok("…not attuned: it doesn't dance", rows.call().size() == 1)
	ui.queue_free()
	sh.queue_free()

	# The Oathbow.
	me = hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], y)
	var bn := "Oathbow" if old else "Oathbow (Longbow)"
	var bow := add(me, bn)
	sh = await sheet_of(me)
	ok(y + " Oathbow, nobody sworn yet: no advantage", not str(sh._target_fx(atk(me, bn)).get("adv", [])).contains("sworn"))
	sh.item_switch(bow, true)
	ok("…sworn: the one aimed at", str(ItemPlay.sworn(me).get("who", "")) == "g1" and sh.said.contains("Goblin is your sworn enemy"), sh.said)
	ok("…advantage on it, disadvantage with other weapons", str(sh._target_fx(atk(me, bn)).get("adv", [])).contains("sworn") and str(sh._target_fx(atk(me, "Longsword")).get("dis", [])).contains("Oathbow"),
		[sh._target_fx(atk(me, bn)), sh._target_fx(atk(me, "Longsword"))])
	me.maps[0].tokens[1]["c"] = 28  # 115 ft, the bow's long range is past 150: move the reach instead
	me.maps[0]["grid"]["feet"] = 10
	ok("…no disadvantage at long range", not str(sh._target_fx(atk(me, bn)).get("dis", [])).contains("normal range"), sh._target_fx(atk(me, bn)))
	me.maps[0].tokens[1]["c"] = 6
	me.maps[0].grid.erase("feet")
	var r := await hit_on(bn, me, sh)
	ok("…3d6 piercing sent with the hit, no cover but total", str(r.get("rolls", [])).contains("3d6") and not str(r.rolls[-1].t).contains("sworn enemy") and int(r.get("no_cover", 0)) == 5, r)
	me.maps[0].tokens[0]["target"] = "g2"
	r = await hit_on(bn, me, sh)
	ok("…not on another", not str(r.get("rolls", [])).contains("3d6") and int(r.get("no_cover", 0)) == 0 and not str(sh._target_fx(atk(me, bn)).get("adv", [])).contains("sworn"), r)
	ItemPlay.rest(me, true)
	ok("…a night's rest doesn't end it", not ItemPlay.sworn(me).is_empty())
	me.maps[0].tokens[1]["hp"] = 0
	ok("…dead: the other weapons are free", not str(sh._target_fx(atk(me, "Longsword")).get("dis", [])).contains(bn))
	sh.queue_free()

	# A Dwarven Thrower past its reach; a Vorpal Sword.
	me = hero("Fighter", 5, [], y)
	add(me, "Dwarven Thrower")
	var vs := str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Vorpal"))[0].name)
	add(me, vs)
	sh = await sheet_of(me)
	r = await hit_on("Dwarven Thrower", me, sh)
	var close := r
	me.maps[0].tokens[1]["c"] = 8
	r = await hit_on("Dwarven Thrower", me, sh)
	ok(y + " Dwarven Thrower thrown: its 1d8 goes with the damage", not str(r.get("rolls", [])).contains("if thrown") and int(r.dmg) >= 6 + 1 + 1 and str(r.rolls[-1].t).contains("Dwarven Thrower") and str(close.rolls[-1].t).contains("if thrown"), [close, r])
	me.maps[0].tokens[1]["c"] = 6
	r = await hit_on(vs, me, sh)
	ok(y + " Vorpal Sword: past a resistance to slashing", r.get("past") == "slashing" and Monsters.after_defences({"resist": "fire, slashing", "past": "slashing"}, 10, "slashing")[0] == 10
		and Monsters.after_defences({"resist": "fire, slashing"}, 10, "slashing")[0] == 5 and Monsters.after_defences({"resist": "fire, slashing", "past": "slashing"}, 10, "fire")[0] == 5, r)
	sh.queue_free()

	# …on the DM's card: a swarm of rats resists slashing, both years.
	net.role = "host"
	net.table_tokens()[1].merge({"art": "swarm-of-rats", "name": "Rats", "ed": y, "hp": 60, "hp_max": 60, "ac": 5}, true)
	var cards := []
	for past in ["", "slashing"]:
		HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": vs, "dmg": 10, "type": "slashing", "roll": 30, "nofx": true, "wm": "magic", "past": past}, net)
		await _frames()
		for x in root.get_node("HitCards/Box").get_children():
			if x.has_meta("s"):  # (another kind of card may be up too)
				cards.append(int(x.get_meta("s").applied))
			x.free()
	ok("…on the DM's card: all 10 of it, where another sword does 5", cards == [5, 10], cards)
	net.role = "guest"

	# Shields.
	me = hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})], y)
	var an := add(me, "Animated Shield")
	ok(y + " Animated Shield in hand: a longsword in one hand", int(atk(me, "Longsword").hands) == 1)
	ItemPlay.set_switch(me, Play.item(me, an), true)
	ok("…hovering: both hands free, and its AC still there", int(atk(me, "Longsword").hands) == 2 and Rules.compute(me).armorClass.parts.any(func(p): return str(p.label).begins_with("Animated Shield")), Rules.compute(me).armorClass)
	if old:
		me = hero("Fighter", 5, [weapon("Scimitar", "1d6", "Slashing"), weapon("Shortsword", "1d6", "Piercing")], y, {"features": [{"name": "Dueling"}]})
		an = add(me, "Animated Shield")
		var one: bool = str(atk(me, "Scimitar").damage).contains("+5")
		ItemPlay.set_switch(me, Play.item(me, an), true)
		ok("…a sword in each hand then: no Dueling", one and not str(atk(me, "Scimitar").damage).contains("+5"), atk(me, "Scimitar").damage)
	me = hero("Fighter", 5, [], y)
	add(me, "Shield of Missile Attraction")
	table_of(net, me)
	var hurt := func(kind: String, type: String) -> int:
		me.state["damage"] = 0
		net.take_hit({"id": "sm" + kind + type + y, "from": "Bandit", "attack": "Light Crossbow", "dmg": 10, "type": type, "roll": 30, "kind": kind})
		return int(U.num(me.state.get("damage")))
	ok(y + " Shield of Missile Attraction: half of a ranged weapon's damage, all of a sword's and a fire bolt's", [hurt.call("ranged", "piercing"), hurt.call("melee", "piercing"), hurt.call("ranged", "fire")] == [5, 10, 10])
	await _frames()

# ---------- a failed save, a missile ----------

func _saved(y: String) -> void:
	var Again := load("res://core/again.gd")
	var c := hero("Rogue", 5, [], y)
	var ring := add(c, "Ring of Evasion")
	var beetle := add(c, "Scarab of Protection")
	var q := {"kind": "save", "ab": "dex", "d": 3, "bonus": 2, "dc": 15}
	var ids := func(x: Dictionary) -> Array: return Again.options(c, x).map(func(o): return o.id)
	ok(y + " a failed DEX save: the Ring of Evasion and the Scarab", ids.call(q) == ["Ring of Evasion", "Scarab of Protection"], ids.call(q))
	ok("…a WIS save: only the Scarab; one that's made: neither", ids.call(q.merged({"ab": "wis"}, true)) == ["Scarab of Protection"] and ids.call(q.merged({"d": 19}, true)).is_empty())
	# On the save card, to the damage.
	var net = Net.get_net(self)
	table_of(net, c)
	net.lock_off = true
	net.reaction_used = false
	var card = load("res://ui/save_ask.gd").new().setup(Themes.get_theme("obsidian"), c, {"dc": 15, "attack": "Fireball", "from": "Mage"}, "dex", 2, self)
	root.add_child(card)
	await _frames()
	var got := []
	card.done.connect(func(x): got.append(x))
	card._finish({"n": 3, "how": ""})
	await _frames(8)
	tap(_up(root.find_child("Again_Ring of Evasion", true, false)))
	await _frames(12)
	ok("…on the save's own card: a charge and the reaction, and it's made", got.size() == 1 and got[0].get("made", false) and left(c, ring) == 1 and net.reaction_used, [got, Play.item(c, ring).charges, net.reaction_used])
	var h := {"id": "ev" + y, "from": "Mage", "attack": "Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 15, "save_d": 3, "save_sure": true}
	net.take_hit(h)
	ok("…half the damage, as on a success", int(U.num(c.state.get("damage"))) == 10 and str(h.save_said).contains("made it"), [c.state.get("damage"), h.get("save_said")])
	Again.spend(c, Again.has(c, "save").filter(func(o): return o.id == "Scarab of Protection")[0])
	ok("Scarab: a charge", int(Play.item(c, beetle).charges.used) == 1 and int(Play.item(c, beetle).quantity) == 1)
	Play.item(c, beetle).charges["used"] = 11
	Again.spend(c, Again.has(c, "save").filter(func(o): return o.id == "Scarab of Protection")[0])
	ok("…its last: it's dust", int(Play.item(c, beetle).quantity) == 0 and Again.has(c, "save").filter(func(o): return o.id == "Scarab of Protection").is_empty())
	net.reaction_used = false
	# The gloves.
	var Reactions = load("res://core/reactions.gd")
	c = hero("Fighter", 5, [], y)
	add(c, "Gloves of Missile Snaring")
	var shot := {"id": "g" + y, "attack": "Longbow", "dmg": 12, "taken": 12, "type": "piercing", "roll": 20, "ac": 15, "kind": "ranged"}
	var of := func(x: Dictionary) -> Array: return Reactions.for_hit(c, str(x.type), x).filter(func(r): return r.name == "Gloves of Missile Snaring")
	ok(y + " Gloves of Missile Snaring: offered on an arrow, not on a sword, a fire bolt or a save", of.call(shot).size() == 1 and of.call(shot.merged({"kind": "melee"}, true)).is_empty()
		and of.call(shot.merged({"type": "fire"}, true)).is_empty() and of.call(shot.merged({"save_ab": "dex"}, true)).is_empty())
	var back := []
	for i in 30:
		back.append(int(Reactions.use(c, of.call(shot)[0], shot).back))
	ok("…1d10 + 2 less", back.min() >= 3 and back.max() <= 12, back)

# ---------- a slot, an oil ----------

func _kept(y: String) -> void:
	var old := y == "2014"
	var SlotsBack = load("res://core/slots_back.gd")
	var c := hero("Wizard", 9, [weapon("Longsword", "1d8", "Slashing"), weapon("Mace", "1d6", "Bludgeoning")], y, {"spellSlots": {"standard": range(1, 6).map(func(k): return {"level": k, "max": 3, "used": 1 if k in [2, 5] else 0})}})
	add(c, "Pearl of Power")
	var sh = await sheet_of(c)
	var slot := func(k: int) -> Array: return Play.trackers(c).filter(func(tr): return str(tr.key) == "slot:%d" % k).map(func(tr): return int(tr.max) - int(tr.used))
	await sh.cast_from_item(opt(c, "Regain a Slot"), 0)
	ok(y + " Pearl of Power: %s" % ("the level 5 slot spent comes back as a level 3" if old else "the level 2 slot back, not the level 5"), [slot.call(2), slot.call(3), slot.call(5)] == ([[2], [4], [2]] if old else [[3], [3], [2]]), [slot.call(2), slot.call(3), slot.call(5)])
	ok("…once a dawn, with the action", ItemSpells.why_not(c, opt(c, "Regain a Slot")) != "" and Net.get_net(self).my_turn().get("action", false), Net.get_net(self).my_turn())
	var all := hero("Wizard", 5, [], y, {"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}]}})
	ok("…no slot spent: nothing", SlotsBack.pearl(all) == "")
	# The oil, put on the longsword (a mace can't have it).
	var oil := add(c, "Oil of Sharpness", false)
	var was: int = atk(c, "Longsword").toHit
	sh.drink_item(oil)
	await _frames()
	var ask := _labels(_label("Oil of Sharpness · which weapon?").get_parent())
	ok(y + " Oil of Sharpness: asks which weapon, one that cuts or pierces", ask.any(func(l): return l.text == "Longsword") and not ask.any(func(l): return l.text == "Mace"), ask.map(func(l): return l.text))
	tap(_up(ask.filter(func(l): return l.text == "Longsword")[0]))
	await _frames(8)
	var now := atk(c, "Longsword" if old else "Longsword, +3")
	ok("…+3 to hit and damage, magical%s" % (" for an hour" if old else ", for good"), int(now.get("toHit", 0)) == was + 3 and str(now.damage).contains("+6") and now.stuff == "magic" and int(Play.item(c, oil).quantity) == 0, now)
	ItemPlay.rest(c, false)
	ok("…" + ("gone after it" if old else "still there"), int(atk(c, "Longsword").get("toHit", 0)) == was if old else int(atk(c, "Longsword, +3").get("toHit", 0)) == was + 3)
	sh.queue_free()
	await _frames()
