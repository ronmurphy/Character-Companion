# The saves and rules Duet's SRD gap list found wrong (2026-12-20, docs/srd-gaps-2026-12-20.md):
# #1 save-only debuff spells send their condition to the DM, by rules year; #6 Heat Metal's and 2024
# Searing Smite's damage has no save; #9 2024 Bardic Inspiration's words; #13 Relentless Endurance's
# counter; #22 a 2024 untrained shield, and reaction spells in untrained armour; #24 2024 Divine Smite
# and one spell slot a turn; #18 2014 Dueling with two weapons. Each check here fails without its fix.
# No character file needed: each sheet is built in code.
# Run through tests/all.sh (srd_saves), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const InApp := preload("res://core/in_app.gd")
const Fight := preload("res://core/fight.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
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
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

# What a guest's net sent: the messages of kind t ("attack": each r; "fight_op": each op).
static func _sent(net, t: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m))

# A sheet at a table as a guest, out of a fight, aimed at a bandit: its aims and areas answered by
# the check (no question on screen).
var net
var Sub := GDScript.new()

func _table_sheet(ch: Dictionary) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 4, "r": 1, "hp": 30}]}]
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

# The free rules' own spells of that year (range, level, save, concentration), as the class's.
static func _srd(names: Array, year: String, cls := "Wizard") -> Array:
	return names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true))

const SLOTS := {"standard": [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0}]}

