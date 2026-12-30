# The spells of levels 4 and 5 (SRD 5.1 and 5.2.1): what the read of 2026-12-25 found wrong or missing
# (docs/srd/spells-4.md, spells-5.md). Real casts from the sheet (tests/srd_area_check.gd's table and helpers),
# and the DM's real card. Each fails without its fix. Through tests/all.sh (spells_mid): its own settings.
extends "res://tests/srd_area_check.gd"

const Rules := preload("res://core/engine.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Monsters := preload("res://core/monsters.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const HitCard := preload("res://ui/hit_card.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Bonus := preload("res://core/bonus.gd")
const Reminders := preload("res://core/reminders.gd")
const PARTS := 8  # all of them: a crash half way isn't "all passed"

var parts := 0

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	# The sheet without its waits: nobody asked who it's at, every message kept, a question answered with `pick`.
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar pick := \"\"\nvar asked := []\nfunc _aim_first(_what: String, _reach_ft: int, _max_ft := -1, _many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _info_sheet(a: String, _b: Color, c: String, _d := []) -> Control:\n\tsaid += a + c\n\treturn null\n" \
		+ "func _ask_type(n: String, picks: Array, _last: String, _w := {}, _ask := \"\", _hint := \"\") -> String:\n\tasked.append([n, picks])\n\treturn pick if pick in picks else str(picks[0])\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	_words()
	await _later()
	await _own()
	await _wards()
	await _shields()
	await _conds()
	await _hand()
	await _dm()
	if parts != PARTS:
		ok("%d parts ran, not %d: one crashed on the way" % [parts, PARTS], false)
	print("spells_mid: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

# A wizard of level 17 who casts with INT 16: +9 to hit, DC 17.
static func _wiz(y: String, names: Array) -> Dictionary:
	var ch := _pc(y, names)
	ch.classes[0]["spellcasting"] = {"ability": "int"}
	return ch

func _note(n: String, y: String) -> String:
	return str(InApp.save_cond_of(n, y).get("note", ""))

func _says(n: String, y: String) -> String:
	return str(SrdSpells.find(n, y).description)

static func _key(name: String, year: String) -> String:
	for k in Monsters.all(year):
		if str(Monsters.all(year)[k].get("name", "")) == name:
			return k
	return ""

# ---------- the book's words ----------
func _words() -> void:
	ok("2014 Phantasmal Killer and Weird: a save at the END of its turns", ["Phantasmal Killer", "Weird"].all(func(n): return _says(n, "2014").contains("At the end of each of the") and not _says(n, "2014").contains("At the start") and _note(n, "2014").contains("at the end of each")),
		[_says("Phantasmal Killer", "2014"), _note("Weird", "2014")])
	ok("Hold Monster: not on undead in 2014 only", _note("Hold Monster", "2014").contains("Not on undead") and not _note("Hold Monster", "2024").contains("undead") and _note("Hold Monster", "2024").contains("at the end of each"), _note("Hold Monster", "2024"))
	ok("…2014's own words", _says("Hold Monster", "2014").contains("At the end of each of its turns") and _says("Hold Monster", "2014").contains("6th level or higher") and not _says("Hold Monster", "2014").contains("location"), _says("Hold Monster", "2014"))
	ok("Polymorph: 0 hit points ends 2014's, no temporary ones left ends 2024's", _note("Polymorph", "2014").contains("0 hit points") and _note("Polymorph", "2024").contains("temporary") and not _note("Polymorph", "2024").contains("0 hit points"), _note("Polymorph", "2024"))
	ok("2014 Polymorph: nothing to a shapechanger", _says("Polymorph", "2014").contains("no effect on a shapechanger or a creature with 0 hit points") and not _says("Polymorph", "2014").contains("automatically succeeds")
		and SaveEdge.kind("Polymorph", "2014").get("none", []) == ["shapechanger"] and SaveEdge.kind("Polymorph", "2024").is_empty(), SaveEdge.kind("Polymorph", "2014"))
	ok("2014 Fire Shield: warm and chill, the book's words", _says("Fire Shield", "2014").contains("warm shield or a chill shield") and not _says("Fire Shield", "2014").contains("depending on the model"), _says("Fire Shield", "2014"))
	ok("2024 Hallow: Resistance among its effects, once", _says("Hallow", "2024").count("Resistance to one damage type") == 1, _says("Hallow", "2024"))
	ok("2014 Fabricate: a 10-foot cube", int(SrdSpells.find("Fabricate", "2014").range.aoeValue) == 10)
	# A character made before these fixes: put right as the sheet opens.
	var old := _pc("2024", ["Guardian of Faith"])
	old.spells[0].merge({"srd": "5.2", "damage": null, "damageWhen": null}, true)
	ok("…a character made before them gets them too", SrdSpells.follow(old) and str(U_dice(old.spells[0])) == "20", old.spells[0])
	parts += 1

static func U_dice(sp: Dictionary) -> String:
	return str(sp.damage.get("dice", "")) if sp.get("damage") is Dictionary else ""

# ---------- the damage that comes later ----------
# Rolled from the concentration line or the status row, at the first creature in the list.
func _roll(ss: Node, n: String) -> Array:
	net._out.clear()
	ss.said = ""
	ss.roll_later(_idx(ss, n))
	await _pick_first()
	await _frames(10)
	return _sent(net, "attack")

func _later() -> void:
	for y in ["2014", "2024"]:
		var ss = await _sheet(_wiz(y, ["Wall of Fire", "Guardian of Faith", "Faithful Hound", "Cloudkill"]))
		var r := await _cast(ss, "Wall of Fire")
		await _pick_first()  # who the wall's on is ticked
		r = {"sent": _sent(net, "attack"), "said": ss.said}
		ok("%s Wall of Fire: a DEX save as it appears" % y, r.sent.size() == 1 and str(r.sent[0].get("save_ab", "")) == "dex" and r.sent[0].half == true, r.sent)
		var on_map: Array = load("res://core/spell_walls.gd").on(net, net.host_rec())
		ok("…and it stands on the map where it was drawn", on_map.size() == 1 and on_map[0].n == "Wall of Fire" and on_map[0].sqs.size() == 5 and on_map[0].sqs.has(Vector2i(3, 4)), on_map)
		ok("…and it says when it burns again", str(r.said).contains("ends its turn in the wall or within 10 ft"), r.said)
		var a := await _roll(ss, "Wall of Fire")
		ok("…after that, no save: 5d8", a.size() == 1 and a[0].save == false and not a[0].has("save_ab") and int(a[0].dmg) >= 5, a)
		await _cast(ss, "Guardian of Faith")
		ok("%s Guardian of Faith: on the status row" % y, "Guardian of Faith" in SrdSpells.later_on(ss.ch), ss.ch.state)
		a = await _roll(ss, "Guardian of Faith")
		ok("…20 radiant, half on a DEX save", a.size() == 1 and int(a[0].dmg) == 20 and str(a[0].type) == "radiant" and str(a[0].get("save_ab", "")) == "dex" and a[0].half == true, a)
		await _cast(ss, "Faithful Hound")
		if y == "2014":
			for k in 12:  # (a natural 1 sends nothing)
				net._out.clear()
				ss.roll_later(_idx(ss, "Faithful Hound"))
				await _frames(12)
				a = _sent(net, "attack")
				if a.size():
					break
			ok("2014 Faithful Hound: its bite rolls to hit, with your +9", a.size() == 1 and a[0].save == false and int(a[0].get("roll", 0)) >= 11 and int(a[0].roll) <= 29 and int(a[0].dmg) >= 4 and str(ss.said).contains("+ 9 ="), [a, ss.said])
		else:
			a = await _roll(ss, "Faithful Hound")
			ok("2024 Faithful Hound: a DEX save, as before", a.size() == 1 and str(a[0].get("save_ab", "")) == "dex" and not a[0].has("roll"), a)
		r = await _cast(ss, "Cloudkill")
		ok("%s Cloudkill: %s" % [y, "nothing yet at the cast" if y == "2014" else "5d8 and a CON save at the cast"], r.sent.is_empty() if y == "2014" else (r.sent.size() == 2 and int(r.sent[0].dmg) >= 5 and str(r.sent[0].save_ab) == "con" and r.sent[0].half == true), r)
		a = await _roll(ss, "Cloudkill")
		ok("…and again on whoever comes in", a.size() == 1 and int(a[0].dmg) >= 5 and str(a[0].get("save_ab", "")) == "con", a)
		await _bye(ss)
	parts += 1

# ---------- your own save, and Dispel Evil and Good's cast ----------
func _own() -> void:
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Contact Other Plane", "Dispel Evil and Good"])
		ch.spells[1]["attack"] = "melee"  # as a sheet from before, or D&D Beyond's
		var ss = await _sheet(ch)
		ok("%s Contact Other Plane: DC 15, not your own" % y, int(ss.s.spells[0].computed.dc) == 15 and int(ss.s.spells[1].computed.dc) != 15, ss.s.spells[0].computed)
		var seen := {}
		for k in 60:
			seed(k)
			ch.state = {}
			ss.rebuild()
			ss.said = ""
			await ss._cast(0, 5)
			await _frames(3)
			var hp: Dictionary = Rules.compute(ch).hitPoints
			seen["failed" if str(ss.said).contains("failed.") else "made"] = [int(hp.max) - int(hp.current), Play.conditions(ch), str(ss.said)]
			if seen.size() == 2:
				break
		ok("…made: five questions, no harm", seen.has("made") and seen.made[0] == 0 and seen.made[1].is_empty() and seen.made[2].contains("five questions"), seen)
		ok("…failed: 6d6, and %s" % ("Incapacitated" if y == "2024" else "insane, in words"), seen.has("failed") and seen.failed[0] >= 6 and seen.failed[0] <= 36 and seen.failed[1] == (["Incapacitated"] if y == "2024" else [])
			and seen.failed[2].contains("Incapacitated" if y == "2024" else "insane") and not seen.failed[2].contains("rare case"), seen)
		if y == "2024":
			Play.set_condition(ch, "Incapacitated", true)
			ch.state["otherPlane"] = true
			Play.long_rest(ch)
			ok("…until a long rest", Play.conditions(ch).is_empty() and not ch.state.has("otherPlane"), ch.state)
		ch.state = {}
		ss.rebuild()
		var r := await _cast(ss, "Dispel Evil and Good")
		ok("%s Dispel Evil and Good: no attack roll at the cast" % y, not str(r.said).contains("to hit") and not str(r.said).contains("d20") and Play.concentration(ch) == "Dispel Evil and Good", r.said)
		await _bye(ss)
	parts += 1

# ---------- Death Ward, Aura of Life ----------
func _hp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.current)

func _wards() -> void:
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Death Ward", "Aura of Life"])
		var ss = await _sheet(ch)
		var on := func(n: String) -> bool: return ItemPlay.records(ch).any(func(r): return str(r.name) == n)
		ItemPlay.add_spell(ch, {"name": "Death Ward", "level": 4, "by": "Holt", "from": "holtdev"})
		var full := _hp(ch)
		net.take_hit({"id": "w1", "from": "Ogre", "dmg": full + 5, "type": "slashing"})
		ok("%s Death Ward: 1 hit point instead of 0, awake, and it's over" % y, _hp(ch) == 1 and Play.conditions(ch).is_empty() and not on.call("Death Ward"), [_hp(ch), Play.conditions(ch), ch.state])
		net._fix("w1", -1, "Undo")
		ok("…the DM's Undo of the hit: all back, and the ward with it", _hp(ch) == full and on.call("Death Ward"), [_hp(ch), ch.state])
		net.take_hit({"id": "w2", "from": "Ogre", "dmg": full + 5, "type": "slashing"})
		net.take_hit({"id": "w3", "from": "Ogre", "dmg": 5, "type": "slashing"})
		ok("…only once", _hp(ch) == 0 and Play.has_condition(ch, "Unconscious"), [_hp(ch), Play.conditions(ch)])
		# Down, with Holt's Aura of Life on: Holt stands 5 ft away, then too far.
		if y == "2024":
			ItemPlay.add_spell(ch, {"name": "Aura of Life", "level": 4, "by": "Holt", "from": "holtdev", "conc": "Aura of Life"})
			var toks: Array = net.table_tokens()
			var holt: Dictionary = toks.filter(func(x): return x.id == "p1")[0]
			holt.c = 15
			ok("2024 Aura of Life: 70 ft from Holt, still down", not net._lifted() and _hp(ch) == 0, _hp(ch))
			holt.c = 3
			net.fight = _fight("me1")
			net._buzzed = ""
			net._buzz_turn()
			ok("…beside Holt, up with 1 as the turn starts", _hp(ch) == 1 and not Play.has_condition(ch, "Unconscious"), [_hp(ch), Play.conditions(ch)])
			ok("…and necrotic damage is halved", "Necrotic" in Rules.compute(ch).defenses.resistances, Rules.compute(ch).defenses)
			net.fight = {}
			ch.state = {}
			ss.rebuild()
			ss._cast(_idx(ss, "Aura of Life"), 4)
			await _pick_first()
			ok("…cast, it asks who's in it", Play.concentration(ch) == "Aura of Life", ch.state)
		await _bye(ss)
	parts += 1

# ---------- Fire Shield, the guardian's 60, the wards against kinds, Mislead, Dimension Door, the fey ----------
func _shields() -> void:
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Fire Shield", "Guardian of Faith", "Dispel Evil and Good", "Protection from Evil and Good", "Mislead", "Dimension Door", "Conjure Woodland Beings", "Fire Bolt"])
		var ss = await _sheet(ch)
		var res := func() -> Array: return Rules.compute(ch).defenses.resistances
		for k in [["fire", "Cold", "Fire"], ["cold", "Fire", "Cold"]]:
			ss.pick = str(SrdSpells.AURAS["Fire Shield"].pick[k[0]])
			ch.spells[0]["lastType"] = k[0]
			await _cast(ss, "Fire Shield")
			ch.spells[0]["lastType"] = k[0]
			ok("%s Fire Shield, %s: resistance to %s only" % [y, k[0], k[1]], k[1] in res.call() and not k[2] in res.call(), [res.call(), ch.state])
			SrdSpells.end_later(ch, "Fire Shield")
		ok("…gone with it", res.call().is_empty(), res.call())
		await _cast(ss, "Guardian of Faith")
		var row := func() -> bool: return ss.status_list().any(func(x): return str(x.name).begins_with("Guardian of Faith"))
		var at := Time.get_unix_time_from_system() + 1
		var hit := {"k": "hit", "by_dev": net.my_id(), "from": "Guardian of Faith (Wren)", "taken": 40, "at": at}
		net.combat_log.append(hit.merged({"id": "g1"}))
		ss.said = ""
		ss._later_info("Guardian of Faith")
		ok("%s Guardian of Faith: 40 of its 60 dealt, and it stays" % y, row.call() and str(ss.said).contains("40 of the 60"), ss.said)
		net.combat_log.append(hit.merged({"id": "g2", "taken": 20}, true))
		var a := await _roll(ss, "Guardian of Faith")
		ok("…at 60 it's gone: no row, nothing rolled", not row.call() and a.is_empty(), a)
		net.combat_log[-1]["undone"] = true
		ok("…back with the DM's Undo", row.call())
		net.combat_log.clear()
		# Whose attacks have disadvantage: by the attacker's kind, on the DM's card.
		await _cast(ss, "Dispel Evil and Good")
		var dis := func(kind: String) -> bool: return str(preload("res://core/item_rules.gd").against_you(ch, false, [], "Wren", false, kind).dis).contains("Good")
		ok("%s Dispel Evil and Good: a zombie attacks you with disadvantage, a bandit doesn't" % y, dis.call("undead") and dis.call("Fiend (Demon)") and not dis.call("humanoid") and not dis.call("aberration"), ItemPlay.records(ch))
		ch.state = {}
		ItemPlay.add_spell(ch, {"name": "Protection from Evil and Good", "level": 1, "by": "Holt", "from": "holtdev"})
		ok("…Protection from Evil and Good, an aberration too", dis.call("aberration") and not dis.call("beast"))
		ch.state = {}
		ss.rebuild()
		await _cast(ss, "Mislead")
		ok("%s Mislead: Invisible" % y, Play.has_condition(ch, "Invisible") and Play.concentration(ch) == "Mislead", [Play.conditions(ch), ch.state])
		await _cast(ss, "Fire Bolt")
		ok("…until you cast; the double stays", not Play.has_condition(ch, "Invisible") and Play.concentration(ch) == "Mislead", [Play.conditions(ch), Play.concentration(ch)])
		ok("%s Dimension Door: not only where you can see" % y, InApp.teleport_to("Dimension Door").contains("picture") and InApp.teleport_to("Misty Step") == "you can see")
		net.shared_file = ""
		var r := await _cast(ss, "Dimension Door")
		ok("…and it says so at the cast", str(r.said).contains("picture, or say how far"), r.said)
		net.shared_file = "t.jpg"
		var dis_row := func() -> bool: return Bonus.options(ch, Rules.compute(ch)).any(func(o): return str(o.name) == "Conjure Woodland Beings" and str(o.get("btns", [])).contains("Disengage"))
		Play.end_concentration(ch)
		var before: bool = dis_row.call()
		Play.concentrate(ch, "Conjure Woodland Beings", "", 0)
		ok("%s Conjure Woodland Beings: %s" % [y, "Disengage as a bonus action" if y == "2024" else "no Disengage"], not before and dis_row.call() == (y == "2024"))
		await _bye(ss)
	parts += 1

# ---------- Charm Monster, Black Tentacles, Contagion, Telekinesis ----------
func _conds() -> void:
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Charm Monster", "Black Tentacles", "Contagion", "Telekinesis"])
		var ss = await _sheet(ch)
		if y == "2024":
			var c := await _cast(ss, "Charm Monster")
			ok("2024 Charm Monster: damage ends it", c.sent.size() == 1 and c.sent[0].cond == ["Charmed"] and c.sent[0].get("cond_wake", false) == true, c.sent)
		else:
			await _cast(ss, "Black Tentacles")
			net.fight = _fight("me1")
			var a := await _roll(ss, "Black Tentacles")
			ok("2014 Black Tentacles: a DEX save", a.size() == 1 and a[0].save == true and str(a[0].get("save_ab", "")) == "dex", a)
			ok("…and its message says what a failed one does", str(ss.said).contains("On a failed DEX save, also: restrained"), ss.said)
			var e: Dictionary = Fight.entry(net.fight, "b1")
			e["conds"] = [{"n": "Restrained", "left": -1}]
			e["by_spell"] = {"Restrained": {"dev": net.my_id(), "spell": "Black Tentacles"}}
			a = await _roll(ss, "Black Tentacles")
			ok("…3d6 with no save for one it holds already", a.size() == 1 and a[0].save == false and not a[0].has("save_ab") and int(a[0].dmg) >= 3, a)
			ok("…and its message says nothing of a failed save", str(ss.said).contains("Damage:") and not str(ss.said).contains("On a failed"), ss.said)
			net.fight = {}
			# Contagion: a disease on its hit.
			for d in [["Blinding Sickness", ["Blinded", "Blinding Sickness"]], ["Flesh Rot", ["Flesh Rot"]]]:  # (each disease a word of its own, its three saves counted on it: tests/resave_three_check.gd)
				ss.pick = d[0]
				ss.asked.clear()
				var k := await _cast(ss, "Contagion")
				for n in 8:
					if k.sent.size():
						break
					k = await _cast(ss, "Contagion")  # (a natural 1)
				ok("2014 Contagion, %s: the to-hit goes to the DM with it, no save" % d[0], k.sent.size() == 1 and int(k.sent[0].get("roll", 0)) >= 11 and k.sent[0].save == false and k.sent[0].cond == d[1] and str(k.sent[0].cond_note).contains("three failed"), k.sent)
				ok("…one of six asked", ss.asked.any(func(q): return (q[1] as Array).size() == 6), ss.asked)
				net.fight = _fight("b1")
				net._out.clear()
				HitCard.player_attack(self, th, k.sent[0].merged({"id": "c" + str(d[0]).left(1), "dev": "wrendev", "roll": 30}, true), net)
				await _frames()
				var ops := _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond" and o.on == true)
				var text := _text(root)
				ok("…the DM's card says it", ops.map(func(o): return str(o.n)) == d[1] and (d[0] != "Flesh Rot" or text.contains("vulnerable to all damage")), [ops, text])
				net.fight = {}
		var r := await _cast(ss, "Telekinesis")
		if y == "2024":
			ok("2024 Telekinesis: a STR save, or Restrained", r.sent.size() == 1 and r.sent[0].save_ab == "str" and r.sent[0].cond == ["Restrained"] and int(r.sent[0].cond_left) == 1, r.sent)
		else:
			ok("2014 Telekinesis: your check, a contest with its Strength", r.sent.is_empty() and str(r.said).contains("Its Strength check under") and net.combat_log.any(func(x): return str(x.get("k", "")) == "check"), r)
		# Again on a later turn, from the concentration line: your action, no slot.
		var line: Control = ss.conc_line_ui()
		ok("…Again on the concentration line", _with_text(line, "Again") != null, _text(line))
		line.free()
		net.fight = _fight("me1")
		net.turn = {}
		net._out.clear()
		ss.said = ""
		var slots := str(ch.spellSlots)
		await ss._grip_again()
		await _frames(10)
		var g := _sent(net, "attack")
		ok("%s …the same again for your action, no slot" % y, str(ch.spellSlots) == slots and net.my_turn().get("action", false) == true and ((g.size() == 1 and g[0].cond == ["Restrained"]) if y == "2024" else str(ss.said).contains("Its Strength check under")), [g, ss.said, net.my_turn()])
		net.fight = {}
		await _bye(ss)
	parts += 1

# ---------- the Arcane Hand's other ways ----------
func _hand_turn(ss: Node, form: String) -> Array:
	net._out.clear()
	ss.said = ""
	ss.pick = form
	ss._hand_ask("Arcane Hand")
	for k in 60:
		await process_frame
		var p = root.get_children().filter(func(c): return c.get_script() != null and str(c.get_script().resource_path).ends_with("target_pick.gd") and not c.is_queued_for_deletion())
		if p.size():
			p[0]._finish({"id": "b1", "name": "Sorrel"})
			break
	await create_timer(0.4).timeout
	await _frames(20)
	return _sent(net, "attack")

func _hand() -> void:
	for y in ["2014", "2024"]:
		var ch := _wiz(y, ["Arcane Hand"])
		var ss = await _sheet(ch)
		await _cast(ss, "Arcane Hand", 6)
		var id := str(SrdSpells.summons_on(ch)[0].id)
		net.table_tokens().append({"id": id, "name": "Arcane Hand", "of": net.my_id(), "c": 5, "r": 4})
		ss.said = ""
		ss._summon_info("Arcane Hand")
		ok("%s Arcane Hand: its AC and hit points on its card" % y, str(ss.said).contains("AC 20 and %d hit points" % int(Rules.compute(ch).hitPoints.max)), ss.said)
		var a := await _hand_turn(ss, "Crush")
		var lo := 7 if y == "2014" else 9  # 4d6 + 3, or 6d6 + 3, with a level 6 slot
		ok("…crush: no roll to hit, no save", a.size() == 1 and a[0].save == false and not a[0].has("roll") and str(a[0].type) == "bludgeoning" and int(a[0].dmg) >= lo and int(a[0].dmg) <= (27 if y == "2014" else 39), a)
		ok("…its dice by the slot", str(ss.said).contains("4d6" if y == "2014" else "6d6"), ss.said)
		a = await _hand_turn(ss, "Grapple")
		if y == "2024":
			ok("…grapple: a DEX save, or Grappled", a.size() == 1 and a[0].save_ab == "dex" and a[0].cond == ["Grappled"], a)
			a = await _hand_turn(ss, "Push")
			ok("…push: a STR save, or 20 ft", a.size() == 1 and a[0].save_ab == "str" and str(a[0].get("fail", "")).contains("20 ft"), a)
			net.fight = _fight("me1")
			var e: Dictionary = Fight.entry(net.fight, "b1")
			e.merge({"conds": [{"n": "Grappled", "left": -1}], "src": {"Grappled": {"id": "me1"}}, "by_spell": {"Grappled": {"dev": net.my_id(), "spell": "Arcane Hand"}}}, true)
			ok("…the hand holds it, you don't drag it along", Reminders.grip(net, e).is_empty() and Reminders.by(net, e, "Grappled").get("spell", "") == "Arcane Hand", Reminders.grip(net, e))
			net.fight = {}
		else:
			ok("…grapple: the hand's Strength (+8), with advantage on a Medium one", a.is_empty() and str(ss.said).contains("+ 8 =") and str(ss.said).contains("s Medium or smaller: 1d20"), ss.said)
			a = await _hand_turn(ss, "Push")
			ok("…push: up to 20 ft", str(ss.said).contains("pushed up to 20 ft"), ss.said)
		await _bye(ss)
	parts += 1

# The DM's own card: a zombie, then a goblin, attacking a player with Dispel Evil and Good on.
func _dm() -> void:
	var ch := _wiz("2014", ["Dispel Evil and Good"])
	ItemPlay.add_spell(ch, {"name": "Dispel Evil and Good", "level": 5, "by": "Wren", "from": ""})
	var toks := [{"id": "g1", "name": "Zombie", "art": "zombie", "ed": "2014", "hp": 30, "hp_max": 30, "target": "wren", "c": 11, "r": 10},
		{"id": "g2", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "target": "wren", "c": 9, "r": 10}, {"id": "wren", "name": "Wren", "owner": "dev1", "c": 10, "r": 10}]
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://t.jpg", "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
	net.role = "host"
	net.away = {"dev1": {"char": "Wren", "name": ""}}
	net.sheets["dev1"] = ch
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var dis := func(k: int) -> String:
		var st: Dictionary = Monsters.of(toks[k])
		return str(DmCard.adv_rules(mv, toks[k], st, {"name": "Slam", "desc": "Melee Weapon Attack: +3 to hit, reach 5 ft., one target.", "hit": 3, "dmg": []}).get("dis", []))
	ok("the DM's card: the zombie has disadvantage, the goblin hasn't", dis.call(0).contains("Dispel Evil and Good") and not dis.call(1).contains("Dispel Evil and Good"), [dis.call(0), dis.call(1)])
	mv.queue_free()
	await _frames()
	parts += 1
