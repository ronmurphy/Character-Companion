# Duet's SRD night list of 2026-12-23, its 17 findings: Call Lightning's area, rituals and concentration,
# Bestow Curse and concentration, Ensnaring Strike, Heal and Mass Heal, damage due later, Delayed Blast
# Fireball, Prismatic Spray, Dissonant Whispers, the Aura of Protection, a scroll while raging, the feats
# a level offers and what they ask for, Glyph of Warding, Wall of Fire's words, a bard's instrument.
# Each fails without its fix. No character file needed: each sheet is built here.
# Run through tests/all.sh (srd_duet_1223), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Fight := preload("res://core/fight.gd")
const Area := preload("res://core/area.gd")
const HealTo := preload("res://core/heal_to.gd")
const Effects := preload("res://core/effects.gd")
const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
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

static func _pc(year: String, cls := "Wizard", level := 17, more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 16}, "cha": {"base": 16}},
		"items": [], "spells": [], "features": [], "modifiers": [], "resources": [], "hp": {"base": 90}, "speeds": {"walk": 30}, "state": {}, "spellSlots": SLOTS.duplicate(true)}
	ch.merge(more, true)
	return ch

const SLOTS := {"standard": [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0},
	{"level": 5, "max": 9, "used": 0}, {"level": 6, "max": 9, "used": 0}, {"level": 7, "max": 9, "used": 0}, {"level": 8, "max": 9, "used": 0}, {"level": 9, "max": 9, "used": 0}]}

# The free rules' own spells of that year, as the class's.
static func _srd(names: Array, year: String, cls := "Wizard") -> Array:
	return names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true))

# What a guest's net sent: the messages of kind t ("attack": each r).
static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else m)

var net
var Sub := GDScript.new()

func _sheet(ch: Dictionary, table := true) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 30}]}] if table else []
	net.role = "guest" if table else ""
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg" if table else ""
	net.fight = {}
	net.turn = {}
	net._out.clear()
	var ss = Sub.new().setup(ch)
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	await _frames()

static func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

# Casts it at slot lv; what went to the DM. pick: who a healing is for (ui/heal_pick.gd's answer).
func _cast(ss: Node, n: String, lv: int, pick := []) -> Array:
	net._out.clear()
	ss.toasts.clear()
	ss._cast(_idx(ss, n), lv)
	await _frames()
	await _answer(pick)
	return _sent(net, "attack")

func _picker() -> Node:
	for x in root.get_children():
		if x.get_script() == load("res://ui/heal_pick.gd") and not x.is_queued_for_deletion():
			return x
	return null

func _answer(to: Array) -> void:
	var p := _picker()
	if p != null:
		p._finish({"to": to})
	await _frames()

# roll_later (the concentration line's or the status row's Damage) on the bandit.
func _later(ss: Node, n: String) -> Array:
	net._out.clear()
	ss.toasts.clear()
	ss.roll_later(_idx(ss, n))
	await _frames()
	await _answer([{"kind": "token", "id": "b1", "name": "Sorrel"}])
	return _sent(net, "attack")

