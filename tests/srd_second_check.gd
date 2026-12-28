# What the free rules have a spell do beside its first damage (found beside Duet's list of 2026-12-23):
# 1. a casting of a minute or more, a ritual's too, ends the concentration held; 2. damage that comes back
# as something else (core/srd_spells.gd SECOND: Wall of Ice's cold air, Acid Arrow's second splash, Storm of
# Vengeance by the turn), and Acid Arrow's half on a miss; 3. Heal, Mass Heal and Power Word Heal end
# conditions, and 2014's healing does nothing for undead and constructs.
# Run through tests/all.sh (srd_second), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Fight := preload("res://core/fight.gd")
const Effects := preload("res://core/effects.gd")
const Maker := preload("res://core/maker.gd")
const Build := preload("res://core/build_plan.gd")
const U := preload("res://core/util.gd")
const BEAD := "Delayed Blast Fireball"

class Disk:
	var n := 0
	func save(_ch) -> void:
		n += 1

var fails := 0
var net
var Sub := GDScript.new()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

static func _pc(year: String, cls: String, level: int, names := [], more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 16}, "cha": {"base": 16}},
		"items": [], "spells": names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true)),
		"features": [], "modifiers": [], "resources": [], "hp": {"base": 90}, "speeds": {"walk": 30}, "state": {},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})}}
	ch.merge(more, true)
	return ch

static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m))

func _sheet(ch: Dictionary, table := true) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 30}]}] if table else []
	net.role = "guest" if table else ""
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg" if table else ""
	net.fight = {}
	net.held = []
	net.turn = {}
	net._out.clear()
	var ss = Sub.new().setup(ch)
	ss.storage = Disk.new()
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	net.fight = {}
	await _frames()

static func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

func _answer(to = null) -> bool:
	for x in root.get_children():
		if x.get_script() == load("res://ui/heal_pick.gd") and not x.is_queued_for_deletion():
			x._finish({"cancel": true} if to == null else {"to": to})
			await _frames()
			return true
	return false

const FOE := [{"kind": "token", "id": "b1", "name": "Sorrel"}]

func _cast(ss: Node, n: String, lv: int, ritual := false) -> Array:
	net._out.clear()
	ss._cast(_idx(ss, n), lv, ritual)
	await _frames()
	return _sent(net, "attack")

func _later(ss: Node, n: String) -> Array:
	net._out.clear()
	ss.roll_later(_idx(ss, n))
	await _frames()
	await _answer(FOE)
	return _sent(net, "attack")

# What the sheet's message says now, "" when there's none to read.
static func _said(ss: Node) -> String:
	var h = ss._toast_node
	if not is_instance_valid(h) or not h.is_inside_tree() or h.is_queued_for_deletion():
		return ""
	return " / ".join(h.find_children("*", "Label", true, false).map(func(l): return str(l.text)))

