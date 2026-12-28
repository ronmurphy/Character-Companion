# Three rules of 2026-12-28, from "Sometimes" in docs/srd-index.md: who may attune to a magic item (core/attune.gd,
# ui/sheet.gd's item card, core/agent_desk.gd); Dust of Disappearance on everyone near (ui/sheet.gd _dust_use); 2024's
# Chromatic Orb leaping when two of its dice match (ui/sheet.gd _orb_leaps).
# With tests/everyday_check.gd's helpers. Through tests/all.sh (attune_leap): its own settings.
extends "res://tests/everyday_check.gd"

const Attune := preload("res://core/attune.gd")
const SRD := preload("res://core/srd_items.gd")
const GearUse := preload("res://core/gear_use.gd")
const THREE := 61

func _run() -> void:
	_who_may()
	_words_in()
	await _on_the_card()
	_assistant()
	await _dust()
	_pairs()
	await _leaps()
	await _cast_leaps()
	if ran != THREE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THREE is old)" % [ran, THREE])
		failed += 1
	print("attune_leap: %d failed" % failed)
	quit(1 if failed else 0)

func _texts(n: Node) -> Array:
	return [] if n == null else n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion()).map(func(l): return str(l.text))

func _says(words: String) -> bool:
	return _texts(root).any(func(x): return str(x).contains(words))

func _press(words: String) -> void:
	var l := root.find_children("*", "Label", true, false).filter(func(x): return x.text == words and x.is_visible_in_tree() and not x.is_queued_for_deletion())
	ok("there to tap: " + words, l.size() > 0, _texts(root).slice(-14))
	if l.size():
		tap(_up(l[-1]))
	await _frames(4)

# ---------- who may attune ----------

static func who(cls: String, y: String, more := {}) -> Dictionary:
	return hero(cls, 5, [], y, more)

static func thing(n: String, y: String) -> Dictionary:
	return SRD.find(n, y).duplicate(true)

func _can(ch: Dictionary, n: String) -> bool:
	return Attune.why_not(ch, thing(n, str(ch.meta.rules))) == ""

func _who_may() -> void:
	for y in ["2014", "2024"]:
		var lost := []
		for e in SRD.all(y):
			var by := str(e.get("attuneBy", ""))
			# A character who is none of them: a Commoner, no alignment named. "at night" and an alignment say so themselves.
			if by != "" and Attune.why_not(who("Commoner", y, {"identity": {"name": "Eri", "alignment": "Neutral", "species": "Human"}}), e) == "":
				lost.append([e.name, by])
		ok(y + " every item that names who may attune is understood", lost.is_empty(), lost)
		ok("…a Holy Avenger: a paladin, not a fighter", _can(who("Paladin", y), "Holy Avenger (Longsword)") and not _can(who("Fighter", y), "Holy Avenger (Longsword)"))
		ok("…and says for whom", Attune.why_not(who("Fighter", y), thing("Holy Avenger (Longsword)", y)) == "The rules keep it for a paladin.", Attune.why_not(who("Fighter", y), thing("Holy Avenger (Longsword)", y)))
		ok("…a Staff of Fire: a druid, not a cleric", _can(who("Druid", y), "Staff of Fire") and not _can(who("Cleric", y), "Staff of Fire"))
		ok("…a Pearl of Power, a spellcaster's: a wizard, not a fighter", _can(who("Wizard", y), "Pearl of Power") and not _can(who("Fighter", y), "Pearl of Power"))
		var by_item := who("Fighter", y, {"spells": [{"name": "Fireball", "level": 3, "item": {"id": "w"}}]})
		var by_feat := who("Fighter", y, {"spells": [{"name": "Fire Bolt", "level": 0, "source": "Magic Initiate"}]})
		ok("…a spell from an item doesn't make one, a feat's does", not _can(by_item, "Pearl of Power") and _can(by_feat, "Pearl of Power"))
		ok("…a Dwarven Thrower: a dwarf", _can(who("Fighter", y, {"identity": {"name": "Eri", "species": "Hill Dwarf"}}), "Dwarven Thrower") and not _can(who("Fighter", y), "Dwarven Thrower"))
		ok("…one that's anyone's, and one that needs none", _can(who("Fighter", y), "Cloak of Protection") and _can(who("Fighter", y), "Bag of Holding"))
	var belt := who("Fighter", "2024", {"items": [{"id": "b", "name": "Belt of Dwarvenkind", "attuned": true, "requiresAttunement": true}]})
	ok("2024 …or one attuned to a Belt of Dwarvenkind", _can(belt, "Dwarven Thrower"))
	var good := func(al: String): return _can(who("Fighter", "2014", {"identity": {"name": "Eri", "alignment": al}}), "Talisman of Pure Good")
	ok("2014 a Talisman of Pure Good: good, not evil or neutral; no alignment written: not told", good.call("Lawful Good") and not good.call("Chaotic Evil") and not good.call("Neutral") and good.call(""))
	ok("2014 a Ring of Shooting Stars: outdoors at night", Attune.why_not(who("Fighter", "2014"), thing("Ring of Shooting Stars", "2014")) == "You attune to it outdoors at night.", Attune.why_not(who("Fighter", "2014"), thing("Ring of Shooting Stars", "2014")))
	var thief := who("Rogue", "2014", {"features": [{"name": "Use Magic Device"}]})
	ok("2014 Use Magic Device: any class's, not an alignment's", _can(thief, "Holy Avenger (Longsword)") and not _can(thief.merged({"identity": {"name": "Eri", "alignment": "Neutral"}}, true), "Talisman of Pure Good"))