static func _status_later(ch: Dictionary) -> Array:
	return U.dg(U.dg(ch, "state"), "later").keys()

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\n" \
		+ "func _worth_ok(sp: Dictionary, n := 1) -> bool:\n\treturn true\n" \
		+ "var says := []\nvar asked := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasked.append([name, picks])\n\treturn str(says.pop_front()) if says.size() else str(picks[0])\n" \
		+ "var dice := []\nvar rolled := []\nfunc _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\trolled.append(expr)\n\tif dice.is_empty():\n\t\treturn await super(expr, title, dmg)\n\tvar n: int = dice.pop_front()\n\treturn [\"%s = %d\" % [expr, n], n]\n" \
		+ "var d20s := 0\nfunc _d20(kind: String, key: String, bonus: int, title := \"\", more := \"\", how := {}) -> Array:\n\td20s += 1\n\treturn [\"1\", 1, 1, []]\n" \
		+ "var toasts := []\nfunc _toast(title: String, detail, total, seconds := 4.0) -> void:\n\ttoasts.append([title, str(detail)])\n"
	var err := Sub.reload()
	ok("the check's own sheet loads", err == OK, err)
	if err == OK:
		_areas()
		await _conc()
		await _strike()
		await _heals()
		await _due_later()
		await _bead()
		await _prism()
		await _aura_scroll()
	_words()
	await _feats()
	print("srd_duet_1223: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- 1: Call Lightning hits those within 5 feet of the point, not all under the cloud ----------
func _areas() -> void:
	for y in ["2014", "2024"]:
		var a := Area.of_spell(SrdSpells.find("Call Lightning", y))
		ok("1: %s Call Lightning: a 5-ft circle, up to 120 ft off" % y, a.get("shape") == "sphere" and int(a.get("size", 0)) == 5 and int(a.get("range", 0)) == 120, a)
	var ddb := Area.of_spell({"name": "Call Lightning", "range": {"origin": "Ranged", "feet": 120, "aoeType": "Cylinder", "aoeValue": 60}, "description": ""})
	ok("1: …D&D Beyond's copy (its 60-ft cloud) too", int(ddb.get("size", 0)) == 5, ddb)

# ---------- 2, 3: concentration ----------
func _conc() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Cleric", 9, {"spells": _srd(["Silence", "Detect Magic", "Bless", "Bestow Curse", "Purify Food and Drink"], y, "Cleric")})
		var ss = await _sheet(ch)
		Play.concentrate(ch, "Bless")
		await ss._cast(_idx(ss, "Silence"), -1, true)
		ok("2: %s Silence as a ritual: concentrated on, Bless ends, no slot" % y, Play.concentration(ch) == "Silence" and int(ch.spellSlots.standard[1].used) == 0
			and str(ss.toasts[-1][1]).contains("Bless ends"), [Play.concentration(ch), ss.toasts])
		await ss._cast(_idx(ss, "Detect Magic"), -1, true)
		ok("2: …Detect Magic too", Play.concentration(ch) == "Detect Magic", Play.concentration(ch))
		await ss._cast(_idx(ss, "Purify Food and Drink"), -1, true)
		ok("2: …a ritual that needs none ends it too: 10 minutes of casting takes concentration", Play.concentration(ch) == "" and str(ss.toasts[-1][1]).contains("Detect Magic ends"), [Play.concentration(ch), ss.toasts[-1]])
		Play.concentrate(ch, "Detect Magic")
		await _cast(ss, "Bestow Curse", 5)
		ok("3: %s Bestow Curse with a level 5 slot: no concentration, and how long" % y, Play.concentration(ch) == "Detect Magic" and str(ss.toasts).contains("8 hours"), [Play.concentration(ch), ss.toasts])
		await _cast(ss, "Bestow Curse", 4)
		ok("3: …with a level 4 slot: concentrated on", Play.concentration(ch) == "Bestow Curse", Play.concentration(ch))
		await _bye(ss)
	var rager := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage", "description": ""}], "spells": _srd(["Detect Magic"], "2014"), "state": {"effects": ["Rage"]}})
	var rs = await _sheet(rager)
	await rs._cast(0, -1, true)
	ok("2: no ritual while raging", Play.concentration(rager) == "" and str(rs.toasts).to_lower().contains("rag"), [Play.concentration(rager), rs.toasts])
	await _bye(rs)

# ---------- 4: 2024 Ensnaring Strike: Restrained on the failed save, 1d6 at the start of its turns ----------
func _strike() -> void:
	var ch := _pc("2024", "Ranger", 5, {"spells": _srd(["Ensnaring Strike"], "2024", "Ranger")})
	var ss = await _sheet(ch)
	var sent := await _cast(ss, "Ensnaring Strike", 1)
	ok("4: 2024 Ensnaring Strike: a STR save against Restrained goes, and no damage yet", sent.size() == 1 and int(sent[0].dmg) == 0 and sent[0].get("cond") == ["Restrained"] and str(sent[0].get("save_ab", "")).begins_with("str"), sent)
	sent = await _later(ss, "Ensnaring Strike")
	ok("4: …its 1d6 on a later turn, with no new save", sent.size() == 1 and int(sent[0].dmg) >= 1 and int(sent[0].dmg) <= 6 and sent[0].save == false, sent)
	await _bye(ss)

# ---------- 5: Heal and Mass Heal ----------
func _heals() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Cleric", 17, {"spells": _srd(["Heal", "Mass Heal"], y, "Cleric"), "state": {"damage": 85}})
		var ss = await _sheet(ch, false)
		var heal: Dictionary = SrdSpells.find("Heal", y)
		ok("5: %s Heal: 70, and 10 more a slot level (90 at 8)" % y, HealTo.spell_expr(ch, heal) == "70" and HealTo.spell_expr(ch, heal, 8) == "90", [HealTo.spell_expr(ch, heal), HealTo.spell_expr(ch, heal, 8)])
		var noted: Dictionary = heal.duplicate()  # a character's own copy, from before
		noted["healing"] = null
		ok("5: …read from its words too", HealTo.spell_expr(ch, noted) == "70", HealTo.spell_expr(ch, noted))
		await _cast(ss, "Heal", 6, [{"kind": "me", "name": "Wren"}])
		ok("5: …cast on yourself: 85 damage down to 15", int(ch.state.damage) == 15, ch.state.damage)
		var mass: Dictionary = SrdSpells.find("Mass Heal", y)
		ok("5: %s Mass Heal: 700 to divide" % y, HealTo.pool_of(mass) == 700 and HealTo.pool_of(heal) == 0, HealTo.pool_of(mass))
		ch.state.damage = 60
		await _cast(ss, "Mass Heal", 9, [{"kind": "me", "name": "Wren", "share": 40}])
		ok("5: …each gets its share (40 of it here)", int(ch.state.damage) == 20, ch.state.damage)
		await _bye(ss)
	ok("5: shares: even, and round one that's set", HealTo.shares(700, 3) == [233, 233, 233] and HealTo.shares(700, 3, {1: 100}) == [300, 100, 300], [HealTo.shares(700, 3), HealTo.shares(700, 3, {1: 100})])
	var hp = load("res://ui/heal_pick.gd").new()
	hp._pool = 700
	hp._targets = [{"name": "a"}, {"name": "b"}]
	hp._picked = hp._targets.duplicate()
	hp._own = {1: 50}
	ok("5: the picker hands each its share", hp._shared().map(func(x): return x.share) == [650, 50], hp._shared())
	hp.free()

# ---------- 6: nothing takes this damage at the cast ----------
func _due_later() -> void:
	for x in [["2014", "Blade Barrier", 6], ["2014", "Forbiddance", 6], ["2024", "Forbiddance", 6], ["2024", "Conjure Woodland Beings", 4], ["2014", "Prismatic Wall", 9], ["2024", "Prismatic Wall", 9],
			["2014", "Geas", 5], ["2024", "Geas", 5], ["2014", "Dream", 5], ["2024", "Dream", 5], ["2014", "Earthquake", 8], ["2024", "Earthquake", 8], ["2014", "Control Water", 4], ["2024", "Control Water", 4],
			["2014", "Wish", 9], ["2024", "Wish", 9], ["2024", "Glyph of Warding", 3]]:
		var ch := _pc(x[0], "Wizard", 17, {"spells": _srd([x[1]], x[0])})
		ch.spells[0].erase("damageWhen")  # D&D Beyond's own copy hasn't it: found by name
		var ss = await _sheet(ch)
		var sent := await _cast(ss, x[1], x[2])
		ok("6: %s %s: no damage sent at the cast" % [x[0], x[1]], sent.all(func(r): return int(r.get("dmg", 0)) == 0), sent)
		if x[1] == "Geas":
			ok("6: …its save is against Charmed", sent.size() == 1 and sent[0].get("cond") == ["Charmed"], sent)
		if x[1] == "Prismatic Wall":
			ss.says = ["cold"]
			sent = await _later(ss, x[1])
			ok("6: …its Damage asks which layer", sent.size() == 1 and sent[0].type == "cold" and int(sent[0].dmg) > 0, [sent, ss.asked])
		if x[1] == "Glyph of Warding":  # 15 too
			ss.says = ["thunder"]
			ch.spells[0].erase("lastType")
			sent = await _later(ss, x[1])
			ok("15: …its Explosive Rune when it goes off: 5d8, half on a DEX save", sent.size() == 1 and ss.rolled[-1] == "5d8" and sent[0].type == "thunder" and sent[0].half == true and str(sent[0].save_ab).begins_with("dex"), [sent, ss.rolled])
			ch.spells[0]["castAt"] = 5
			await _later(ss, x[1])
			ok("15: …7d8 from a level 5 slot", ss.rolled[-1] == "7d8", ss.rolled)
		await _bye(ss)

# ---------- 7: Delayed Blast Fireball waits, grows and goes off when the spell ends ----------
func _bead() -> void:
	const N := "Delayed Blast Fireball"
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Sorcerer", 17, {"spells": _srd([N], y, "Sorcerer")})
		var ss = await _sheet(ch)
		var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.device_id())
		Fight.set_init(f, "me1", 18, 14)
		Fight.set_init(f, "b1", 1, 1)
		Fight.next(f)
		net.fight = f
		net.my_turn()
		net._grow_turns()
		var sent := await _cast(ss, N, 7)
		ok("7: %s %s: concentrated on, no damage yet" % [y, N], sent.is_empty() and Play.concentration(ch) == N, sent)
		var back := {}  # the fight as the DM's Undo of a Next puts it back
		for k in 4:  # its own turn ends, the bandit's, its own, the bandit's
			if k in [2, 3]:
				back[k] = f.duplicate(true)
			Fight.next(f)
			net._grow_turns()
		ok("7: …two of the caster's turns ended: 2d6 more", SrdSpells.grown(ch) == 2, ch.state.get("grown"))
		for k in [3, 2]:
			f = back[k]
			net.fight = f
			net._grow_turns()
		ok("7: …the DM's Undo takes one off again", SrdSpells.grown(ch) == 1, ch.state.get("grown"))
		Fight.next(f)
		net._grow_turns()
		sent = await _later(ss, N)
		ok("7: …it goes off: 14d6, DEX for half, and the spell is over", ss.rolled[-1] == "14d6" and sent.size() == 1 and sent[0].half == true and Play.concentration(ch) == "" and not N in _status_later(ch), [ss.rolled, sent, Play.concentration(ch), _status_later(ch)])
		# Concentration lost: it goes off then, its damage waiting on the status row with its turns.
		Play.concentrate(ch, N, str(f.id), 8)
		ch.spells[0]["castAt"] = 8
		ch.state["grown"] = {"a": true, "b": true, "c": true}
		Play.end_concentration(ch)
		ok("7: …concentration lost: its Damage waits on the status row", N in _status_later(ch) and int(ch.state.later[N].grown) == 3, ch.state.get("later"))
		await _later(ss, N)
		ok("7: …16d6 from a level 8 slot and three turns, then gone", ss.rolled[-1] == "16d6" and not N in _status_later(ch), [ss.rolled, _status_later(ch)])
		net.fight = {}
		await _bye(ss)

# ---------- 8: Prismatic Spray: a ray for each creature ----------
func _prism() -> void:
	const N := "Prismatic Spray"
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Wizard", 17, {"spells": _srd([N], y)})
		var ss = await _sheet(ch)
		var die: String = "10d6" if y == "2014" else "12d6"
		ss.dice = [5, 40]  # one target, no map placed: a d8 of 5, blue
		var sent := await _cast(ss, N, 7)
		ok("8: %s one creature: its ray by a d8, %s cold, a DEX save for half" % [y, die], ss.rolled == ["1d8", die] and sent.size() == 1 and sent[0].type == "cold" and int(sent[0].dmg) == 40 and sent[0].half == true and str(sent[0].save_ab).begins_with("dex"), [ss.rolled, sent])
		# Five in the cone: green, violet, green again (the same roll), an 8 (then 8 again, indigo, yellow), a friend with orange.
		var sp: Dictionary = ss.s.spells[0]
		var tk := func(id: String, more := {}) -> Dictionary: return {"id": id, "name": id, "c": 3, "r": 3}.merged(more)
		var place := {"origin": Vector2(1, 1), "feet": 60, "area": {}, "monsters": [tk.call("m1"), tk.call("m2"), tk.call("m3"), tk.call("m4")], "allies": [tk.call("p1", {"owner": "dev-p1"}), tk.call("p2", {"owner": "dev-p2"})], "safe": {}}
		ss.rolled.clear()
		ss.dice = [4, 33, 7, 4, 8, 8, 6, 3, 20, 2, 11, 6]
		var sh: Dictionary = await ss._prismatic(sp, place)
		ok("8: …six in the cone: a colour's damage rolled once, an 8 rolled again for two rays", ss.rolled == ["1d8", die, "1d8", "1d8", "1d8", "1d8", "1d8", "1d8", die, "1d8", die, "1d8"], ss.rolled)
		net._out.clear()
		ss._send_area(sp, place, 0, "", {"save_ab": "dex", "dc": 17, "half": true, "each": sh.each})
		await _frames()
		var by := {}
		for r in _sent(net, "attack"):
			by[str(r.to_id)] = r
		ok("8: …green: 33 poison to both; violet: Blinded and no damage", int(by.m1.dmg) == 33 and by.m1.type == "poison" and int(by.m3.dmg) == 33 and int(by.m2.dmg) == 0 and by.m2.cond == ["Blinded"], by)
		ok("8: …two rays: 20 lightning and Restrained", int(by.m4.dmg) == 20 and by.m4.type == "lightning" and by.m4.cond == ["Restrained"], by.m4)
		var raw := str(net._out.map(func(b): return (b as PackedByteArray).get_string_from_utf8() if b is PackedByteArray else JSON.stringify(b)))
		ok("8: …players roll their own: 11 acid; a save alone against Restrained", raw.contains("acid") and raw.contains("cond_fail") and raw.contains("save_only"), raw.substr(0, 1500))
		await _bye(ss)

# ---------- 10, 11 ----------
func _aura_scroll() -> void:
	var pal := _pc("2014", "Paladin", 6, {"features": [{"name": "Aura of Protection", "description": ""}]})
	ok("10: 2014 Aura of Protection: on while awake", not Effects.aura_off(pal))
	Play.set_condition(pal, "Paralyzed", true)
	ok("10: …paralyzed but awake: still on", not Effects.aura_off(pal), Play.conditions(pal))
	Play.set_condition(pal, "Unconscious", true)
	ok("10: …unconscious and paralyzed: off", Effects.aura_off(pal), Play.conditions(pal))
	var ch := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage", "description": ""}], "classes": [{"name": "Barbarian", "level": 4, "hitDie": 12, "hitDiceUsed": 0}, {"name": "Wizard", "level": 1, "hitDie": 6, "hitDiceUsed": 0, "spellcasting": {"ability": "int", "pact": false}}],
		"spellSlots": {"standard": [{"level": 1, "max": 2, "used": 0}]}, "items": [{"id": "sc", "name": "Spell Scroll (Fireball)", "quantity": 1}], "state": {"effects": ["Rage"]}})
	var ss = await _sheet(ch, false)
	var os: Array = load("res://core/item_spells.gd").options(ch)
	ok("11: (the scroll is there to cast)", os.size() == 1 and os[0].scroll, os)
	if os.size():
		await ss.cast_from_item(os[0], 0)
	ok("11: a scroll above your slots while raging: no check rolled, the scroll kept, and why", ss.d20s == 0 and int(Play.item(ch, "sc").quantity) == 1 and str(ss.toasts).to_lower().contains("rag"), [ss.d20s, ch["items"], ss.toasts])
	await _bye(ss)