static func _waits(ch: Dictionary) -> Array:
	return U.dg(U.dg(ch, "state"), "later").keys()

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\nfunc _worth_ok(sp: Dictionary, n := 1) -> bool:\n\treturn true\n" \
		+ "var says := []\nvar asked := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasked.append([name, picks, words])\n\treturn str(says.pop_front()) if says.size() else str(picks[0])\n" \
		+ "var rolled := []\nfunc _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\trolled.append(expr)\n\treturn await super(expr, title, dmg)\n" \
		+ "var drawn := 0\nfunc rebuild() -> void:\n\tdrawn += 1\n\tsuper()\n" \
		+ "var nat := 12\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn [\"%d + %d\" % [nat, bonus], nat + bonus, nat, []]\n"
	var err := Sub.reload()
	ok("the check's own sheet loads", err == OK, err)
	if err == OK:
		await _long()
		await _walls()
		await _splash()
		await _saves_end()
		await _storm()
		await _card()
		await _heals()
	print("srd_second: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- 1: long castings ----------
func _long() -> void:
	for x in [["1 minute", false, true], ["10 minutes", false, true], ["24 hours", false, true], ["1 action", true, true], ["1 action + 10 minutes", false, true],
			["1 action", false, false], ["1 bonus action", false, false], ["1 action or 8 hours", false, false], [null, false, false]]:
		ok("1: \"%s\"%s: %s" % [x[0], " as a ritual" if x[1] else "", "takes concentration" if x[2] else "doesn't"], Play.long_cast({"castingTime": x[0]}, x[1]) == x[2])
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Wizard", 17, ["Identify", "Mending", "Mage Armor", "Detect Magic", "Purify Food and Drink"])
		var ss = await _sheet(ch, false)
		for c in [["Mage Armor", 1, false, "Bless"], ["Identify", 1, false, ""], ["Mending", 0, false, ""], ["Identify", 1, true, ""], ["Purify Food and Drink", 1, true, ""], ["Detect Magic", 1, true, "Detect Magic"]]:
			Play.concentrate(ch, "Bless", "", 1)
			await _cast(ss, c[0], c[1], c[2])
			ok("1: …who Mage Armor is for is answered", await _answer([{"kind": "me", "id": "", "name": "You"}])) if c[0] == "Mage Armor" else null
			ok("1: %s: %s%s with Bless held: %s" % [y, c[0], " as a ritual" if c[2] else "", ("%s held" % c[3]) if c[3] != "" else "Bless ends"], Play.concentration(ch) == c[3], Play.concentration(ch))
			ok("1: …the message says so, and stays", _said(ss).contains("Bless ends") == (c[3] != "Bless"), _said(ss)) if c[3] != "Detect Magic" else ok("1: …said", _said(ss).contains("(Bless ends)"), _said(ss))
		# A cantrip changes nothing on the sheet, but this one does: drawn again.
		Play.concentrate(ch, "Bless", "", 1)
		var drawn: int = ss.drawn
		await _cast(ss, "Mending", 0)
		ok("1: …and the sheet is drawn again, so Bless is off its status row at once", ss.drawn > drawn and Play.concentration(ch) == "", [drawn, ss.drawn])
		await _bye(ss)
	var Desk = load("res://core/agent_desk.gd")
	var w := _pc("2024", "Wizard", 17, ["Identify", "Mage Armor"])
	Play.concentrate(w, "Bless", "", 1)
	var a = Desk._apply_op(w, {"op": "cast", "spell": "Mage Armor"}) if Desk.has_method("_apply_op") else null
	ok("1: the wizard casts Mage Armor: Bless goes on", Play.concentration(w) == "Bless", a)
	a = Desk._apply_op(w, {"op": "cast", "spell": "Identify"}) if Desk.has_method("_apply_op") else null
	ok("1: …Identify: Bless ends", Play.concentration(w) == "", a)

# ---------- 2: damage that comes back as something else ----------
func _walls() -> void:
	for x in [["2014", "Wall of Thorns", 7, "8d8", "piercing", "8d8", "slashing", "dex"], ["2024", "Wall of Thorns", 7, "8d8", "piercing", "8d8", "slashing", "dex"],
			["2014", "Wall of Ice", 8, "14d6", "cold", "7d6", "cold", "con"], ["2024", "Wall of Ice", 6, "10d6", "cold", "5d6", "cold", "con"]]:
		var ch := _pc(x[0], "Wizard", 17, [x[1]])
		var ss = await _sheet(ch)
		var sent := await _cast(ss, x[1], x[2])
		ok("2: %s %s, level %d: %s %s as it appears" % [x[0], x[1], x[2], x[3], x[4]], ss.rolled == [x[3]] and sent.size() == 1 and sent[0].type == x[4] and sent[0].save_ab == "dex", [ss.rolled, sent])
		ok("2: …what comes later is said, on the concentration line", _said(ss).contains("%s %s" % [x[5], x[6]]) and _said(ss).contains("concentration line"), _said(ss))
		ss.rolled.clear()
		sent = await _later(ss, x[1])
		ok("2: …then %s %s, a %s save for half" % [x[5], x[6], str(x[7]).to_upper()], ss.rolled == [x[5]] and sent.size() == 1 and sent[0].type == x[6] and sent[0].save == true and sent[0].save_ab == x[7] and sent[0].half == true, [ss.rolled, sent])
		ok("2: …no new slot, still held", int(ch.spellSlots.standard[x[2] - 1].used) == 1 and Play.concentration(ch) == x[1])
		await _bye(ss)
	var old := _pc("2024", "Druid", 17, ["Wall of Thorns"])
	old.spells[0].damage.type = "slashing"
	ok("2: a 2024 Wall of Thorns stored before: piercing from now, once", SrdSpells.follow(old) and old.spells[0].damage.type == "piercing" and not SrdSpells.follow(old), old.spells[0].damage)

func _splash() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Wizard", 17, ["Acid Arrow"])
		var ss = await _sheet(ch)
		var sent := await _cast(ss, "Acid Arrow", 3)
		ok("2: %s Acid Arrow, level 3: 5d4, half of it on a miss" % y, ss.rolled == ["5d4"] and sent.size() == 1 and sent[0].get("miss_half") == true and not sent[0].has("nat1"), [ss.rolled, sent])
		ok("2: …its second splash waits on the status row", _waits(ch) == ["Acid Arrow"] and _said(ss).contains("3d4 acid at the end of its next turn"), [_waits(ch), _said(ss)])
		ss.rolled.clear()
		sent = await _later(ss, "Acid Arrow")
		ok("2: …3d4 acid, no save, and it's over", ss.rolled == ["3d4"] and sent.size() == 1 and sent[0].save == false and sent[0].type == "acid" and _waits(ch).is_empty(), [ss.rolled, sent, _waits(ch)])
		ok("2: …the message stays", _said(ss).contains("Sent to the DM"), _said(ss))
		ss.nat = 1
		sent = await _cast(ss, "Acid Arrow", 2)
		ok("2: …a natural 1: still sent, for its half, and no second splash", sent.size() == 1 and sent[0].get("nat1") == true and sent[0].get("miss_half") == true and _waits(ch).is_empty(), [sent, _waits(ch)])
		await _bye(ss)
	var vs := _pc("2024", "Wizard", 17, ["Vitriolic Sphere"])
	var ss2 = await _sheet(vs)
	var s2 := await _cast(ss2, "Vitriolic Sphere", 5)
	ok("2: Vitriolic Sphere, level 5: 12d4, half on a save (\"half the initial damage\")", ss2.rolled == ["12d4"] and s2.size() == 1 and s2[0].half == true, [ss2.rolled, s2])
	ss2.rolled.clear()
	s2 = await _later(ss2, "Vitriolic Sphere")
	ok("2: …5d4 more, the same at any slot, no save, once", ss2.rolled == ["5d4"] and s2.size() == 1 and s2[0].save == false and _waits(vs).is_empty(), [ss2.rolled, s2, _waits(vs)])
	await _bye(ss2)
	ok("2: 2014 Control Water's whirlpool: half on a save too", SrdSpells.half(SrdSpells.find("Control Water", "2014")))
	# Ice Knife: the burst asked for at once, hit or miss.
	var ik := _pc("2024", "Wizard", 17, ["Ice Knife"])
	for nat in [12, 1]:
		var ss3 = await _sheet(ik)
		ss3.nat = nat
		var s3 := await _cast(ss3, "Ice Knife", 2)
		ok("2: Ice Knife, d20 %d: %s" % [nat, "its 1d10" if nat > 1 else "nothing for the shard"], ss3.rolled == (["1d10"] if nat > 1 else []) and s3.size() == (1 if nat > 1 else 0), [ss3.rolled, s3])
		ss3.rolled.clear()
		net._out.clear()
		var asked := await _answer(FOE)
		await _frames()
		s3 = _sent(net, "attack")
		ok("2: …who's in the burst is asked: 3d6 cold, a DEX save or nothing, once", asked and ss3.rolled == ["3d6"] and s3.size() == 1 and s3[0].type == "cold" and s3[0].save_ab == "dex" and s3[0].half == false and _waits(ik).is_empty(), [asked, ss3.rolled, s3, _waits(ik)])
		await _bye(ss3)
	var ss4 = await _sheet(ik, false)
	await _cast(ss4, "Ice Knife", 1)
	ok("2: …away from a table: rolled with it", ss4.rolled == ["1d10", "2d6"] and _said(ss4).contains("DEX DC") and _waits(ik).is_empty(), [ss4.rolled, _said(ss4)])
	await _bye(ss4)

	# A 2014 sheet's own Vitriolic Sphere (D&D Beyond's): only 2024's free rules have it, so theirs.
	var v14 := _pc("2014", "Wizard", 17, ["Vitriolic Sphere"])
	ok("2: a 2014 sheet's Vitriolic Sphere: its second splash too", SrdSpells.second_of(v14, "Vitriolic Sphere", 5).get("dice", "") == "5d4", SrdSpells.second_of(v14, "Vitriolic Sphere", 5))
	ok("2: a 2014 Searing Smite is cast before the hit: later, nothing of 2024's", SrdSpells.damage_when({"meta": {"rules": "2014"}}, "Searing Smite") == "later" and SrdSpells.second_of({"meta": {"rules": "2014"}}, "Searing Smite", 1).is_empty())

func _saves_end() -> void:
	for x in [["Weird", 9, "10d10", "5d10"], ["Phantasmal Killer", 5, "5d10", "5d10"]]:
		var ch := _pc("2024", "Wizard", 17, [x[0]])
		var ss = await _sheet(ch)
		var sent := await _cast(ss, x[0], x[1])
		ok("2: 2024 %s: %s, half on a save" % [x[0], x[2]], ss.rolled == [x[2]] and sent.size() >= 1 and sent[0].half == true, [ss.rolled, sent])
		ss.rolled.clear()
		sent = await _later(ss, x[0])
		ok("2: …later %s, nothing on a save, which ends it" % x[3], ss.rolled == [x[3]] and sent.size() == 1 and sent[0].save_ab == "wis" and sent[0].half == false and str(sent[0].get("then", "")).contains("ends the spell"), [ss.rolled, sent])
		await _bye(ss)
	var sm := _pc("2024", "Paladin", 17, ["Searing Smite"])
	var ss2 = await _sheet(sm)
	await _cast(ss2, "Searing Smite", 2)
	ok("2: 2024 Searing Smite, level 2: 2d6, and its burn waits on the status row", ss2.rolled == ["2d6"] and _waits(sm) == ["Searing Smite"], [ss2.rolled, _waits(sm)])
	ss2.rolled.clear()
	var s2 := await _later(ss2, "Searing Smite")
	ok("2: …2d6 each turn, no save against it, then the CON save, and it goes on", ss2.rolled == ["2d6"] and s2.size() == 1 and s2[0].save == false and str(s2[0].get("then", "")).contains("CON save") and _waits(sm) == ["Searing Smite"], [ss2.rolled, s2])
	await _bye(ss2)

func _storm() -> void:
	for x in [["2014", "1d6"], ["2024", "4d6"]]:
		var ch := _pc(x[0], "Druid", 17, ["Storm of Vengeance"])
		var ss = await _sheet(ch)
		var sent := await _cast(ss, "Storm of Vengeance", 9)
		ok("2: %s Storm of Vengeance: 2d6 thunder, nothing on a save" % x[0], ss.rolled == ["2d6"] and sent.size() == 1 and sent[0].half == false, [ss.rolled, sent])
		for y in [["2", x[1], "acid", false], ["3", "10d6", "lightning", true], ["4", "2d6", "bludgeoning", false], ["5", "1d6", "cold", false]]:
			ss.rolled.clear()
			ss.asked.clear()
			ss.says = [y[0]]
			sent = await _later(ss, "Storm of Vengeance")
			ok("2: …turn %s: %s %s%s" % [y[0], y[1], y[2], ", DEX for half" if y[3] else ", no save"], ss.asked.size() == 1 and ss.rolled == [y[1]] and sent.size() == 1 and sent[0].type == y[2] and sent[0].save == y[3]
				and (not y[3] or (sent[0].save_ab == "dex" and sent[0].half == true)), [ss.asked, ss.rolled, sent])
		await _bye(ss)
	# In a fight the turns are counted, so nothing is asked.
	for x in [[1, "5d10"], [3, "3d10"], [5, "1d10"], [8, "1d10"]]:
		var ts := _pc("2024", "Druid", 17, ["Tsunami"])
		var ss = await _sheet(ts)
		net.fight = _fight([["b1", 1]])
		Play.concentrate(ts, "Tsunami", str(net.fight.id), 8)
		for k in x[0]:
			SrdSpells.grow_turn(ts, "f1:%d" % k, true)
		var sent := await _later(ss, "Tsunami")
		ok("2: Tsunami after %d of your turns, in a fight: %s, a STR save or it, nothing asked" % [x[0], x[1]], ss.asked.is_empty() and ss.rolled == [x[1]] and sent.size() == 1 and sent[0].save_ab == "str" and sent[0].half == false, [ss.asked, ss.rolled, sent])
		await _bye(ss)

func _fight(foes: Array) -> Dictionary:
	var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}] + foes.map(func(x): return {"id": x[0], "name": x[0], "art": "bandit"}), net.device_id())
	Fight.set_init(f, "me1", 18, 14)
	for x in foes:
		Fight.set_init(f, x[0], x[1], 1)
	Fight.next(f)
	return f

