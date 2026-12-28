# The damage and turn rules Duet's SRD gap list found wrong (2026-12-20, docs/srd-gaps-2026-12-20.md),
# and what a helper noticed beside them: a cantrip's attack in armour worn untrained, the 2024 shield's
# AC behind untrained armour, and the DM's Undo of the hit that set off Relentless Endurance. Each check
# here fails without its fix. No character file needed: each sheet is built in code.
# Run through tests/all.sh (srd_damage), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Fight := preload("res://core/fight.gd")
const ItemPlay := preload("res://core/item_play.gd")
const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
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

# A fight with this player and the bandit, on this player's turn; new_turn() brings the next one.
var ff := {}

func _fight_on() -> void:
	ff = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.device_id())
	Fight.set_init(ff, "me1", 18, 14)
	Fight.set_init(ff, "b1", 1, 1)
	Fight.next(ff)
	net.fight = ff
	net.my_turn()

func _new_turn() -> void:
	Fight.next(ff)
	Fight.next(ff)
	net.my_turn()

func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

# roll_later (the concentration line's Damage), its "who does it hit?" answered with the bandit.
# What went to the DM, and whether it asked at all.
func _later(ss: Node, n: String) -> Dictionary:
	net._out.clear()
	ss.roll_later(_idx(ss, n))
	await _frames()
	var hq: Array = root.get_children().filter(func(x): return x.get_script() == load("res://ui/heal_pick.gd"))
	if hq.size():
		hq[0]._finish({"to": [{"kind": "token", "id": "b1", "name": "Sorrel"}]})
	await _frames()
	return {"asked": hq.size() > 0, "sent": _sent(net, "attack")}