# ---------- 9, 16, 17: words and lists ----------
func _words() -> void:
	var dw: Dictionary = SrdSpells.find("Dissonant Whispers", "2024")
	ok("9: 2024 Dissonant Whispers: 1d6 more a slot level, and its words say so", dw.damage.get("scaling") == "slot-level" and dw.damage.steps == [{"level": 1.0, "dice": "1d6"}] and str(dw.description).contains("Using a Higher-Level Spell Slot"), [dw.damage, dw.description])
	# A character made before the fix carries the old copy: filled again.
	var ch := _pc("2024", "Bard", 5)
	ch.spells = [{"name": "Dissonant Whispers", "level": 1, "source": "Bard", "prepared": true}]
	SrdSpells.fill(ch)
	ch.spells[0].description = "<p>Old words.</p>"
	ch.spells[0].damage = {"dice": "3d6", "type": "psychic", "scaling": null, "steps": []}
	ok("9: …a character's old copy put right", SrdSpells.follow(ch) and str(ch.spells[0].description).contains("Using a Higher-Level") and not SrdSpells.follow(ch), ch.spells[0])
	var wf := str(SrdSpells.find("Wall of Fire", "2014").description)
	ok("16: 2014 Wall of Fire: each part said once, in whole sentences", wf.count("One side of the wall") == 1 and wf.count("At Higher Levels") == 1 and wf.contains("5th level or higher, the damage increases by 1d8 for each slot level above 4th"), wf)
	var tools: Array = Multi.gains(_pc("2014", "Fighter", 3), "Bard").tools
	ok("17: a second class of Bard: any of the free rules' ten instruments", tools.size() == 10 and ["drum", "bagpipes", "viol", "shawm"].all(func(x): return x in tools), tools)
	var has_drum := _pc("2014", "Fighter", 3, {"modifiers": [{"type": "proficiency", "subType": "drum"}]})
	ok("17: …not one already known", not "drum" in Multi.gains(has_drum, "Bard").tools)