func _words_in() -> void:
	ok("D&D Beyond's words, tidied", ["Requires Attunement by a Wizard", "a Druid, Sorcerer, Warlock, or Wizard.", "Spellcaster", ""].map(func(w): return Attune.tidy(w))
		== ["by a wizard", "by a druid, sorcerer, warlock, or wizard", "by a spellcaster", ""], ["Requires Attunement by a Wizard", "a Druid, Sorcerer, Warlock, or Wizard.", "Spellcaster", ""].map(func(w): return Attune.tidy(w)))
	ok("an item added before the app kept them: by its name", Attune.who(who("Fighter", "2024"), {"name": "Staff of Fire", "requiresAttunement": true}) == "by a druid, sorcerer, warlock, or wizard")
	ok("one of the DM's own, with nothing said: anyone", Attune.why_not(who("Fighter", "2024"), {"name": "Moon Blade", "requiresAttunement": true}) == "")

func _on_the_card() -> void:
	for y in ["2014", "2024"]:
		var staff := thing("Staff of Fire", y).merged({"id": "sf", "quantity": 1, "equipped": true}, true)
		await at_table(y, [], {"items": [staff], "classes": [{"name": "Fighter", "level": 5, "hitDie": 10}]})
		Net.get_net(self).fight = {}
		sh._item_pop("sf")
		await _frames(4)
		ok(y + " the item's card says who it's for", _says("by a druid, sorcerer, warlock, or wizard"))
		await _press("Attune")
		ok("…the first tap says why, and doesn't attune", _says("The rules keep it for a druid, sorcerer, warlock, or wizard. Tap Attune again if your DM says you can.") and not U.truthy(Play.item(sh.ch, "sf").get("attuned")), _texts(root).slice(-14))
		await _press("Attune")
		ok("…the second does it all the same", U.truthy(Play.item(sh.ch, "sf").get("attuned")))
		sh._close_pop()
	await at_table("2024", [], {"items": [thing("Staff of Fire", "2024").merged({"id": "sf", "quantity": 1, "equipped": true}, true)]})
	Net.get_net(self).fight = {}
	sh._item_pop("sf")
	await _frames(4)
	await _press("Attune")
	ok("a wizard: one tap", U.truthy(Play.item(sh.ch, "sf").get("attuned")))
	sh._close_pop()

func _assistant() -> void:
	var desk = load("res://core/agent_desk.gd").new()
	desk.ch = who("Fighter", "2024", {"items": [thing("Staff of Fire", "2024").merged({"id": "sf", "quantity": 1, "equipped": true}, true)]})
	var no: Dictionary = desk.propose([{"op": "attune", "item": "Staff of Fire"}])
	ok("the assistant: told whose it is", no.get("ok") == false and str(no.get("error", "")) == "attune_who", no)
	ok("…and may propose it with the DM's word", desk.propose([{"op": "attune", "item": "Staff of Fire", "anyway": true}]).get("ok") == true)

# ---------- Dust of Disappearance ----------

func _dust() -> void:
	for y in ["2014", "2024"]:
		var d := thing("Dust of Disappearance", y).merged({"id": "dd", "quantity": 2}, true)
		ok(y + " the dust takes the action", GearUse.turn_of(hero("Fighter", 5, [], y), d, "") == "action", GearUse.turn_of(hero("Fighter", 5, [], y), d, ""))
		await at_table(y, [], {"items": [d]})
		var net = Net.get_net(self)
		net._out.clear()
		sh._dust_use("dd")
		await _frames(6)
		var p := pick_list()
		ok("…who's near is asked first, and nothing's used yet", p != null and int(Play.item(sh.ch, "dd").quantity) == 2)
		if p != null:
			p._finish({"cancel": true})
		await _frames(6)
		ok("…closed: none used", int(Play.item(sh.ch, "dd").quantity) == 2 and ItemPlay.records(sh.ch).is_empty())
		sh._dust_use("dd")
		await _frames(6)
		p = pick_list()
		if p != null:
			p._finish({"to": [{"kind": "player", "id": "holt", "name": "Holt", "dev": "dev2"}]})
		await _frames(10)
		var mine: Array = ItemPlay.records(sh.ch).filter(func(r): return str(r.name) == "Dust of Disappearance")
		ok("…one used, you're Invisible too", int(Play.item(sh.ch, "dd").quantity) == 1 and mine.size() == 1 and "Invisible" in Play.conditions(sh.ch), [mine, Play.conditions(sh.ch)])
		ok("…for 2d4 minutes", mine.size() == 1 and roundi(float(mine[0].get("hours", 0)) * 60.0) in range(2, 9), mine)
		var his: Array = sent(net).filter(func(m): return m.get("t") == "relay" and m.get("to") == "holt" and m.m.get("t") == "buff").map(func(m): return m.m.rec)
		var holt := hero("Fighter", 5, [], y)
		if his.size():
			ItemPlay.add_spell(holt, his[0])
		ok("…and Holt's phone gets it: Invisible there, for as long", his.size() == 1 and "Invisible" in Play.conditions(holt) and mine.size() == 1 and is_equal_approx(float(his[0].hours), float(mine[0].hours)), [his, Play.conditions(holt)])
		ItemPlay.broken_by(sh.ch, "attack")
		ok("…an attack ends yours", not "Invisible" in Play.conditions(sh.ch), Play.conditions(sh.ch))