func _labels_of(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if n != null else []

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _ask_type(n: String, l: Array, last: String, w := {}, q := \"which type?\", h := \"\") -> String:\n\treturn \"no\" if n == \"Call Lightning\" else await super(n, l, last, w, q, h)\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \"\"\n" \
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
	net._fix("re2", 3, "Half")
	ok("…the DM giving back only part of it, still enough to drop them: still spent, 1 HP", int(orc.resources[0].used) == 1 and hp_of.call() == 1, [hp_of.call(), orc.resources])
	# A reaction comes before the damage: with what's left they were never at 0, so it was never used (it stayed spent
	# till 2026-12-26, with 11 HP for the 5 they should have).
	net._fix("re2", 7, "Half")
	ok("…and when what's left doesn't drop them: 5 HP, unused again", int(orc.resources[0].used) == 0 and hp_of.call() == 5, [hp_of.call(), orc.resources])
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

	# --- #5: a concentration spell's damage again on later turns, with no new slot (SRD 5.1 / 5.2 Call
	# Lightning, Heat Metal, Vampiric Touch, Sunbeam: on your turn, with what its text says;
	# Wall of Fire, Insect Plague, 2024 Moonbeam: when a creature sets it off) ---
	for y in ["2014", "2024"]:
		var dc := _pc(y)
		var whens := ["Call Lightning", "Heat Metal", "Vampiric Touch", "Sunbeam", "Wall of Fire", "Insect Plague"].map(func(n): return SrdSpells.damage_when(dc, n))
		ok("%s: Call Lightning, Heat Metal, Vampiric Touch, Sunbeam, Wall of Fire, Insect Plague come again" % y, whens.all(func(w): return w == "again"), whens)
		ok("%s: Heat Metal again takes a bonus action, Call Lightning and Vampiric Touch the action, Wall of Fire nothing of yours" % y,
			SrdSpells.again_cost(dc, "Heat Metal") == "bonus" and SrdSpells.again_cost(dc, "Call Lightning") == "action" and SrdSpells.again_cost(dc, "Vampiric Touch") == "action"
			and SrdSpells.again_cost(dc, "Wall of Fire") == "", [SrdSpells.again_cost(dc, "Heat Metal"), SrdSpells.again_cost(dc, "Call Lightning")])
	ok("Moonbeam: 2014's later (SRD 5.1: no damage as it appears), 2024's again", SrdSpells.damage_when(_pc("2014"), "Moonbeam") == "later"
		and SrdSpells.damage_when(_pc("2024"), "Moonbeam") == "again")
	var dr := _pc("2014", "Druid", 9, {"spells": _srd(["Call Lightning", "Heat Metal", "Moonbeam", "Vampiric Touch"], "2014", "Druid"), "spellSlots": SLOTS.duplicate(true)})
	var ds = await _table_sheet(dr)
	_fight_on()
	var cl0: Array = await _cast_named(ds, "Call Lightning", 4)
	var cli := _idx(ds, "Call Lightning")
	var slots4 := int(dr.spellSlots.standard[3].used)
	ok("2014 Call Lightning cast with a 4th-level slot: rolled and sent now, as before (a DEX save)", cl0.size() == 1 and str(cl0[0].get("save_ab", "")) == "dex"
		and int(cl0[0].get("dmg", 0)) >= 4, cl0)
	ok("…the level it was cast at kept, and the cast says how it comes again", int(dr.spells[cli].get("castAt", 0)) == 4
		and str(ds.toasts[-1][1]).contains("Again on your later turns"), [dr.spells[cli].get("castAt"), ds.toasts[-1]])
	var cline: Control = ds.conc_line_ui()
	ok("…the concentration line has Damage", "Damage" in _labels_of(cline), _labels_of(cline))
	if cline != null:
		cline.free()
	_new_turn()
	var again: Dictionary = await _later(ds, "Call Lightning")
	var cl1: Array = again.sent
	ok("its next turn, Damage: 4d10 lightning (the 4th-level slot's) to the bandit, a DEX save, no slot spent", again.asked and cl1.size() == 1 and int(cl1[0].get("dmg", 0)) >= 4
		and str(cl1[0].get("save_ab", "")) == "dex" and int(dr.spellSlots.standard[3].used) == slots4, [again, dr.spellSlots.standard[3]])
	ok("…it took the turn's action", net.turn.get("action", false) == true and (net.turn.get("did", []) as Array).has("Call Lightning again"), net.turn)
	var twice: Dictionary = await _later(ds, "Call Lightning")
	ok("…again the same turn: refused, nothing asked or sent (the action is used)", not twice.asked and twice.sent.is_empty(), twice)
	# Heat Metal: a bonus action.
	_new_turn()
	await _cast_named(ds, "Heat Metal")
	_new_turn()
	var hm: Dictionary = await _later(ds, "Heat Metal")
	ok("2014 Heat Metal again: 2d8 fire with no save, the bonus action used, the action still free", hm.sent.size() == 1 and hm.sent[0].get("save", true) == false
		and net.turn.get("bonus", false) == true and net.turn.get("action", false) != true, [hm, net.turn])
	# Vampiric Touch: its attack again, with a roll to hit.
	_new_turn()
	ds.d20s = [15]
	await _cast_named(ds, "Vampiric Touch")
	_new_turn()
	ds.rolled.clear()
	ds.d20s = []
	var vt0: Dictionary = await _later(ds, "Vampiric Touch")
	ok("2014 Vampiric Touch again, the to-hit pad closed: nothing sent, the action kept", ds.rolled == ["Vampiric Touch to hit"] and vt0.sent.is_empty()
		and net.turn.get("action", false) != true, [ds.rolled, vt0, net.turn])
	ds.d20s = [15]
	var vt: Dictionary = await _later(ds, "Vampiric Touch")
	ok("…rolled: a melee spell attack (its roll to the DM's card, against the AC), 3d6 necrotic, the action used", vt.sent.size() == 1 and int(vt.sent[0].get("roll", -1)) > 15
		and str(vt.sent[0].get("type", "")) == "necrotic" and int(vt.sent[0].get("dmg", 0)) >= 3 and net.turn.get("action", false) == true, [vt, net.turn])
	_new_turn()
	ds.d20s = [1]
	var vt1: Dictionary = await _later(ds, "Vampiric Touch")
	ok("…a natural 1: a miss, nothing sent, the action spent all the same", vt1.sent.is_empty() and net.turn.get("action", false) == true, [vt1, net.turn])
	# 2014 Moonbeam: its damage comes when a creature sets it off, nothing of your turn.
	_new_turn()
	await _cast_named(ds, "Moonbeam")
	_new_turn()
	var mb: Dictionary = await _later(ds, "Moonbeam")
	ok("2014 Moonbeam's damage later (a creature starts its turn in it): sent, nothing of your turn taken", mb.sent.size() == 1 and net.turn.get("action", false) != true
		and net.turn.get("bonus", false) != true, [mb, net.turn])
	net.fight = {}
	net.turn = {}
	ds.queue_free()
	await _frames()

	# --- #21: Haste's lethargy when it ends. SRD 5.1: "can't move or take actions until after its next
	# turn"; SRD 5.2: "Incapacitated and has a Speed of 0 until the end of its next turn" ---
	var tired_of := func(c: Dictionary) -> Array: return ItemPlay.records(c).filter(func(r): return str(r.get("name", "")).begins_with("Lethargy"))
	var haste := {"name": "Haste", "by": "Eri", "from": "dev-eri", "conc": "Haste", "level": 3}
	var f24 := _pc("2024", "Fighter", 5)
	var fs = await _table_sheet(f24)
	_fight_on()
	net._buzz_turn()  # Wren's turn, seen
	Fight.next(ff)
	net._buzz_turn()  # the bandit's
	ItemPlay.add_spell(f24, haste.duplicate())
	ItemPlay.end_spell(f24, "Haste", "dev-eri")  # Eri's concentration broke on the bandit's turn
	ok("2024 Haste on Wren ends on the bandit's turn: Lethargy (Haste ended) on Status, Incapacitated, Speed 0", tired_of.call(f24).size() == 1
		and str(tired_of.call(f24)[0].name) == "Lethargy (Haste ended)" and Play.has_condition(f24, "Incapacitated") and Play.speed_zero(f24) != "", [ItemPlay.records(f24), Play.conditions(f24)])
	Fight.next(ff)
	net.my_turn()
	net._buzz_turn()
	ok("…Wren's next turn: still Incapacitated, the turn lock says so, Status: until the end of this turn", Play.has_condition(f24, "Incapacitated")
		and net.act_block("action").contains("Incapacitated") and net.act_block("bonus").contains("Incapacitated") and tired_of.call(f24).size() == 1
		and ItemPlay.time_line(f24, tired_of.call(f24)[0]) == "until the end of this turn", [net.act_block("action"), tired_of.call(f24)])
	ItemPlay.prune(f24, str(ff.id), int(ff.round))
	ok("…a look at Status meanwhile doesn't end it", tired_of.call(f24).size() == 1, ItemPlay.records(f24))
	Fight.next(ff)
	net._buzz_turn()
	ok("…that turn over: not Incapacitated, it can move again, gone from Status", not Play.has_condition(f24, "Incapacitated") and Play.speed_zero(f24) == ""
		and tired_of.call(f24).is_empty(), [Play.conditions(f24), ItemPlay.records(f24)])
	# An Incapacitated already on from something else stays when the lethargy ends.
	Play.set_condition(f24, "Incapacitated", true)
	ItemPlay.add_spell(f24, haste.duplicate())
	ItemPlay.end_spell(f24, "Haste", "dev-eri")
	Fight.next(ff)
	net.my_turn()
	net._buzz_turn()
	Fight.next(ff)
	net._buzz_turn()
	ok("…an Incapacitated put on before it (the DM's) stays after it", tired_of.call(f24).is_empty() and Play.has_condition(f24, "Incapacitated"), [Play.conditions(f24), ItemPlay.records(f24)])
	Play.set_condition(f24, "Incapacitated", false)
	# The app closed through the turn it was to end with: over at the next turn's start.
	ItemPlay.add_spell(f24, haste.duplicate())
	ItemPlay.end_spell(f24, "Haste", "dev-eri")
	Fight.next(ff)
	net.my_turn()
	net._buzz_turn()  # armed for this turn
	net._leth_key = ""  # (the app restarts: it never saw this turn end)
	Fight.next(ff)
	Fight.next(ff)
	net.my_turn()
	net._buzz_turn()
	ok("…its turn's end missed (the app closed): over at the start of the next", tired_of.call(f24).is_empty() and not Play.has_condition(f24, "Incapacitated"), ItemPlay.records(f24))
	net.fight = {}
	net._buzz_turn()
	fs.queue_free()
	await _frames()
	# 2014: your own Haste on you ends on your turn (you cast another concentration spell): no action or
	# move through your next turn, and no bonus action (SRD 5.1: "anything that deprives you of your ability to
	# take actions also prevents you from taking a bonus action"); reactions stay.
	var w14 := _pc("2014", "Wizard", 5)
	var ws14 = await _table_sheet(w14)
	_fight_on()
	net._buzz_turn()
	ItemPlay.add_spell(w14, {"name": "Haste", "by": "", "from": "", "conc": "Haste", "level": 3})
	Play.concentrate(w14, "Bless", str(ff.id), 1)
	ItemPlay.conc_check(w14, "Bless")
	ok("2014 Haste on yourself ends on your turn: no action, no attack, no move, no bonus action; a reaction is still yours", tired_of.call(w14).size() == 1
		and net.act_block("action").contains("Lethargy") and net.act_block("attack").contains("Lethargy") and Play.speed_zero(w14).begins_with("Lethargy")
		and net.act_block("bonus").contains("Lethargy") and net.act_block("reaction") == "" and not Play.has_condition(w14, "Incapacitated"),
		[net.act_block("action"), net.act_block("bonus"), Play.speed_zero(w14), Play.conditions(w14)])
	Fight.next(ff)
	net._buzz_turn()
	ok("…that turn over: still on (it lasts until after your next turn)", tired_of.call(w14).size() == 1, ItemPlay.records(w14))
	Fight.next(ff)
	net.my_turn()
	net._buzz_turn()
	ok("…your next turn: still no action", net.act_block("action").contains("Lethargy"), net.act_block("action"))
	Fight.next(ff)
	net._buzz_turn()
	ok("…after it: over", tired_of.call(w14).is_empty() and Play.speed_zero(w14) == "", ItemPlay.records(w14))
	net.fight = {}
	net._buzz_turn()
	ws14.queue_free()
	await _frames()
	# Potions of Speed: 2014's is the haste spell's effect, its lethargy too; 2024's is "without suffering
	# the wave of lethargy".
	for y in ["2014", "2024"]:
		var pc := _pc(y)
		ItemPlay.drink(pc, {"id": "ps", "name": "Potion of Speed"})
		ItemPlay.end(pc, str(ItemPlay.records(pc)[0].key))
		ok("%s Potion of Speed over: %s" % [y, "its lethargy" if y == "2014" else "no lethargy"], tired_of.call(pc).size() == (1 if y == "2014" else 0), ItemPlay.records(pc))
	# Out of a fight: a minute of the clock. A rest, or the fight's end, brings none.
	var o := _pc("2024")
	ItemPlay.add_spell(o, haste.duplicate())
	ItemPlay.end_spell(o, "Haste", "dev-eri")
	ItemPlay.prune(o, "", -1)
	ok("2024, no fight: Haste ends, the lethargy's on", tired_of.call(o).size() == 1 and Play.has_condition(o, "Incapacitated"), ItemPlay.records(o))
	if tired_of.call(o).size():
		tired_of.call(o)[0]["at"] = int(Time.get_unix_time_from_system()) - 61
	ItemPlay.prune(o, "", -1)
	ok("…a minute later: over, not Incapacitated", tired_of.call(o).is_empty() and not Play.has_condition(o, "Incapacitated"), [ItemPlay.records(o), Play.conditions(o)])
	ItemPlay.add_spell(o, haste.duplicate())
	ItemPlay.rest(o, false)
	var fo := _pc("2014")
	ItemPlay.add_spell(fo, haste.merged({"fight": "f1", "round": 1, "rounds": 10}))
	ItemPlay.end_of_fight(fo, "f1")
	ok("…Haste ended by a rest, or with its fight: no lethargy", tired_of.call(o).is_empty() and tired_of.call(fo).is_empty() and ItemPlay.records(fo).is_empty(),
		[ItemPlay.records(o), ItemPlay.records(fo)])

	net.fight = {}
	net.role = ""
	net.ch = {}

	print("srd_damage: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