# ---------- 12, 13, 14: the feats of a level ----------
static func _names(ch: Dictionary, kind: String, to: int) -> Array:
	return LevelUp.feats(ch, kind, to).map(func(f): return str(f.name))

func _feats() -> void:
	const MI := ["Magic Initiate (Cleric)", "Magic Initiate (Druid)", "Magic Initiate (Wizard)"]
	const STYLES := ["Archery", "Defense", "Great Weapon Fighting", "Two-Weapon Fighting"]
	const BOONS := ["Boon of Combat Prowess", "Boon of Dimensional Travel", "Boon of Fate", "Boon of Irresistible Offense", "Boon of the Night Spirit", "Boon of Truesight"]
	var wiz: Dictionary = Maker.make({"year": "2024", "class": "Wizard", "level": 3, "background": "Sage"})
	var had: Array = wiz.features.map(func(f): return str(f.name))
	var at4 := _names(wiz, "asi", 4)
	ok("13: a 2024 wizard at 4: the origin feats too, but not one already taken", "Alert" in at4 and "Savage Attacker" in at4 and "Skilled" in at4 and MI.all(func(n): return (n in at4) != (n in had)), [at4, had])
	ok("14: …no fighting style without that feature, no boon at 4", not (STYLES + BOONS).any(func(n): return n in at4), at4)
	for x in [["str", 12, 12, false], ["str", 13, 8, true], ["dex", 8, 13, true]]:
		var g := _pc("2024", "Rogue", 3)
		g.abilities.str.base = x[1]
		g.abilities.dex.base = x[2]
		ok("14: 2024 Grappler with STR %d and DEX %d: %s" % [x[1], x[2], "offered" if x[3] else "not yet, and why"], ("Grappler" in _names(g, "asi", 4)) == x[3]
			and ("Grappler (STR or DEX 13)" in LevelUp.feats_missed(g, "asi", 4)) != x[3], [_names(g, "asi", 4), LevelUp.feats_missed(g, "asi", 4)])
	var g14 := _pc("2014", "Rogue", 3)
	g14.abilities.dex.base = 18
	ok("14: 2014 Grappler asks for STR 13", _names(g14, "asi", 4).is_empty() and LevelUp.feats_missed(g14, "asi", 4) == ["Grappler (STR 13)"], [_names(g14, "asi", 4), LevelUp.feats_missed(g14, "asi", 4)])
	var ftr: Dictionary = Maker.make({"year": "2024", "class": "Fighter", "level": 3, "style": "Defense"})
	at4 = _names(ftr, "asi", 4)
	ok("13: a 2024 fighter at 4: the fighting styles too, but the one it has", "Archery" in at4 and "Two-Weapon Fighting" in at4 and not "Defense" in at4, at4)
	var at19 := _names(ftr, "boon", 19)
	ok("12: at 19: the boons first, then any feat they qualify for", at19.slice(0, 6) == BOONS and "Alert" in at19 and "Archery" in at19 and "Grappler" in at19, at19)
	ok("14: Boon of Spell Recall asks for the Spellcasting feature: a wizard, not a fighter or a warlock", not "Boon of Spell Recall" in at19 and "Boon of Spell Recall" in _names(wiz, "boon", 19)
		and not "Boon of Spell Recall" in _names(Maker.make({"year": "2024", "class": "Warlock", "level": 3}), "boon", 19), at19)
	ok("12: the cap is the feat's: 30 by a boon, 20 by any other, at 19 too", LevelUp.feat_cap(ftr, "Boon of Fate") == 30 and LevelUp.feat_cap(ftr, "Boon of Somebody's Book") == 30 and LevelUp.feat_cap(ftr, "Grappler") == 20 and LevelUp.feat_cap(ftr, "") == 20)
	var high: Dictionary = Maker.make({"year": "2024", "class": "Fighter", "level": 18})
	for a in ["str", "dex"]:
		high.abilities[a].base = 20
	var before := int(Rules.compute(high).abilities.str.score)
	high.abilities.str.base = 20 - (before - 20)
	Maker.level(high, {"class": "Fighter", "feat": "Grappler", "up": {"str": 1}}, false)
	ok("12: …a build's Grappler at 19 stops at 20", int(Rules.compute(high).abilities.str.score) == 20, Rules.compute(high).abilities.str)
	# The window shows them all, at 4 and at 19 (one list for the boons, one for the rest).
	for x in [[ftr, _names(ftr, "asi", 4)], [Maker.make({"year": "2024", "class": "Fighter", "level": 18}), []]]:
		var ss = Sub.new().setup(x[0])
		root.add_child(ss)
		load("res://ui/level_up.gd").open_level(ss, 0)
		await _frames()
		var shown: Array = root.find_children("*", "Label", true, false).map(func(l): return str(l.text))
		var want: Array = x[1] if x[1].size() else _names(x[0], "boon", 19)
		ok("12, 13: the window at level %d offers every one of them" % (4 if x[1].size() else 19), want.size() > 6 and want.all(func(n): return n in shown) and "Ability Score Improvement" in shown, want.filter(func(n): return not n in shown))
		await _bye(ss)
	# Taken, they work; taken back, they're gone.
	var was := JSON.stringify([ftr.features, ftr.modifiers, ftr.spells])
	var three: Array = Maker.feat_asks(ftr, "Skilled", {})[0].from.slice(-3).map(func(e): return e.id)
	for x in [["Archery", "ranged-weapon-attacks"], ["Alert", "initiative"], ["Skilled", ""], ["Magic Initiate (Druid)", ""]]:
		LevelUp.apply(ftr, 0, {"die": 6, "how": "avg", "feat": {"name": x[0], "text": ""}, "why": x[0], "picks": {"feat_skills": three}})
		var mods: Array = ftr.modifiers.filter(func(m): return str(m.get("source", "")) == x[0])
		var on: bool = ftr.features.any(func(f): return str(f.name) == x[0])
		match x[0]:
			"Skilled":
				on = on and mods.map(func(m): return m.subType) == three
			"Magic Initiate (Druid)":
				on = on and ftr.spells.filter(func(s): return s.source == x[0]).size() == 3
			_:
				on = on and mods.any(func(m): return m.subType == x[1])
		ok("13: %s taken at 4 does what it says" % x[0], on, [mods, ftr.features.map(func(f): return f.name), ftr.spells.map(func(s): return s.name)])
		LevelUp.undo(ftr, 0)
		ok("13: …taken back", JSON.stringify([ftr.features, ftr.modifiers, ftr.spells]) == was)
	var asks: Array = Maker.feat_asks(ftr, "Skilled", {})
	ok("13: Skilled asks for three skills they don't have", asks.size() == 1 and int(asks[0].n) == 3 and asks[0].from.all(func(e): return not ftr.modifiers.any(func(m): return m.type == "proficiency" and m.subType == e.id)), asks)
	ok("13: a build that names one: known, not from a book", not Maker.feat_of("2024", "Magic Initiate (Cleric)").is_empty() and not Maker.feat_of("2024", "Two-Weapon Fighting").is_empty())
