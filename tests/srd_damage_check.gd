# The damage and turn rules Duet's SRD gap list found wrong (2026-12-20, docs/srd-gaps-2026-12-20.md),
# and what a helper noticed beside them: a cantrip's attack in armour worn untrained, the 2024 shield's
# AC behind untrained armour, and the DM's Undo of the hit that set off Relentless Endurance. Each check
# here fails without its fix. No character file needed: each sheet is built in code.
# Run through tests/all.sh (srd_damage), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

static func _pc(year: String, cls := "Fighter", level := 5, more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 16}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

# What a guest's net sent: the messages of kind t ("attack": each r).
static func _sent(net, t: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else m)

# A sheet at a table as a guest, out of a fight, aimed at a bandit: its aims and areas answered by
# the check (no question on screen), its to-hit rolls and toasts kept.
var net
var Sub := GDScript.new()

func _table_sheet(ch: Dictionary, more_tokens := []) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 30}] + more_tokens}]
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.turn = {}
	var ss = Sub.new().setup(ch)
	root.add_child(ss)
	await _frames()
	return ss

# The free rules' own spells of that year, as the class's.
static func _srd(names: Array, year: String, cls := "Wizard") -> Array:
	return names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true))

const SLOTS := {"standard": [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0},
	{"level": 5, "max": 9, "used": 0}, {"level": 6, "max": 9, "used": 0}, {"level": 7, "max": 9, "used": 0}, {"level": 8, "max": 9, "used": 0}, {"level": 9, "max": 9, "used": 0}]}

# Casts the spell of that name (at its lowest level, or lv); what went to the DM ("attack" messages).
func _cast_named(ss: Node, n: String, lv := 0) -> Array:
	var si := -1
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			si = j
	net._out.clear()
	await ss._cast(si, lv if lv > 0 else maxi(1, int(ss.s.spells[si].level)))
	await _frames()
	return _sent(net, "attack")

func _spell(ss: Node, n: String) -> Dictionary:
	for sp in ss.s.spells:
		if str(sp.name) == n:
			return sp
	return {}

