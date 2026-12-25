# Magic items' own powers in play (core/item_spells.gd POWERS, item_play.gd, item_rules.gd, ui/sheet.gd): what was
# left of section 13 after its first round (docs/srd/13-magic-items.md, 2026-12-25).
# With tests/magic_items_check.gd's helpers. Through tests/all.sh (item_powers): its own settings. -- OUT_DIR
extends "res://tests/magic_items_check.gd"

const POWER_CHECKS := 56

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
	r = await use(sh, me, "Paralyzing Ray")
	ok(y + " Wand of Paralysis: the one aimed at, Constitution or Paralyzed", r.size() == 1 and r[0].to_id == "g1" and r[0].save_ab == "con" and r[0].cond == ["Paralyzed"] and left(me, ray) == 1, r)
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
	ok("Rod of Rulership: once a dawn", (await use(sh, me, "Command Obedience")).all(func(x): return x.cond == ["Charmed"]) and int(opt(me, "Command Obedience").left) == 0, opt(me, "Command Obedience"))
	sh.queue_free()
	me = hero("Wizard", 5, [], y)
	add(me, "Wand of Fear")
	ok(y + " Wand of Fear: %s" % ("its cone, 2 charges" if old else "the spells only"), opt(me, "Cone of Fear").is_empty() != old and (not old or int(opt(me, "Cone of Fear").cost) == 2 and int(opt(me, "Cone of Fear").sp.range.aoeValue) == 60))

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
