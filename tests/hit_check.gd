# The DM's damage on one device: resistance, temporary HP, the card, reactions (core/reactions.gd)
# and the DM giving some back. Tamsin (a Celestial warlock with Hellish Rebuke) from the sample.
# godot --headless --path . -s res://tests/hit_check.gd -- <D&D Beyond JSON>
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Reactions := preload("res://core/reactions.gd")
const TableNet := preload("res://core/table_net.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func hp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.current)

func _initialize() -> void:
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])))
	var net = TableNet.get_net(self)  # off a table: this device is its own DM
	net.ch = ch
	await process_frame
	var full := hp(ch)
	ch.spellSlots.pact["used"] = 0  # the sample has both spent: none would be offered
	# Reactions on the sheet: Hellish Rebuke (a known spell), no Shield, no Counterspell.
	var rs := Reactions.for_hit(ch, "slashing")
	var names: Array = rs.map(func(r): return r.name)
	ok("Hellish Rebuke offered", "Hellish Rebuke" in names, names)
	ok("its cost is a pact slot", rs.size() > 0 and str(rs[0].cost) == "1 pact slot", rs)
	ok("nothing that isn't about being hit", not names.any(func(n): return n in Reactions.NOT_HIT), names)
	# The DM's call for a trap's save: no creature to rebuke; a monster's breath asked from its card: yes.
	ok("a trap's save: no Hellish Rebuke", not Reactions.for_hit(ch, "fire", {"ask": true, "save_ab": "dex"}).any(func(x): return x.name == "Hellish Rebuke"))
	ok("a monster's breath: Hellish Rebuke", Reactions.for_hit(ch, "fire", {"ask": true, "from_card": true, "save_ab": "dex"}).any(func(x): return x.name == "Hellish Rebuke"))
	# Shield (put on a copy): only against an attack roll it can turn into a miss (found 2026-12-09:
	# offered against a dragon's breath, and against a 21 on AC 12).
	var chs: Dictionary = ch.duplicate(true)
	chs.spells.append({"name": "Shield", "level": 1, "castingTime": "1 Reaction", "prepared": true, "description": "An invisible barrier: +5 to AC when you are hit by an attack."})
	var ac0 := int(Rules.compute(chs).armorClass.total)
	var has_sh := func(h: Dictionary) -> bool: return Reactions.for_hit(chs, "slashing", h).any(func(x): return x.name == "Shield")
	ok("Shield against AC + 2", has_sh.call({"roll": ac0 + 2, "ac": ac0}))
	ok("no Shield against AC + 5 (still hits)", not has_sh.call({"roll": ac0 + 5, "ac": ac0}))
	ok("no Shield against a crit", not has_sh.call({"roll": ac0 + 1, "ac": ac0, "crit": true}))
	ok("no Shield against a save", not has_sh.call({"save_ab": "dex"}) and not has_sh.call({"is_save": true}))
	ok("Shield when the roll isn't known", has_sh.call({}))
	ok("no Shield against the DM's Hurt (a trap, a fall: no attack)", not has_sh.call({"attack": "", "dmg": 4}))
	ok("no reaction when already down (0 HP before the hit)", Reactions.for_hit(chs, "slashing", {"attack": "Scimitar", "roll": ac0 + 1, "ac": ac0, "hp_was": 0, "hp": 0}).is_empty())
	ok("Shield when this hit is the one that drops you", has_sh.call({"attack": "Scimitar", "roll": ac0 + 1, "ac": ac0, "hp_was": 3, "hp": 0}))
	# A hit: 7 slashing, straight on.
	net.take_hit({"id": "h1", "from": "Goblin 1", "art": "goblin", "attack": "Scimitar", "dmg": 7, "type": "slashing", "roll": 19, "ac": 13})
	ok("7 slashing taken", hp(ch) == full - 7, [full, hp(ch)])
	ok("the log has it, with the HP after", int(net.log_entry("h1").get("hp", -1)) == full - 7 and int(net.log_entry("h1").get("taken", 0)) == 7, net.log_entry("h1"))
	ok("the red card is up", root.get_node_or_null("HitCards") != null and root.get_node("HitCards/Box").get_child_count() == 1)
	# Hellish Rebuke: the pact slot is spent, 2d10 fire at the goblin, DC from the sheet.
	var pact_used := int(ch.spellSlots.pact.get("used", 0))
	var r: Dictionary = rs.filter(func(x): return x.name == "Hellish Rebuke")[0]
	var msg := Reactions.use(ch, r, {"id": "h1", "from": "Goblin 1", "from_id": "g1", "taken": 7})
	ok("a pact slot spent", int(ch.spellSlots.pact.used) == pact_used + 1, ch.spellSlots.pact)
	ok("cast with a level 2 pact slot: 3d10 fire", str(msg.dice).begins_with("3d10") and msg.dmg >= 3 and msg.dmg <= 30 and msg.type == "fire", msg)
	ok("the DC is the warlock's spell DC (13)", int(msg.dc) == 13, msg.dc)
	ok("aimed at the goblin's token", str(msg.target_id) == "g1")
	ch.spellSlots.pact["used"] = int(ch.spellSlots.pact.max)
	ok("no slot left: no Hellish Rebuke", not Reactions.for_hit(ch, "").any(func(x): return x.name == "Hellish Rebuke"))
	# Shield against a 19: AC + 5.
	var ac := int(Rules.compute(ch).armorClass.total)
	var sh := Reactions.use(ch, {"name": "Shield", "effect": "shield", "kind": "feature"}, {"roll": ac + 2, "from": "Goblin 1"})
	ok("Shield: a roll of AC+2 now misses", sh.misses == true and sh.new_ac == ac + 5, sh)
	var sh2 := Reactions.use(ch, {"name": "Shield", "effect": "shield", "kind": "feature"}, {"roll": ac + 7})
	ok("Shield: AC+7 still hits", sh2.misses == false)
	var hv := Reactions.use(ch, {"name": "Uncanny Dodge", "effect": "halve", "kind": "feature"}, {"taken": 7})
	ok("Uncanny Dodge: 4 back of 7 (half of 7 is 3, rounded down)", int(hv.back) == 4, hv)
	# The DM gives back 4 (half), then undoes the rest.
	net._fix("h1", 4, "Uncanny Dodge")
	ok("4 back", hp(ch) == full - 3, hp(ch))
	net._fix("h1", -1, "Undo")
	ok("Undo: all back", hp(ch) == full, hp(ch))
	ok("the log says undone", net.log_entry("h1").get("undone", false) == true, net.log_entry("h1"))
	# Temporary HP soaks first; Undo gives it back too.
	Play.set_temp(ch, 5)
	net.take_hit({"id": "h2", "from": "Goblin 2", "dmg": 8, "type": "piercing"})
	ok("5 temp soaked, 3 off HP", hp(ch) == full - 3 and int(Play._state(ch).tempHp) == 0, [hp(ch), Play._state(ch).tempHp])
	net._fix("h2", -1, "Undo")
	ok("Undo: HP and temp back", hp(ch) == full and int(Play._state(ch).tempHp) == 5, [hp(ch), Play._state(ch).tempHp])
	Play.set_temp(ch, 0)
	# A failed save that put a condition on: Undo takes it off too (found 2026-12-09: Eri stayed prone).
	net.take_hit({"id": "h3", "from": "A pit trap", "dmg": 0, "save_ab": "dex", "dc": 30, "save_d": 1, "cond_fail": "Prone", "save_only": true, "ask": true})
	ok("the failed save: prone", Play.has_condition(ch, "Prone"))
	net._fix("h3", -1, "Undo")
	ok("Undo: not prone any more", not Play.has_condition(ch, "Prone"))
	ok("the log says undone", net.log_entry("h3").get("undone", false) == true, net.log_entry("h3"))
	# With damage too: the red card says it in words (found 2026-12-09: "now prone" was only in the small line).
	net.take_hit({"id": "h4", "from": "Rotten floorboards", "dmg": 4, "type": "bludgeoning", "save_ab": "dex", "dc": 30, "save_d": 1, "cond_fail": "Prone", "ask": true})
	var hs: Node = root.find_child("HitSave", true, false)
	ok("the hit card: Failed the save, prone now", hs != null and hs.text == "Failed the save: you're prone now (it's on your sheet).", hs.text if hs != null else null)
	net._fix("h4", -1, "Undo")
	ok("Undo: HP back and not prone", hp(ch) == full and not Play.has_condition(ch, "Prone"), [hp(ch), full])
	# Resistance halves (rounded down), immunity stops it.
	ch["_test_def"] = true
	var res_before := hp(ch)
	var c: Dictionary = Rules.compute(ch)
	if not ("Fire" in c.defenses.resistances):
		Play.set_condition(ch, "Petrified", true)  # resistance to all damage
	net.take_hit({"id": "h3", "from": "Imp", "dmg": 9, "type": "fire"})
	ok("resistant: 9 fire → 4", hp(ch) == res_before - 4 and "resistant" in str(net.log_entry("h3").note), [hp(ch), net.log_entry("h3")])
	Play.set_condition(ch, "Petrified", false)
	# Hits close together join one card.
	net.take_hit({"id": "h4", "from": "Goblin 3", "dmg": 2, "type": "slashing"})
	await create_timer(0.1).timeout
	var reds: Array = root.get_node("HitCards/Box").get_children().filter(func(x): return x.get_meta("kind", "") == "hit" and not x.is_queued_for_deletion())
	ok("hits close together: one red card", reds.size() == 1, reds.size())
	# 0 HP: the card says so.
	net.take_hit({"id": "h5", "from": "Ogre", "dmg": 999, "type": "bludgeoning"})
	ok("down at 0", hp(ch) == 0 and net.log_entry("h5").get("down", false) == true)
	# If … then … (core/effects.gd): Tamsin made a barbarian 3 with Rage, Relentless Endurance
	# and Stone's Endurance for the test.
	var Effects = load("res://core/effects.gd")
	Play.long_rest(ch)
	ch.classes.append({"name": "Barbarian", "level": 3})
	ch.features.append({"name": "Rage", "description": ""})
	ch.features.append({"name": "Relentless Endurance", "description": ""})
	ch.features.append({"name": "Stone's Endurance", "description": ""})
	ch.resources.append({"name": "Rage", "max": 3, "used": 0, "reset": "long"})
	ok("Rage in the Status menu", "Rage" in Effects.toggles(ch), Effects.toggles(ch))
	var mace_before := str(Rules.compute(ch).attacks.filter(func(a): return a.name == "Mace")[0].damage)
	Play.concentrate(ch, "Hex")
	var said: String = Effects.set_on(ch, "Rage", true)
	ok("raging: a use spent, concentration ends", int(ch.resources[-1].used) == 1 and Play.concentration(ch) == "" and "Hex" in said, [ch.resources[-1], said])
	var mace_after := str(Rules.compute(ch).attacks.filter(func(a): return a.name == "Mace")[0].damage)
	ok("raging: the mace does 2 more", mace_before.split(" ")[0] != mace_after.split(" ")[0], [mace_before, mace_after])
	ok("raging: advantage on STR checks and saves, not DEX", "Rage" in Play.d20_effects(ch, "save", "str").adv and not ("Rage" in Play.d20_effects(ch, "save", "dex").adv))
	var hb := hp(ch)
	net.take_hit({"id": "r1", "from": "Orc", "dmg": 10, "type": "slashing"})
	ok("raging: 10 slashing → 5", hp(ch) == hb - 5 and "resistant" in str(net.log_entry("r1").note), [hb, hp(ch)])
	var rs2: Array = Reactions.for_hit(ch, "slashing")
	ok("Stone's Endurance offered", rs2.any(func(x): return x.name == "Stone's Endurance"), rs2.map(func(x): return x.name))
	var se := Reactions.use(ch, rs2.filter(func(x): return x.name == "Stone's Endurance")[0], {"taken": 5})
	ok("Stone's Endurance: 1d12 + CON off, at most the 5 taken", int(se.back) >= 1 and int(se.back) <= 5 and se.effect == "halve", se)
	# Relentless Endurance: to 0 but not killed outright → 1 HP, once.
	var h0 := hp(ch)
	net.take_hit({"id": "r2", "from": "Ogre", "dmg": h0 + 3, "type": "fire"})  # not resisted while raging; not killed outright
	ok("Relentless Endurance: 1 HP instead of 0", hp(ch) == 1 and "Relentless Endurance" in str(net.log_entry("r2").note), [hp(ch), net.log_entry("r2")])
	# Never down, so the Rage goes on, with no use spent (Duet's night list, 2026-12-18: it ended).
	ok("…still raging, no Rage use spent", Effects.is_on(ch, "Rage") and int(ch.resources[-1].used) == 1, [Effects.active(ch), ch.resources[-1]])
	net.take_hit({"id": "r3", "from": "Ogre", "dmg": 4, "type": "fire"})
	ok("only once: down at 0 the second time, and the Rage ends", hp(ch) == 0 and not Effects.is_on(ch, "Rage"), [hp(ch), Effects.active(ch)])
	Play.long_rest(ch)
	net.take_hit({"id": "r4", "from": "Giant", "dmg": hp(ch) + int(Rules.compute(ch).hitPoints.max), "type": "bludgeoning"})
	ok("killed outright (damage left ≥ max HP): Relentless can't help", hp(ch) == 0 and not ("Relentless" in str(net.log_entry("r4").note)))
	Play.long_rest(ch)
	ok("a long rest ends the rage and gives Relentless back", not Effects.is_on(ch, "Rage") and Effects.fire(ch, "zero_hp") == "Relentless Endurance")
	# The DM's damage card (ui/hit_card.gd player_attack): one history line, corrected when the DM
	# changes the call; a monster put back up by Undo gets its arrows back (2026-12-07 downsides 3, 5).
	var HitCard = load("res://ui/hit_card.gd")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var toks := [{"id": "gob", "name": "Goblin", "art": "goblin", "hp": 3, "hp_max": 7, "ac": 15, "target": "sela", "c": 1, "r": 1},
		{"id": "sela", "name": "Sela", "owner": "dev1", "target": "gob", "c": 2, "r": 1}]
	ch["maps"] = [{"map": "/nowhere/hc.png", "tokens": toks}]
	net.shared_file = "hc.png"
	var n0: int = net.combat_log.size()
	HitCard.player_attack(self, th, {"who": "Sela", "to_id": "gob", "attack": "Fire Bolt", "dmg": 7, "type": "fire", "roll": 18}, net)
	var box: Node = root.get_node("HitCards/Box")
	var holder: Node = box.get_child(box.get_child_count() - 1)
	var cs: Dictionary = holder.get_meta("s", {})
	var line: Dictionary = net.log_entry(str(cs.get("log_id", "")))
	ok("card: a hit takes the goblin down", int(toks[0].hp) == 0 and int(line.get("taken", 0)) == 7 and line.get("down", false) == true, [toks[0], line])
	ok("card: down, it aims at nobody and nobody at it", toks[0].target == "" and toks[1].target == "", toks)
	var it_misses := 1
	HitCard._dm_apply(self, th, net, cs, holder, it_misses)
	line = net.log_entry(str(cs.log_id))
	ok("card: \"It misses\" puts back the 3 HP it had (not the 7 sent) and corrects the same line", int(toks[0].hp) == 3 and line.get("miss", false) == true and int(line.get("taken", -1)) == 0, [toks[0].hp, line])
	ok("card: back up, its arrows come back", toks[0].target == "sela" and toks[1].target == "gob", toks)
	ok("card: the down line is marked undone", net.log_entry(str(cs.log_id) + ":down").get("undone", false) == true, net.log_entry(str(cs.log_id) + ":down"))
	HitCard._dm_apply(self, th, net, cs, holder, 0)
	ok("card: \"It hits\" again: down again, the same two lines", int(toks[0].hp) == 0 and net.log_entry(str(cs.log_id) + ":down").get("undone", true) == false, net.combat_log.slice(n0))
	var hp_lines: Array = net.combat_log.slice(n0).filter(func(e): return "HP back" in str(e.get("text", "")) or "misses" in str(e.get("text", "")))
	ok("card: no \"gets N HP back\" or \"misses\" lines", hp_lines.is_empty() and net.combat_log.size() - n0 == 2, net.combat_log.slice(n0))
	# Sela's hits close together join her card (the user's pick A); another player's get their own.
	toks.append({"id": "orc", "name": "Orc", "art": "orc", "hp": 15, "hp_max": 15, "ac": 13, "c": 3, "r": 1})
	var cards: int = box.get_child_count()
	HitCard.player_attack(self, th, {"who": "Sela", "to_id": "orc", "attack": "Fire Bolt", "dmg": 6, "type": "fire", "roll": 17}, net)
	ok("join: Sela's second hit joins her card", box.get_child_count() == cards and holder.get_meta("hits", []).size() == 2 and int(toks[2].hp) == 9, [box.get_child_count(), cards, toks[2]])
	HitCard.player_attack(self, th, {"who": "Snag", "to_id": "orc", "attack": "Greataxe", "dmg": 5, "type": "slashing", "roll": 20}, net)
	ok("join: Snag's hit has its own card", box.get_child_count() == cards + 1 and int(toks[2].hp) == 4, [box.get_child_count(), toks[2]])
	var row_undo: Dictionary = holder.get_meta("hits")[1]
	HitCard._dm_apply(self, th, net, row_undo, holder, 1)
	ok("join: a row's own button changes only its hit", int(toks[2].hp) == 10 and int(toks[0].hp) == 0, [toks[0].hp, toks[2].hp])
	# The DM's card waits for a player's own save (ui/hit_card.gd save_wait), then fills it in.
	HitCard.save_wait(self, th, {"hid": "w1", "dev": "zz", "who": "Wizzy", "what": "Fireball", "to": "Snag", "ab": "dex", "dc": 14, "bonus": 2, "half": true}, net)
	var wh: Node = null
	for wc in box.get_children():
		if str(wc.get_meta("who", "")) == "Wizzy" and not wc.is_queued_for_deletion():
			wh = wc
	var wrow: Dictionary = wh.get_meta("hits")[-1] if wh != null else {}
	ok("save wait: a waiting row in the caster's card", str(wrow.get("kind", "")) == "wait" and not wrow.get("done", true), wrow)
	net.log_put({"id": "w1", "k": "hit", "taken": 14, "type": "fire", "note": "DEX save: their d20 (13) + 2 = 15 vs DC 14: made it"})
	ok("save wait: their number fills the row in", wrow.get("done", false) == true and int(wrow.get("applied", 0)) == 14, wrow)
	# Caught in a player's Fireball (core/table_net.gd send_area_hit): this character rolls its own save.
	Play.long_rest(ch)
	var hf := hp(ch)
	net.take_hit({"id": "fb1", "from": "Sela's Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 40, "half": true, "area": true})
	ok("area hit: a failed DEX save takes it all", hp(ch) == hf - 20 and "DEX save" in str(net.log_entry("fb1").get("note", "")), [hf, hp(ch), net.log_entry("fb1")])
	Play.long_rest(ch)
	net.take_hit({"id": "fb2", "from": "Sela's Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 1, "half": true, "area": true})
	ok("area hit: a made save takes half", hp(ch) == hf - 10 and "made it" in str(net.log_entry("fb2").get("note", "")), [hp(ch), net.log_entry("fb2")])
	# Real dice (core/table_net.gd _hit_in): the player's own d20 is used, and said.
	Play.long_rest(ch)
	net.take_hit({"id": "fb3", "from": "Sela's Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 25, "half": true, "area": true, "save_d": 20})
	var n3 := str(net.log_entry("fb3").get("note", ""))
	ok("area hit: their own d20 of 20 is used", "their d20 (20)" in n3 and (("made it" in n3) == (hp(ch) == hf - 10)), [hp(ch), n3])
	Play.long_rest(ch)
	net.take_hit({"id": "fb4", "from": "Sela's Fireball", "dmg": 20, "type": "fire", "save_ab": "dex", "dc": 12, "half": true, "area": true, "save_d": 1})
	ok("area hit: their own d20 of 1 fails a DC 12 (bonus under 11)", "their d20 (1)" in str(net.log_entry("fb4").get("note", "")) and hp(ch) == hf - 20, [hp(ch), net.log_entry("fb4")])
	# The effect's wait only where a map shows it (core/table_net.gd _fx_wait): none here, so at once.
	Play.long_rest(ch)
	net._hit_in({"id": "fb5", "from": "Sela's Fireball", "dmg": 6, "type": "fire", "area": true, "fx_wait": 3.6})
	ok("area hit: no map on screen, no wait", hp(ch) == hf - 6 and not net.map_showing(), [hp(ch), hf])
	# The buzz (core/buzz.gd; a laptop only remembers it): a hit, once; the DM's call for a save, three quick.
	var Buzz = load("res://core/buzz.gd")
	ok("buzz: a hit", Buzz.last == "hit", Buzz.last)
	Buzz.last = ""
	net._hit_in({"id": "bz1", "from": "A pit trap", "ask": true, "save_only": true, "save_ab": "dex", "dc": 12})
	ok("buzz: the DM asks for a save", Buzz.last == "save", Buzz.last)
	for pad in net._save_pads.values():
		pad.queue_free()
	# Your turn (two long), you're next (a tap), once each; not on a DM's device.
	var was_role: String = net.role
	net.role = "guest"
	var bf := {"on": true, "id": "fbz", "round": 1, "cur": "g1", "list": [
		{"id": "g1", "name": "Goblin", "dev": "", "init": 15, "conds": []},
		{"id": "me", "name": "Gwark", "dev": net.device_id(), "init": 12, "conds": []},
		{"id": "g2", "name": "Goblin 2", "dev": "", "init": 8, "conds": []}]}
	var buzzed := []
	for cur in ["g1", "g1", "me", "me", "g2", "g1"]:
		Buzz.last = ""
		var f: Dictionary = bf.duplicate(true)
		f.cur = cur
		if cur == "g1" and buzzed.size() == 5:
			f.round = 2
		net._guest_message({"t": "fight", "f": f})
		buzzed.append(Buzz.last)
	ok("buzz: next, not again for the same turn, my turn, once, nothing, next in round 2", buzzed == ["next", "", "turn", "", "", "next"], buzzed)
	net.role = was_role
	net.fight = {}
	quit(failed)