# The DM's card's latest row ({options, note, type…}: ui/hit_card.gd player_attack), or {}.
func _dm_row() -> Dictionary:
	var box = root.get_node_or_null("HitCards/Box")
	var out := {}
	for c in (box.get_children() if box != null else []):
		if c.has_meta("s") and not c.is_queued_for_deletion():
			out = c.get_meta("s")
	return out

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\n" \
		+ "var rolled := []\nvar d20s := []\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\trolled.append(title)\n\tif d20s.is_empty():\n\t\treturn []\n\tvar d: int = d20s.pop_front()\n\treturn [\"To hit: d20 (%d) + %d = %d\" % [d, bonus, d + bonus], d + bonus, d, []]\n" \
		+ "var toasts := []\nfunc _toast(title: String, detail, total, seconds := 4.0) -> void:\n\ttoasts.append([title, str(detail)])\n"
	Sub.reload()

	# --- a cantrip's attack (the rail, the Attacks card) in armour worn without its training: not cast,
	# as _cast (SRD 5.1 and 5.2: no spellcasting in armour you're not trained with) ---
	var chain_it := {"id": "cm", "name": "Chain Mail", "equipped": true, "armor": {"type": "heavy", "ac": 16}}
	var daggers := [{"type": "proficiency", "subType": "daggers"}]  # proficiencies listed, no armour's
	for y in ["2014", "2024"]:
		var wz := _pc(y, "Wizard", 5, {"items": [chain_it.duplicate(true)], "modifiers": daggers.duplicate(true), "spells": _srd(["Fire Bolt"], y)})
		var ws = await _table_sheet(wz)
		var fbs: Array = ws.s.attacks.filter(func(a): return str(a.name) == "Fire Bolt")
		var fb: Dictionary = fbs[0] if fbs.size() else {}
		await ws.rail_attack(fb)
		await ws._roll_attack(fb)
		ok("%s Fire Bolt from the rail and the Attacks card in untrained chain mail: no roll, and why" % y, fbs.size() == 1 and ws.rolled.is_empty()
			and ws.toasts.size() == 2 and ws.toasts.all(func(x): return str(x[1]).contains("not trained")), [ws.rolled, ws.toasts])
		wz.items[0].equipped = false
		await ws.rail_attack(fb)
		ok("…out of it: rolled", ws.rolled.size() == 1, ws.rolled)
		ws.queue_free()
		await _frames()

	# --- the 2024 shield's AC without its training, whatever armour comes before it in the gear ---
	var shield_it := {"id": "sh", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}
	var leather := {"id": "la", "name": "Leather Armor", "equipped": true, "armor": {"type": "light", "ac": 11}}
	var ac_of := func(c: Dictionary) -> int: return int(Rules.compute(c).armorClass.total)
	var lone := _pc("2024", "Wizard", 5, {"items": [shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	var after := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	var none := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true)], "modifiers": daggers.duplicate(true)})
	ok("2024: an untrained shield alone gives no AC (10 + DEX 1 = 11)", ac_of.call(lone) == 11, ac_of.call(lone))
	ok("…untrained leather before it in the gear: still no AC from the shield (12, as without it)", ac_of.call(after) == ac_of.call(none) and ac_of.call(none) == 12,
		[ac_of.call(after), ac_of.call(none), Rules.compute(after).armorClass.parts])
	var trained := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": [{"type": "proficiency", "subType": "shields"}]})
	ok("…trained with shields (not the leather): its +2 counts", ac_of.call(trained) == 14, ac_of.call(trained))
	var old := _pc("2014", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	ok("2014 keeps a shield's AC untrained (its cost is the disadvantage and no spells)", ac_of.call(old) == 14, ac_of.call(old))

	# --- the DM's Undo of the hit that set off Relentless Endurance: unused again, its counter back ---
	var Effects = load("res://core/effects.gd")
	var orc := _pc("2014", "Fighter", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}],
		"resources": [{"name": "Relentless Endurance", "max": 1, "used": 0, "reset": "long"}]})
	var os = await _table_sheet(orc)
	var hp_of := func() -> int: return int(Rules.compute(orc).hitPoints.current)
	var hp0: int = hp_of.call()
	net.take_hit({"id": "re1", "from": "Ogre", "dmg": hp0 + 5, "type": "bludgeoning"})
	ok("a hit to 0 HP: Relentless Endurance, 1 HP, its counter spent", hp_of.call() == 1 and int(orc.resources[0].used) == 1, [hp_of.call(), orc.resources])
	net._fix("re1", -1, "Undo")
	ok("…the DM's Undo: HP back, its counter back and not marked used", hp_of.call() == hp0 and int(orc.resources[0].used) == 0
		and not (orc.state.get("effectsUsed", {}) as Dictionary).get("Relentless Endurance", false), [hp_of.call(), orc.resources, orc.state.get("effectsUsed")])
	ok("…so the next drop to 0 has it again", Effects.fire(orc, "zero_hp") == "Relentless Endurance")
	Play.long_rest(orc)
	net.take_hit({"id": "re2", "from": "Ogre", "dmg": hp0 + 5, "type": "bludgeoning"})
	net._fix("re2", 10, "Half")
	ok("…the DM giving back only part of it: still spent", int(orc.resources[0].used) == 1, orc.resources)
	os.queue_free()
	await _frames()

	# --- #7: two damage parts (SRD 5.1 / 5.2 Ice Storm, Flame Strike, Meteor Swarm): both rolled, each
	# through the creature's resistances, each halved on a save ---
	for y in ["2014", "2024"]:
		var ist: Dictionary = SrdSpells.find("Ice Storm", y).get("damage", {})
		var ms: Dictionary = SrdSpells.find("Meteor Swarm", y).get("damage", {})
		ok("%s Ice Storm: %s bludgeoning and 4d6 cold; Meteor Swarm: 20d6 fire and 20d6 bludgeoning" % [y, "2d8" if y == "2014" else "2d10"],
			str(ist.get("dice")) == ("2d8" if y == "2014" else "2d10") and str(U.dg(ist, "plus").get("dice")) == "4d6" and str(U.dg(ist, "plus").get("type")) == "cold"
			and str(U.dg(ms, "plus").get("dice")) == "20d6" and str(U.dg(ms, "plus").get("type")) == "bludgeoning", [ist, ms])
	var pr := _pc("2014", "Cleric", 11, {"spells": _srd(["Flame Strike", "Ice Storm"], "2014", "Cleric"), "spellSlots": SLOTS.duplicate(true)})
	var ps = await _table_sheet(pr)
	var fs14 := _spell(ps, "Flame Strike")
	var Sheet = load("res://ui/sheet.gd")
	ok("2014 Flame Strike with a 6th-level slot: 5d6 fire and 4d6 radiant (the fire grows: \"your choice\", the app's pick)",
		Sheet.dice_at(fs14, "4d6", 6) == "5d6" and Sheet.plus_dice(fs14, SrdSpells.plus_of(pr, fs14), 6) == "4d6", Sheet.plus_dice(fs14, SrdSpells.plus_of(pr, fs14), 6))
	ok("…its numbers on the spell's row: DEX and both parts' dice", ps._spell_numbers(fs14).ends_with("4d6 + 4d6"), ps._spell_numbers(fs14))
	var fs24: Dictionary = _srd(["Flame Strike"], "2024", "Cleric")[0]
	ok("2024 Flame Strike with a 6th-level slot: 6d6 fire and 6d6 radiant (both grow)", Sheet.plus_dice(fs24, SrdSpells.plus_of(_pc("2024"), fs24), 6) == "6d6",
		Sheet.plus_dice(fs24, SrdSpells.plus_of(_pc("2024"), fs24), 6))
	var sent: Array = await _cast_named(ps, "Ice Storm")
	var ice: Dictionary = sent[0] if sent.size() == 1 else {}
	ok("2014 Ice Storm cast at the bandit: 2d8 bludgeoning and 4d6 cold to the DM, a DEX save for half",
		str(ice.get("type", "")) == "bludgeoning" and int(ice.get("dmg", 0)) in range(2, 17) and str(ice.get("type2", "")) == "cold" and int(ice.get("dmg2", 0)) in range(4, 25)
		and str(ice.get("save_ab", "")) == "dex" and ice.get("half", false) == true, sent)
	ok("…both dice in its History line", (ice.get("rolls", []) as Array).filter(func(x): return str(x).contains("damage")).size() == 2, ice.get("rolls"))
	ok("…the toast says both, and the big number is their sum", str(ps.toasts[-1][1]).contains("bludgeoning") and str(ps.toasts[-1][1]).contains("cold"), ps.toasts[-1])
	# D&D Beyond's Ice Storm has its first damage only: the free rules' second part, by its name.
	var ddb := {"name": "Ice Storm", "level": 4, "damage": {"dice": "2d8", "type": "Bludgeoning", "scaling": "slot-level", "steps": [{"level": 5, "dice": "1d8"}]}}
	ok("D&D Beyond's Ice Storm (bludgeoning only): its 4d6 cold from the free rules", str(SrdSpells.plus_of(pr, ddb).get("dice", "")) == "4d6"
		and str(SrdSpells.plus_of(pr, ddb).get("type", "")) == "cold", SrdSpells.plus_of(pr, ddb))
	ps.queue_free()
	await _frames()
	# The DM's card: 10 bludgeoning and 14 cold on a dretch (it resists cold, SRD 5.1): 10 + 7 = 17 on a
	# failed save; saved, half of each: 5 + 3 = 8.
	var dm_ch := _pc("2014")
	var dms = await _table_sheet(dm_ch, [{"id": "d1", "name": "Grub", "art": "dretch", "c": 5, "r": 5, "hp": 18}])
	var HitCard = load("res://ui/hit_card.gd")
	HitCard.player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), {"id": "is1", "to_id": "d1", "save": true, "save_ab": "dex", "dc": 40, "half": true,
		"dmg": 10, "type": "bludgeoning", "dmg2": 14, "type2": "cold", "attack": "Ice Storm", "who": "Eri", "dev": "dev-eri"}, net)
	await _frames()
	var row := _dm_row()
	var opts: Array = row.get("options", [])
	ok("the DM's card, Ice Storm on a dretch: fails the save, 17 (its cold halved, the bludgeoning not)", opts.size() >= 2 and int(opts[0].k) == 17 and int(row.get("pick", -1)) == 0
		and str(row.get("note", "")).contains("resists cold") and str(row.get("type", "")) == "bludgeoning and cold", row)
	ok("…saved: half of each, then its resistance: 5 + 3 = 8", opts.size() >= 2 and int(opts[1].k) == 8, opts)
	var hc = root.get_node_or_null("HitCards")
	if hc != null:
		hc.free()
	dms.queue_free()
	await _frames()
	# A player caught in another's Ice Storm (their device, take_hit): a raging barbarian resists the
	# bludgeoning, not the cold: 5 + 14 = 19; made the save: 2 + 7 = 9.
	var brb := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage"}], "state": {"effects": ["Rage"]}})
	var bs = await _table_sheet(brb)
	var h1 := {"id": "ice1", "from": "Eri's Ice Storm", "attack": "Ice Storm", "dmg": 10, "type": "bludgeoning", "dmg2": 14, "type2": "cold", "magic": true}
	net.take_hit(h1)
	ok("a raging barbarian in another player's Ice Storm takes 5 bludgeoning and 14 cold: 19", int(h1.get("taken", -1)) == 19, h1)
	var h2 := {"id": "ice2", "from": "Eri's Ice Storm", "attack": "Ice Storm", "dmg": 10, "type": "bludgeoning", "dmg2": 14, "type2": "cold", "magic": true,
		"save_ab": "dex", "dc": 1, "half": true}
	net.take_hit(h2)
	ok("…its DEX save made: half of each, the bludgeoning halved again: 2 + 7 = 9", int(h2.get("taken", -1)) == 9, h2)
	var hc2 = root.get_node_or_null("HitCards")
	if hc2 != null:
		hc2.free()
	bs.queue_free()
	await _frames()

	net.fight = {}
	net.role = ""
	net.ch = {}

	print("srd_damage: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