# ---------- 2: the DM's card ----------
func _hits() -> Array:
	var out := []
	for h in root.find_children("*", "VBoxContainer", true, false):
		if str(h.get_meta("kind", "")) == "dm_hit" and not h.is_queued_for_deletion():
			out.append_array(h.get_meta("hits"))
			h.queue_free()
	return out

func _card() -> void:
	var HC = load("res://ui/hit_card.gd")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var ss = await _sheet(_pc("2024", "Wizard", 5))
	net.role = "host"
	var arrow := {"who": "Wren", "attack": "Acid Arrow", "to": "Sorrel", "to_id": "b1", "dmg": 11, "type": "acid", "crit": false, "save": false, "spell": true, "miss_half": true}
	HC.player_attack(self, th, arrow.merged({"roll": 2}), net)
	var h := _hits()
	ok("2: the DM's card: Acid Arrow misses, and half of it lands", h.size() == 1 and int(h[0].pick) == 1 and int(h[0].applied) == 5, h)
	HC.player_attack(self, th, arrow.merged({"roll": 7, "nat1": true}), net)
	h = _hits()
	ok("2: …a natural 1 too, named the splash", h.size() == 1 and int(h[0].applied) == 5 and str(h[0].options[0].t) == "The splash", h)
	HC.player_attack(self, th, arrow.merged({"roll": 30}), net)
	h = _hits()
	ok("2: …a hit: all of it", h.size() == 1 and int(h[0].applied) == 11, h)
	HC.player_attack(self, th, {"who": "Wren", "attack": "Searing Smite", "to": "Sorrel", "to_id": "b1", "dmg": 4, "type": "fire", "crit": false, "save": false, "then": "then a CON save: made, the fire is out"}, net)
	h = _hits()
	ok("2: …Searing Smite's burn says the save that follows", h.size() == 1 and str(h[0].how).contains("then a CON save"), h)
	await _bye(ss)