# Casts the spell of that name at its lowest level; what went to the DM ("attack" messages).
func _cast_named(ss: Node, n: String) -> Array:
	var si := -1
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			si = j
	net._out.clear()
	await ss._cast(si, maxi(1, int(ss.s.spells[si].level)))
	await _frames()
	return _sent(net, "attack")

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\n" \
		+ "var asks := []\nvar answers := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"which type?\", hint := \"\") -> String:\n\tasks.append([name, picks.duplicate(), hint])\n\treturn answers.pop_front() if answers.size() else \"\"\n"
	Sub.reload()

	# --- #1: a save-only debuff spell sends its condition to the DM's card, by the caster's year ---
	var sc := func(n: String, y: String) -> Array: return InApp.save_cond_of(n, y).get("cond", [])
	ok("Hypnotic Pattern, both years: Charmed and Incapacitated", sc.call("Hypnotic Pattern", "2014") == ["Charmed", "Incapacitated"] and sc.call("Hypnotic Pattern", "2024") == ["Charmed", "Incapacitated"],
		[sc.call("Hypnotic Pattern", "2014"), sc.call("Hypnotic Pattern", "2024")])
	for y in ["2014", "2024"]:
		ok("%s Fear: Frightened; Entangle and Web: Restrained; Banishment: Incapacitated" % y, sc.call("Fear", y) == ["Frightened"] and sc.call("Entangle", y) == ["Restrained"]
			and sc.call("Web", y) == ["Restrained"] and sc.call("Banishment", y) == ["Incapacitated"], [sc.call("Fear", y), sc.call("Entangle", y), sc.call("Web", y), sc.call("Banishment", y)])
	ok("Sleep and Color Spray in 2014: a pool of hit points, no save", InApp.save_cond_of("Sleep", "2014").get("pool") == "5d8" and InApp.save_cond_of("Color Spray", "2014").get("pool") == "6d10",
		[InApp.save_cond_of("Sleep", "2014"), InApp.save_cond_of("Color Spray", "2014")])
	ok("…2024 Sleep: Incapacitated; 2024 Color Spray: Blinded for its next turn", sc.call("Sleep", "2024") == ["Incapacitated"] and sc.call("Color Spray", "2024") == ["Blinded"]
		and int(InApp.save_cond_of("Color Spray", "2024").get("turns", 0)) == 1, [InApp.save_cond_of("Sleep", "2024"), InApp.save_cond_of("Color Spray", "2024")])
	ok("Stinking Cloud: Poisoned in 2024; 2014's takes the action, no condition", InApp.save_cond_of("Stinking Cloud", "2014").has("fail") and not InApp.save_cond_of("Stinking Cloud", "2014").has("cond") and sc.call("Stinking Cloud", "2024") == ["Poisoned"],
		[InApp.save_cond_of("Stinking Cloud", "2014"), InApp.save_cond_of("Stinking Cloud", "2024")])
	ok("Hold Person keeps its Paralyzed in both years", sc.call("Hold Person", "2014") == ["Paralyzed"] and sc.call("Hold Person", "2024") == ["Paralyzed"])
	ok("a 2024 note over the 2014 one (Entangle: Strength (Athletics))", str(InApp.save_cond_of("Entangle", "2024").get("note", "")).contains("Athletics")
		and not str(InApp.save_cond_of("Entangle", "2014").get("note", "")).contains("Athletics"))
	# Cast from the sheet at a table (a guest, out of a fight, aimed at a bandit): the DM's card gets the save.
	var debuffs := ["Hypnotic Pattern", "Fear", "Web", "Sleep", "Color Spray", "Stinking Cloud", "Banishment", "Entangle"]
	for y in ["2014", "2024"]:
		var ss = await _table_sheet(_pc(y, "Wizard", 7, {"spells": _srd(debuffs, y), "spellSlots": SLOTS.duplicate(true)}))
		var got := {}
		for n in debuffs:
			var at: Array = (await _cast_named(ss, n)).filter(func(r): return r.get("cond") is Array)
			got[n] = at[0] if at.size() == 1 else ({} if at.is_empty() else {"many": at})
		var cond_of := func(n: String) -> Array: return got[n].get("cond", []) if got[n] is Dictionary else []
		ok("%s Hypnotic Pattern at the bandit: a WIS save, Charmed and Incapacitated on a failure, held by concentration" % y, cond_of.call("Hypnotic Pattern") == ["Charmed", "Incapacitated"]
			and str(got["Hypnotic Pattern"].get("save_ab", "")) == "wis" and got["Hypnotic Pattern"].get("conc", false) == true and str(got["Hypnotic Pattern"].get("to_id", "")) == "b1", got["Hypnotic Pattern"])
		ok("%s Fear: Frightened, aimed as far as its 30-ft cone" % y, cond_of.call("Fear") == ["Frightened"] and ss.aims.any(func(a): return a == ["Fear", 30]), [got["Fear"], ss.aims])
		ok("%s Web (its fire comes later): Restrained on a failed DEX save, aimed first" % y, cond_of.call("Web") == ["Restrained"] and str(got["Web"].get("save_ab", "")) == "dex"
			and ss.aims.any(func(a): return a[0] == "Web"), [got["Web"], ss.aims])
		ok("%s Entangle: Restrained; Banishment: Incapacitated" % y, cond_of.call("Entangle") == ["Restrained"] and cond_of.call("Banishment") == ["Incapacitated"], [got["Entangle"], got["Banishment"]])
		if y == "2014":
			ok("2014 Sleep, Color Spray: no save sent; Stinking Cloud: a CON save, no condition (SRD 5.1 p. 182)", got["Sleep"].is_empty() and got["Color Spray"].is_empty() and str(got["Stinking Cloud"].get("save_ab", "")) == "con" and cond_of.call("Stinking Cloud").is_empty(),
				[got["Sleep"], got["Color Spray"], got["Stinking Cloud"]])
		else:
			ok("2024 Sleep: Incapacitated on a failed WIS save", cond_of.call("Sleep") == ["Incapacitated"] and str(got["Sleep"].get("save_ab", "")) == "wis", got["Sleep"])
			ok("2024 Color Spray: Blinded on a failed CON save, for one of its turns (no concentration)", cond_of.call("Color Spray") == ["Blinded"] and int(got["Color Spray"].get("cond_left", -1)) == 1
				and got["Color Spray"].get("conc", true) == false, got["Color Spray"])
			ok("2024 Stinking Cloud: Poisoned, for one of its turns", cond_of.call("Stinking Cloud") == ["Poisoned"] and int(got["Stinking Cloud"].get("cond_left", -1)) == 1, got["Stinking Cloud"])
		if y == "2014":
			# Web placed on the map (not aimed): those in its area, never the one aimed at before.
			var two := [{"id": "b1", "name": "Sorrel"}, {"id": "b2", "name": "Kenny"}]
			ok("Web placed over two bandits: the condition goes to both", ss._save_cond_to({"origin": Vector2(4, 1), "monsters": two}) == two, ss._save_cond_to({"origin": Vector2(4, 1), "monsters": two}))
			ok("…placed with nobody listed (a phone's \"where does it go?\"): to nobody, not the bandit aimed at", ss._save_cond_to({"origin": Vector2(9, 9), "monsters": []}).is_empty())
			ok("…not placed: the one aimed at", ss._save_cond_to({}).map(func(tk): return str(tk.id)) == ["b1"])
		ss.queue_free()
		await _frames()
	# The DM's card: 2024 Color Spray's Blinded goes on the bandit's fight entry for one turn, not
	# until the DM takes it off.
	var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.device_id())
	Fight.set_init(f, "me1", 18, 14)
	Fight.set_init(f, "b1", 1, 1)
	Fight.next(f)
	net.fight = f
	net._out.clear()
	load("res://ui/hit_card.gd").player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), {"id": "cs1", "who": "Wren", "attack": "Color Spray", "to": "Sorrel", "to_id": "b1",
		"dmg": 0, "type": "", "save": true, "save_ab": "con", "dc": 30, "half": false, "cond": ["Blinded"], "cond_left": 1, "conc": false, "dev": "wrendev"}, net)
	await _frames()
	var ops: Array = _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond")
	ok("the DM's card: Blinded on for 1 turn (left 1)", ops.size() == 1 and str(ops[0].n) == "Blinded" and ops[0].on == true and int(ops[0].left) == 1, ops)
	net._out.clear()
	load("res://ui/hit_card.gd").player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), {"id": "hp1", "who": "Wren", "attack": "Hold Person", "to": "Sorrel", "to_id": "b1",
		"dmg": 0, "type": "", "save": true, "save_ab": "wis", "dc": 30, "half": false, "cond": ["Paralyzed"], "conc": true, "dev": "wrendev"}, net)
	await _frames()
	ops = _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "cond")
	ok("…Hold Person's Paralyzed still until its concentration ends (left -1)", ops.size() == 1 and int(ops[0].left) == -1 and str(ops[0].get("spell", "")) == "Hold Person", ops)
	net.fight = {}

	# --- #6: Heat Metal (both years) and 2024 Searing Smite: their damage has no save ---
	for y in ["2014", "2024"]:
		var bd = await _table_sheet(_pc(y, "Bard", 5, {"spells": _srd(["Heat Metal", "Shatter"], y, "Bard"), "spellSlots": SLOTS.duplicate(true)}))
		var hm: Array = await _cast_named(bd, "Heat Metal")
		ok("%s Heat Metal: its 2d8 fire goes to the DM as a hit, no save to take it to 0" % y, hm.size() == 1 and hm[0].get("save", true) == false and not hm[0].has("save_ab")
			and int(hm[0].get("dmg", 0)) >= 2, hm)
		var sh: Array = await _cast_named(bd, "Shatter")
		ok("%s Shatter still lets it save (half)" % y, sh.size() == 1 and sh[0].get("save", false) == true and str(sh[0].get("save_ab", "")) == "con" and sh[0].get("half", false) == true, sh)
		# Its fire again on a later turn (the concentration line's Damage: roll_later), to the bandit.
		net._out.clear()
		var hi := -1
		for j in bd.s.spells.size():
			if str(bd.s.spells[j].name) == "Heat Metal":
				hi = j
		bd.roll_later(hi)
		await _frames()
		var hq: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/heal_pick.gd"))
		if hq.size():
			hq[0]._finish({"to": [{"kind": "token", "id": "b1", "name": "Sorrel"}]})
		await _frames()
		var again: Array = _sent(net, "attack")
		ok("%s Heat Metal again on a later turn: no save either" % y, hq.size() == 1 and again.size() == 1 and again[0].get("save", true) == false and not again[0].has("save_ab"), [hq.size(), again])
		bd.queue_free()
		await _frames()
	var pal = await _table_sheet(_pc("2024", "Paladin", 5, {"spells": _srd(["Searing Smite"], "2024", "Paladin"), "spellSlots": SLOTS.duplicate(true)}))
	var ss24: Array = await _cast_named(pal, "Searing Smite")
	ok("2024 Searing Smite: the hit's extra 1d6 fire with no save (the save only ends its burning)", ss24.size() == 1 and ss24[0].get("save", true) == false and not ss24[0].has("save_ab")
		and int(ss24[0].get("dmg", 0)) >= 1, ss24)
	pal.queue_free()
	await _frames()

	# --- #9: what a bard's Bardic Inspiration tells the one who gets it, by the bard's year ---
	var TurnUI = load("res://ui/turn_ui.gd")
	var g14: String = TurnUI.gift_words(_pc("2014", "Bard", 5), 8)
	var g24: String = TurnUI.gift_words(_pc("2024", "Bard", 5), 8)
	ok("2014 bard: a d8 for one ability check, attack roll or save in the next 10 minutes", g14 == "a d8 to add to one ability check, attack roll or saving throw in the next 10 minutes", g14)
	ok("2024 bard: within the next hour, when they fail a D20 Test, added to the d20 (not 2014's 10 minutes)", g24.begins_with("a d8") and g24.contains("next hour") and g24.contains("fail a D20 Test")
		and g24.contains("add it to the d20") and not g24.contains("10 minutes"), g24)

	# --- #13: Relentless Endurance's own counter (D&D Beyond's, a PDF's) is spent, and a spent one stops it ---
	var Effects = load("res://core/effects.gd")
	var orc := _pc("2014", "Fighter", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}],
		"resources": [{"name": "Relentless Endurance", "max": 1, "used": 0, "reset": "long"}]})
	ok("dropped to 0: Relentless Endurance, and its counter spent (0 of 1 left)", Effects.fire(orc, "zero_hp") == "Relentless Endurance" and int(orc.resources[0].used) == 1, orc.resources)
	ok("…not again before a long rest", Effects.fire(orc, "zero_hp") == "" and int(orc.resources[0].used) == 1, orc.resources)
	Play.long_rest(orc)
	ok("…a long rest: the counter back, and it works again", int(orc.resources[0].used) == 0 and Effects.fire(orc, "zero_hp") == "Relentless Endurance", orc.resources)
	var orc24 := _pc("2024", "Barbarian", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}],
		"resources": [{"name": "Relentless Endurance", "max": 1, "used": 1, "reset": "long"}]})
	ok("its counter spent by hand (the DM ruled it used): no 1 HP from the app", Effects.fire(orc24, "zero_hp") == "" and int(orc24.resources[0].used) == 1, [orc24.resources, orc24.state])
	var orc_no := _pc("2014", "Fighter", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}]})
	ok("no counter on the sheet: once a long rest, as before", Effects.fire(orc_no, "zero_hp") == "Relentless Endurance" and Effects.fire(orc_no, "zero_hp") == "")

	# --- #22: armour without its training. SRD 5.2: an untrained shield only loses its AC; SRD 5.1:
	# a shield is armour, no spells. Reaction spells (Shield on the hit card) follow the same rule. ---
	var ItemRules = load("res://core/item_rules.gd")
	var Reactions = load("res://core/reactions.gd")
	var shield_it := {"id": "sh", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}
	var chain_it := {"id": "cm", "name": "Chain Mail", "equipped": true, "armor": {"type": "heavy", "ac": 16}}
	var daggers := [{"type": "proficiency", "subType": "daggers"}]  # proficiencies listed, no armour's
	var shield_spell := [{"name": "Shield", "level": 1, "source": "Wizard", "prepared": true, "castingTime": "1 reaction"}]
	var shield_offered := func(c: Dictionary) -> bool: return Reactions.for_hit(c, "slashing", {"roll": 15}).any(func(x): return str(x.get("name", "")) == "Shield")
	for y in ["2014", "2024"]:
		var wz := _pc(y, "Wizard", 5, {"items": [shield_it.duplicate(true)], "modifiers": daggers.duplicate(true),
			"spells": _srd(["Burning Hands"], y) + shield_spell.duplicate(true), "spellSlots": SLOTS.duplicate(true)})
		SrdSpells.fill(wz)
		ok("%s wizard with a shield, untrained: its AC rule still sees it" % y, ItemRules.untrained(wz) == "Shield")
		var fx: Dictionary = Play.d20_effects(wz, "save", "dex")
		var cast_ok: bool
		var ws = await _table_sheet(wz)
		await _cast_named(ws, "Burning Hands")
		cast_ok = int(wz.spellSlots.standard[0].used) == 1
		if y == "2024":
			ok("2024: no disadvantage, spells still cast, Shield still offered (SRD 5.2: no AC from it, nothing else)", ItemRules.untrained(wz, [], true) == ""
				and not fx.dis.any(func(d): return str(d).contains("not trained")) and cast_ok and shield_offered.call(wz), [fx, wz.spellSlots.standard[0], Reactions.for_hit(wz, "slashing", {"roll": 15})])
			ok("…and its AC still not counted", JSON.stringify(Rules.compute(wz).armorClass.parts).contains("not trained with shields"), Rules.compute(wz).armorClass)
		else:
			ok("2014: a shield is armour (SRD 5.1): disadvantage, no spells, no Shield on a hit", ItemRules.untrained(wz, [], true) == "Shield"
				and fx.dis.any(func(d): return str(d).contains("not trained")) and not cast_ok and not shield_offered.call(wz), [fx, wz.spellSlots.standard[0]])
		ws.queue_free()
		await _frames()
	for y in ["2014", "2024"]:
		var cw := _pc(y, "Wizard", 5, {"items": [chain_it.duplicate(true)], "modifiers": daggers.duplicate(true), "spells": shield_spell.duplicate(true), "spellSlots": SLOTS.duplicate(true)})
		SrdSpells.fill(cw)
		ok("%s wizard in chain mail without its training: no Shield spell on the hit card" % y, not shield_offered.call(cw), Reactions.for_hit(cw, "slashing", {"roll": 15}))
		cw.items[0].equipped = false
		ok("…out of it: Shield offered", shield_offered.call(cw), Reactions.for_hit(cw, "slashing", {"roll": 15}))

	# --- #24: 2024's Divine Smite from a hit is a spell: one spell slot a turn (SRD 5.2) ---
	var sword := {"name": "Longsword", "kind": "weapon", "notes": ""}
	for y in ["2024", "2014"]:
		var pc := _pc(y, "Paladin", 5, {"features": [{"name": "Paladin's Smite" if y == "2024" else "Divine Smite"}], "spells": _srd(["Command"], y, "Paladin"),
			"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 2, "used": 0}]}})
		var ps = await _table_sheet(pc)
		var ff: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.device_id())
		Fight.set_init(ff, "me1", 18, 14)
		Fight.set_init(ff, "b1", 1, 1)
		Fight.next(ff)
		net.fight = ff
		var new_turn := func() -> void:
			Fight.next(ff)
			Fight.next(ff)
			net.my_turn()
		net.my_turn()
		# A slotted smite first: the turn's slot is spent, so Command with a slot after it isn't cast.
		ps.answers = ["slot:1"]
		var sm: Dictionary = await ps._smite_roll(sword, false, net)
		var used1 := int(pc.spellSlots.standard[0].used)
		await _cast_named(ps, "Command")
		if y == "2024":
			ok("2024: a 1st-level smite on the hit, then Command with a slot: not cast (one slot a turn)", int(sm.get("add", 0)) > 0 and used1 == 1 and int(pc.spellSlots.standard[0].used) == 1
				and net.act_block("cast", 0, {"spell": ps.s.spells[0]}).contains("A spell slot is spent this turn already"), [sm, pc.spellSlots, net.turn.get("spells")])
		else:
			ok("2014: Divine Smite isn't a spell: Command still cast after it", int(sm.get("add", 0)) > 0 and used1 == 1 and int(pc.spellSlots.standard[0].used) == 2, [sm, pc.spellSlots])
		# The other order: Command with a slot first, then a hit.
		new_turn.call()
		await _cast_named(ps, "Command")
		ps.asks.clear()
		ps.answers = ["free" if y == "2024" else "slot:2"]
		sm = await ps._smite_roll(sword, false, net)
		var picks: Array = ps.asks[0][1] if ps.asks.size() else []
		if y == "2024":
			ok("2024: Command with a slot, then a hit: only the free smite offered, and it says why", picks == ["free", "no"] and str(ps.asks[0][2]).contains("the free one only")
				and int(sm.get("add", 0)) > 0, [ps.asks, sm])
			# Next turn: the free one used, a slot spent on Command: nothing to offer, and the hit says so.
			new_turn.call()
			await _cast_named(ps, "Command")
			ps.asks.clear()
			sm = await ps._smite_roll(sword, false, net)
			ok("…free one used, a slot spent this turn: no question, \"Divine Smite: no.\" and why", ps.asks.is_empty() and str(sm.get("lines", [])).contains("A spell slot is spent this turn already"), [ps.asks, sm])
		else:
			ok("2014: Command first, then the smite still offers the slots", picks.has("slot:1") and picks.has("slot:2") and int(sm.get("add", 0)) > 0, [ps.asks, sm])
		ps.queue_free()
		await _frames()

	# --- #18: Dueling (SRD 5.1): a melee weapon in one hand and no other weapons ---
	var scim := {"name": "Scimitar", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "1d6", "damageType": "slashing", "properties": ["Finesse", "Light"], "baseType": "Scimitar"}}
	var lsw := {"name": "Longsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "1d8", "damageType": "slashing", "properties": ["Versatile"], "baseType": "Longsword", "versatile": "1d10"}}
	var dagger := {"name": "Dagger", "equipped": true, "quantity": 2, "weapon": {"category": "simple", "attack": "melee", "damage": "1d4", "damageType": "piercing", "properties": ["Finesse", "Light", "Thrown"], "baseType": "Dagger", "range": 20, "longRange": 60}}
	var gsw := {"name": "Greatsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "2d6", "damageType": "slashing", "properties": ["Heavy", "Two-Handed"], "baseType": "Greatsword"}}
	var duel_f := [{"name": "Fighting Style"}, {"name": "Dueling", "kind": "option"}]
	var dmg_of := func(c: Dictionary, n: String) -> String:
		for a in Rules.compute(c).attacks:
			if str(a.name) == n:
				return str(a.damage)
		return ""
	var two_s := _pc("2014", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [scim.duplicate(true), scim.duplicate(true).merged({"name": "Scimitar of the Left"}, true)]})
	ok("2014 Dueling with two scimitars (STR 16): 1d6+3 on both, not +5", dmg_of.call(two_s, "Scimitar").begins_with("1d6+3 ") and dmg_of.call(two_s, "Scimitar of the Left").begins_with("1d6+3 "),
		[dmg_of.call(two_s, "Scimitar"), dmg_of.call(two_s, "Scimitar of the Left")])
	var two_d := _pc("2014", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [lsw.duplicate(true), dagger.duplicate(true)]})
	ok("…a longsword and a stack of two daggers: no +2 either, and its line says why", dmg_of.call(two_d, "Longsword").begins_with("1d8+3 ")
		and Rules.compute(two_d).attacks.any(func(a): return str(a.name) == "Longsword" and str(a.notes).contains("No Dueling")), dmg_of.call(two_d, "Longsword"))
	var one_s := _pc("2014", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [scim.duplicate(true)]})
	ok("…one scimitar: 1d6+5", dmg_of.call(one_s, "Scimitar").begins_with("1d6+5 "), dmg_of.call(one_s, "Scimitar"))
	var shd := _pc("2014", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [lsw.duplicate(true), dagger.duplicate(true), shield_it.duplicate(true)]})
	ok("…a shield in the other hand (the daggers carried): 1d8+5", dmg_of.call(shd, "Longsword").begins_with("1d8+5 "), dmg_of.call(shd, "Longsword"))
	var gs := _pc("2014", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [lsw.duplicate(true), gsw.duplicate(true)]})
	ok("…a greatsword to switch to (Two-Handed, not a second in hand): the longsword keeps 1d8+5", dmg_of.call(gs, "Longsword").begins_with("1d8+5 "), dmg_of.call(gs, "Longsword"))
	var two24 := _pc("2024", "Fighter", 3, {"features": duel_f.duplicate(true), "items": [scim.duplicate(true), scim.duplicate(true).merged({"name": "Scimitar of the Left"}, true)]})
	ok("2024 sheets as before (Dueling isn't in SRD 5.2): 1d6+5", dmg_of.call(two24, "Scimitar").begins_with("1d6+5 "), dmg_of.call(two24, "Scimitar"))

	net.fight = {}
	net.role = ""
	net.ch = {}

	print("srd_saves: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