# ---------- Chromatic Orb ----------

func _pairs() -> void:
	ok("two of its dice match, or not, or only their sum is known", ["3d8 (4, 4, 2) = 10", "3d8 (1, 5, 2) = 8", ""].map(func(x): return sh._orb_pair(x)) == [1, 0, 0])

const LEAP := "Two dice match. If it hit %s, where does the orb leap?"

# Casts it with these seeds till its dice do as wanted (match or not), its type picked on the way. What went to the DM.
func _throw(lv: int, match_: bool) -> Array:
	var was := ran  # (how many casts it takes isn't a number of checks)
	for i in 60:
		next_turn()
		seed(300 + i)
		var l := await cast("Chromatic Orb", lv, ["Fire"])
		ran = was
		if l.is_empty():
			continue  # a natural 1: nothing goes
		if _says(LEAP % "Goblin") == match_:
			return l
		await _close_pick()
	return []

func _close_pick() -> void:
	for c in root.get_children():
		if c.get_script() == load("res://ui/target_pick.gd") and not c.is_queued_for_deletion():
			c._finish({"cancel": true})
	await _frames(6)

func _picks() -> Array:
	return root.get_children().filter(func(c): return c.get_script() == load("res://ui/target_pick.gd") and not c.is_queued_for_deletion())

func _leaps() -> void:
	await at_table("2024", ["Chromatic Orb"])
	var net = Net.get_net(self)
	var l := await _throw(1, false)
	ok("2024 Chromatic Orb, no two dice alike: one attack, nothing asked", l.size() == 1 and str(l[0].to_id) == "g1" and _picks().is_empty(), l)
	l = await _throw(1, true)
	ok("…two alike: the first attack is with the DM, and it asks where the orb leaps", l.size() == 1 and str(l[0].to_id) == "g1" and _picks().size() == 1, [l, _picks().size()])
	ok("…not back at the first", not _texts(_picks()[0] if _picks().size() else null).has("Goblin") and _texts(_picks()[0] if _picks().size() else null).has("Grik"), _texts(_picks()[0] if _picks().size() else null))
	ok("…one leap from a level 1 slot", _says("Leap 1 of 1 at most."))
	var second := []
	var was := ran
	for i in 30:  # (a natural 1 on the leap sends nothing)
		sent(net)
		seed(900 + i)
		await _press("Grik")
		ran = was
		second = attacks_in(sent(net))
		if second.size():
			break
		await _throw(1, true)
	ok("…the leap: its own roll to hit and its own damage, at Grik", second.size() == 1 and str(second[0].to_id) == "g2" and int(second[0].roll) > 0 and int(second[0].dmg) in range(3, 49), second)
	ok("…and no more leaps", _picks().is_empty())
	var first_uses := int(net.ch.spellSlots.standard[0].used)
	await _throw(1, true)
	await _close_pick()
	ok("…closed (it missed): no more is sent, and the slot is used once a cast", attacks_in(sent(net)).is_empty() and int(net.ch.spellSlots.standard[0].used) > first_uses)

func _cast_leaps() -> void:
	# A level 3 slot: three leaps at most, each creature once: with three foes there are two to leap to.
	await at_table("2024", ["Chromatic Orb"])
	var net = Net.get_net(self)
	var to := []
	var was := ran
	for i in 80:
		next_turn()
		sent(net)
		to = []
		seed(2000 + i)
		await cast("Chromatic Orb", 3, ["Fire"])
		var asked := []
		while _picks().size() and asked.size() < 5:
			var p: Node = _picks()[0]
			var there := _texts(p)
			var names := ["Goblin", "Grik", "Far one"].filter(func(n): return there.has(n))
			asked.append(names)
			if names.is_empty():
				break
			await _press(str(names[0]))
		await _close_pick()
		ran = was
		to = asked
		if asked.size() >= 2:
			break
	ok("…a level 3 slot: it leaps on", to.size() >= 2 and to[0].has("Grik") and not to[0].has("Goblin"), to)
	ok("…the second leap doesn't offer the one it leapt to", to.size() >= 2 and not to[1].has("Grik"), to)