# ---------- 3: what a heal ends, and who it does nothing for ----------
func _heals() -> void:
	for x in [["2014", "Heal", ["Blinded", "Deafened"], ["Poisoned"]], ["2024", "Heal", ["Blinded", "Deafened", "Poisoned"], ["Frightened"]],
			["2014", "Mass Heal", ["Blinded", "Deafened"], ["Poisoned"]], ["2024", "Mass Heal", ["Blinded", "Deafened", "Poisoned"], ["Frightened"]],
			["2024", "Power Word Heal", ["Charmed", "Frightened", "Paralyzed", "Poisoned", "Stunned"], ["Blinded"]]]:
		var ch := _pc(x[0], "Cleric", 17, [x[1]])
		var mine: Array = x[2].filter(func(c): return not (c in Play.INCAPACITATING))  # (who can't act can't cast it)
		for c in mine + x[3]:
			Play.set_condition(ch, c, true)
		ch.state["damage"] = 50
		var ss = await _sheet(ch)
		var lv: int = int(ch.spells[0].level)
		net._out.clear()
		ss._cast(0, lv)
		await _frames()
		var got := await _answer([{"kind": "me", "id": "", "name": "You"}.merged({"share": 40} if x[1] == "Mass Heal" else {})])
		await _frames()
		ok("3: %s %s on you: ends %s, not %s" % [x[0], x[1], ", ".join(mine), x[3][0]], got and Play.conditions(ch) == x[3], [got, Play.conditions(ch)])
		ok("3: …and heals, and says both", int(ch.state.damage) < 50 and _said(ss).contains("ends " + str(x[2][0])), [ch.state.damage, _said(ss)])
		net._out.clear()
		ss._cast(0, lv)
		await _frames()
		await _answer([{"kind": "player", "id": "dev2", "name": "Eri"}.merged({"share": 40} if x[1] == "Mass Heal" else {})])
		await _frames()
		var h := _sent(net, "heal")
		var cure: Array = net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b).filter(func(m): return JSON.stringify(m).contains("\"cure\"")).map(func(m): return JSON.stringify(m))
		ok("3: …on another player: sent with it", cure.any(func(m): return x[2].all(func(c): return m.contains(c)) and not m.contains(x[3][0])), [h, cure])
		await _bye(ss)
	for x in [["2014", "Cure Wounds", true], ["2014", "Mass Heal", true], ["2014", "Healing Word", true], ["2024", "Cure Wounds", false], ["2024", "Heal", false]]:
		ok("3: %s %s: %s undead and constructs" % [x[0], x[1], "nothing for" if x[2] else "works on"], SrdSpells.not_undead(SrdSpells.find(x[1], x[0])) == x[2])
	var HP = load("res://ui/heal_pick.gd")
	var ss = await _sheet(_pc("2014", "Cleric", 9))
	ss.ch.maps[0].tokens.append({"id": "z1", "name": "Bones", "art": "skeleton", "c": 1, "r": 2, "hp": 13})
	for living in [true, false]:
		HP.ask(self, {}, ss.ch, "Cure Wounds", 5, 1, false, 0, living)
		await _frames()
		var said := []
		for p in root.get_children():
			if p.get_script() == HP and not p.is_queued_for_deletion():
				said = p.find_children("*", "Label", true, false).map(func(l): return str(l.text))
				ok("3: a skeleton in the list%s" % (", for a 2014 heal: greyed, not to be picked" if living else ", else: as anyone"), (p.find_child("Dead_z1", true, false) != null) == living and ("no effect on undead and constructs" in said) == living, said)
				p._finish({"cancel": true})
		await _frames()
	await _bye(ss)
