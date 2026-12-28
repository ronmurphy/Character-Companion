# Two rules Duet's SRD gap list found missing (2026-12-20, docs/srd-gaps-2026-12-20.md), as the owner
# designed them: #8 a bard's Bardic Inspiration die held on the other player's sheet, offered after
# their d20 roll; #20 a higher slot adds targets to a save-condition spell (Hold Person). Each check
# here fails without its feature. No character file needed: each sheet is built in code.
# Run through tests/all.sh (srd_inspire), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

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

# What a guest's net sent: the messages of kind t ("attack": each r; others: each message).
static func _sent(net, t: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m))

func _label(n: Node, text: String, begins := false) -> Label:
	if n == null:
		return null
	if n is Label and n.is_visible_in_tree() and ((n as Label).text == text or (begins and (n as Label).text.begins_with(text))):
		return n
	for k in n.get_children():
		var r := _label(k, text, begins)
		if r != null:
			return r
	return null

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))

# A tap on the control showing text (a chip, a button), as a finger gives it. False when none shows it.
func tap_text(text: String, begins := false) -> bool:
	var lb := _label(root, text, begins)
	var c: Node = lb
	while c is Control:
		if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = pressed
				c.gui_input.emit(ev)
			return true
		c = c.get_parent()
	return false

var net
var Sub := GDScript.new()
var kept := []

func _clear() -> void:
	for n in kept:
		if is_instance_valid(n):
			n.queue_free()
	kept = []
	await _frames()

# A sheet at a table as a guest, aimed at a bandit, among three: its first aim answered by the check.
func _table_sheet(ch: Dictionary) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 4, "r": 1, "hp": 30}, {"id": "b2", "name": "Kenny", "art": "bandit", "c": 5, "r": 2, "hp": 30},
		{"id": "b3", "name": "Bram", "art": "bandit", "c": 6, "r": 1, "hp": 30}]}]
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.turn = {}
	var ss = Sub.new().setup(ch)
	root.add_child(ss)
	kept.append(ss)
	await _frames()
	return ss

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" → Sorrel\"\n"
	Sub.reload()
	await _inspiration()
	await _upcast_targets()
	print("srd_inspire: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- #8: Bardic Inspiration's die, held on the other player's sheet ----------
func _inspiration() -> void:
	# The bard's device: the gift carries the die and the bard's year, to a player at the table and to
	# one whose phone is away (it waits for them, as a heal does).
	var bard := _pc("2014", "Bard", 5, {"identity": {"name": "Lyra"}, "features": [{"name": "Bardic Inspiration", "description": "<p>You can inspire others… using a bonus action.</p>"}],
		"resources": [{"name": "Bardic Inspiration", "max": 3, "used": 0, "reset": "short"}]})
	net.role = "guest"
	net._dm = "q"
	net.ch = bard
	net.shared_file = ""
	net._guest_players = [{"name": "Lyra", "id": net.device_id()}, {"name": "Wren", "id": "y"}, {"name": "Snag", "id": "z", "away": true}, {"name": "The DM", "id": "q", "dm": true}]
	var f := Fight.start([{"id": "a", "name": "Lyra", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "a", 18, 14)
	Fight.set_init(f, "b", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	var bs = load("res://ui/sheet.gd").new().setup(bard)
	root.add_child(bs)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(bard, "obsidian")
	ui.active = true
	ui.net = net
	kept = [bs, ui]
	await _frames()
	var give := {}
	for e in Bonus.options(bard, Rules.compute(bard)):
		if str(e.kind) == "give":
			give = e
	net._out.clear()
	ui._bsel = {"n": 1, "to": "player:y"}
	await ui._bonus_go(give)
	var heals := _sent(net, "heal")
	var g: Dictionary = heals[0].g if heals.size() == 1 and heals[0].get("g") is Dictionary else {}
	ok("#8: Bardic Inspiration to Wren sends the die (d8 at bard 5) and the bard's year with it", int(g.get("die", 0)) == 8 and str(g.get("rules", "")) == "2014" and str(g.get("from", "")) == "Lyra", heals)
	net._out.clear()
	net.turn = {}
	ui._bsel = {"n": 1, "to": "player:z"}
	await ui._bonus_go(give)
	heals = _sent(net, "heal")
	ok("…to Snag, whose phone is away: sent all the same (it waits for them), with the die", heals.size() == 1 and int(heals[0].get("g", {}).get("die", 0)) == 8, heals)
	await _clear()
	net._guest_players = []
	net.fight = {}
	net.turn = {}

	# The other player's device: the die held on the sheet, a chip on Status.
	var wren := _pc("2014", "Fighter", 5)
	var ws = await _table_sheet(wren)
	net._heal_in(g)
	await _frames()
	var bi := Play.inspired(wren)
	ok("…Wren's device holds it: {die 8, from Lyra, rules 2014}", int(bi.get("die", 0)) == 8 and str(bi.get("from", "")) == "Lyra" and str(bi.get("rules", "")) == "2014", wren.state)
	var chips: Array = ws.status_list().filter(func(st): return str(st.name).begins_with("Inspired"))
	ok("…its chip on Status: \"Inspired: d8 from Lyra\", d8 on its badge", chips.size() == 1 and str(chips[0].name) == "Inspired: d8 from Lyra" and str(chips[0].get("badge", "")) == "d8", chips)
	# One at a time: a second bard's d6 takes its place.
	net._heal_in({"from": "Bram", "to": "Wren", "what": "Bardic Inspiration", "n": 0, "text": "a d6", "die": 6, "rules": "2024"})
	await _frames()
	chips = ws.status_list().filter(func(st): return str(st.name).begins_with("Inspired"))
	ok("one at a time: Bram's d6 (2024) replaces Lyra's d8", int(Play.inspired(wren).get("die", 0)) == 6 and chips.size() == 1 and str(chips[0].name) == "Inspired: d6 from Bram", [wren.state.get("inspired"), chips])
	# Drop it, from the chip.
	ws._inspired_info()
	await _frames()
	ok("its chip's sheet says the 2024 rule (when you fail) and has Drop it", _labels(root).any(func(l): return l.contains("when you fail")) and tap_text("Drop it"), _labels(root))
	await _frames()
	ok("…Drop it: gone from the sheet and Status", Play.inspired(wren).is_empty() and ws.status_list().filter(func(st): return str(st.name).begins_with("Inspired")).is_empty(), wren.state)

	# How long: 2014 ten minutes, 2024 an hour, by the clock; a rest ends it.
	var now := Time.get_unix_time_from_system()
	Play.set_inspired(wren, 8, "Lyra", "2014")
	wren.state.inspired.at = now - 590
	var at590 := not Play.inspired(wren).is_empty()
	wren.state.inspired.at = now - 601
	ok("2014: still held after 9 min 50 s, gone after 10 min", at590 and Play.inspired(wren).is_empty(), wren.state.inspired)
	ok("…gone from Status too", ws.status_list().filter(func(st): return str(st.name).begins_with("Inspired")).is_empty())
	Play.set_inspired(wren, 8, "Lyra", "2024")
	wren.state.inspired.at = now - 601
	var at601 := not Play.inspired(wren).is_empty()
	wren.state.inspired.at = now - 3601
	ok("2024: still held after 10 min, gone after an hour", at601 and Play.inspired(wren).is_empty(), wren.state.inspired)
	Play.set_inspired(wren, 8, "Lyra", "2014")
	Play.long_rest(wren)
	var long_gone := Play.inspired(wren).is_empty()
	Play.set_inspired(wren, 8, "Lyra", "2024")
	Play.short_rest(wren)
	ok("a long rest ends it; a short rest (an hour) too", long_gone and Play.inspired(wren).is_empty(), wren.state.get("inspired"))

	# A check rolled on the sheet: the result offers + d8 Inspiration before it goes on; using it adds
	# the die to that roll's total and says so, and the die is gone.
	Play.set_inspired(wren, 8, "Lyra", "2014")
	var res := []
	var roll := func(kind: String, title: String): res.append(await ws._d20(kind, "str", 5, title))
	roll.call("check", "Athletics check")
	await _frames()
	var asked := _label(root, "+ d8 Inspiration") != null
	ok("a check: asked, \"+ d8 Inspiration\" or \"Keep …\", with the roll so far", asked and _label(root, "Keep ", true) != null and _labels(root).any(func(l): return l.begins_with("Athletics check: ")) and _labels(root).any(func(l): return l.begins_with("d20 (")), _labels(root))
	tap_text("+ d8 Inspiration")
	await _frames()
	var m := RegEx.create_from_string("d20 \\((\\d+)\\) \\+ 5 \\+ (\\d+) Bardic Inspiration = (\\d+)").search(str(res[0][0]) if res.size() else "")
	ok("…+ d8 Inspiration: the die added to that roll's total, said on it, the die gone", m != null and int(m.get_string(2)) >= 1 and int(m.get_string(2)) <= 8
		and int(res[0][1]) == int(m.get_string(1)) + 5 + int(m.get_string(2)) and int(m.get_string(3)) == int(res[0][1]) and Play.inspired(wren).is_empty(), [res, wren.state.get("inspired")])
	# Keep: the roll as it was, the die still held; tapped away: the same.
	Play.set_inspired(wren, 8, "Lyra", "2014")
	res.clear()
	roll.call("save", "STR save")
	await _frames()
	ok("a save asks too", tap_text("Keep ", true))
	await _frames()
	ok("…Keep: the total is the d20 + 5, the die still held", res.size() == 1 and int(res[0][1]) == int(res[0][2]) + 5 and not str(res[0][0]).contains("Bardic") and not Play.inspired(wren).is_empty(), [res, wren.state.get("inspired")])
	res.clear()
	roll.call("check", "Stealth check")
	await _frames()
	var dim: Node = _label(root, "+ d8 Inspiration")
	while dim != null and not dim.is_in_group("cc_popup"):
		dim = dim.get_parent()
	var away := dim != null
	if away:
		dim.queue_free()  # (a tap outside the question)
	await _frames()
	ok("…tapped away: kept, the roll goes on as it was", away and res.size() == 1 and int(res[0][1]) == int(res[0][2]) + 5 and not Play.inspired(wren).is_empty(), [away, res])
	# Run out: nothing asked.
	wren.state.inspired.at = now - 601
	res.clear()
	roll.call("check", "Athletics check")
	await _frames()
	ok("run out (2014, 10 min): no question, the roll goes straight on", res.size() == 1 and _label(root, "+ d8 Inspiration") == null, [res, _labels(root)])

	# An attack at the bandit: the die goes into the roll sent to the DM (a natural 1 or 20 isn't asked:
	# a miss or a hit whatever is added).
	var sword := {"name": "Longsword", "kind": "weapon", "ab": "str", "toHit": 5, "damage": "1d8+3 slashing", "notes": ""}
	var sent_ok := false
	var att := []
	for k in 40:
		Play.set_inspired(wren, 8, "Lyra", "2014")
		net._out.clear()
		ws.rail_attack(sword)
		await _frames()
		if _label(root, "+ d8 Inspiration") == null:
			await _frames()
			continue  # a natural 1 or 20: not asked (below), roll again
		tap_text("+ d8 Inspiration")
		await _frames(6)
		att = _sent(net, "attack")
		var am := RegEx.create_from_string("d20 \\((\\d+)\\) \\+ 5 \\+ (\\d+) Bardic Inspiration = (\\d+)").search(JSON.stringify(att))
		sent_ok = att.size() == 1 and am != null and int(att[0].get("roll", -1)) == int(am.get_string(3)) and int(am.get_string(3)) == int(am.get_string(1)) + 5 + int(am.get_string(2)) \
			and int(am.get_string(1)) != 1 and int(am.get_string(1)) != 20 and Play.inspired(wren).is_empty()
		break
	ok("an attack: + d8 Inspiration's die is in the roll sent to the DM, said in its dice; the die gone", sent_ok, att)
	Play.set_inspired(wren, 8, "Lyra", "2014")
	var qs := [{"kind": "attack", "title": "Longsword", "d": 20, "bonus": 5}, {"kind": "attack", "title": "Longsword", "d": 1, "bonus": 5},
		{"kind": "save", "title": "STR save", "d": 9, "bonus": 3, "fail": "Paralyzed"}]
	for q in qs:
		await ws._again(q)
	var n20: int = qs[0].get("plus", []).size()
	var n1: int = qs[1].get("plus", []).size()
	var nf: int = qs[2].get("plus", []).size()
	ok("…an attack's natural 1 or 20, and a save that fails on its own: never asked, the die kept", n20 == 0 and n1 == 0 and nf == 0 and _label(root, "+ d8 Inspiration") == null
		and not Play.inspired(wren).is_empty(), [n20, n1, nf, _labels(root)])

	# The DM's call for a save (ui/save_ask.gd): offered on the card when the roll fails and the die can
	# still make it, before the save goes on (core/table_net.gd take_hit).
	Play.set_inspired(wren, 8, "Lyra", "2014")
	var h := {"id": "sv1", "who": "The DM", "from": "A pit trap", "attack": "Pit trap", "ask": true, "save_ab": "dex", "dc": 15, "dmg": 10, "type": "bludgeoning", "half": true, "to": "Wren"}
	net._hit_in(h)
	await _frames()
	var pads: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/save_ask.gd"))
	var bonus := int(pads[0]._bonus) if pads.size() else 0
	if pads.size():
		pads[0]._finish({"n": 14 - bonus, "app": true})  # a 14: one short of DC 15
	await _frames()
	ok("the DM's save, 14 vs DC 15: the card asks + d8 Inspiration, saying it failed", pads.size() == 1 and _label(root, "+ d8 Inspiration") != null
		and _labels(root).any(func(l): return l == "DEX save: failed") and _labels(root).has("DC 15"), _labels(root))
	tap_text("+ d8 Inspiration")
	await _frames()
	var said := str(h.get("save_said", ""))
	var sm := RegEx.create_from_string("\\+ (\\d+) Bardic Inspiration = (\\d+) vs DC 15: made it").search(said)
	ok("…used: the die added to the save, which makes it (half damage), the die gone", sm != null and int(sm.get_string(2)) == 14 + int(sm.get_string(1)) and int(h.get("taken", -1)) == 5
		and Play.inspired(wren).is_empty(), [said, h.get("taken")])
	ok("…in the save's History line too", str(net.log_entry("sv1").get("save_roll", {})).contains("Bardic Inspiration"), net.log_entry("sv1"))
	# Made it already: nothing asked, the die kept.
	Play.set_inspired(wren, 8, "Lyra", "2014")
	var h2 := {"id": "sv2", "who": "The DM", "from": "A pit trap", "attack": "Pit trap", "ask": true, "save_ab": "dex", "dc": 15, "dmg": 10, "type": "bludgeoning", "half": true, "to": "Wren"}
	net._hit_in(h2)
	await _frames()
	pads = root.get_children().filter(func(n): return n.get_script() == load("res://ui/save_ask.gd"))
	if pads.size():
		pads[0]._finish({"n": 18 - bonus, "app": true})
	await _frames()
	ok("a save made already (18 vs 15): not asked, the die kept", h2.get("save_made", false) == true and _label(root, "+ d8 Inspiration") == null and not Play.inspired(wren).is_empty(), [h2.get("save_said"), wren.state.get("inspired")])

	# Initiative (a Dexterity check) from the turn order's call: asked before it's sent.
	var ff := Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"}], net.device_id())
	net.fight = ff
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	kept.append(tu)
	tu.set_character(wren, "obsidian")
	tu.active = true
	tu.net = net
	await _frames()
	var card: Control = tu._ask_card(Fight.entry(ff, "me1"))
	root.add_child(card)
	kept.append(card)
	await _frames()
	net._out.clear()
	tap_text("Roll d20", true)
	await _frames()
	var init_asked := _label(root, "+ d8 Inspiration") != null
	tap_text("+ d8 Inspiration")
	await _frames()
	var inits: Array = _sent(net, "fight_op").filter(func(o): return str(o.get("op", "")) == "init")
	var dex := int(Rules.compute(wren).initiative.total)
	ok("initiative from the turn order's call: asked, and the total sent has the die (the d20 + %d + 1..8)" % dex, init_asked and inits.size() == 1
		and int(inits[0].total) - int(inits[0].d) - dex >= 1 and int(inits[0].total) - int(inits[0].d) - dex <= 8 and Play.inspired(wren).is_empty(), [init_asked, inits])
	net.fight = {}
	await _clear()

# ---------- #20: a higher slot adds targets to a save-condition spell ----------
const SLOTS := {"standard": [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0}]}

# The free rules' own spells of that year, as the class's.
static func _srd(names: Array, year: String, cls := "Wizard") -> Array:
	return names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true))

# The pickers open now (ui/target_pick.gd), not the ones answered.
func _pickers() -> Array:
	return root.get_children().filter(func(n): return n.get_script() == load("res://ui/target_pick.gd") and not n.is_queued_for_deletion())

func _upcast_targets() -> void:
	var InApp = load("res://core/in_app.gd")
	var up := func(n: String, y: String) -> int: return int(InApp.save_cond_of(n, y).get("up", 0))
	# The data, by year (data/srd_spells.json: "one additional … for each slot level above …").
	for y in ["2014", "2024"]:
		ok("#20: %s Hold Person, Hold Monster, Charm Person, Blindness/Deafness, Banishment: one more for each slot level above" % y,
			["Hold Person", "Hold Monster", "Charm Person", "Blindness/Deafness", "Banishment"].all(func(n): return up.call(n, y) == 1))
		ok("…%s Fear, Web, Entangle, Hypnotic Pattern, the Dominates: none (an area, or only longer)" % y,
			["Fear", "Web", "Entangle", "Hypnotic Pattern", "Dominate Person", "Dominate Beast", "Dominate Monster", "Sleep", "Color Spray", "Stinking Cloud"].all(func(n): return up.call(n, y) == 0))
	ok("Hideous Laughter: 2024 only (SRD 5.1's has no higher-level text)", up.call("Hideous Laughter", "2014") == 0 and up.call("Hideous Laughter", "2024") == 1)

	for y in ["2014", "2024"]:
		var wz := _pc(y, "Wizard", 7, {"spells": _srd(["Hold Person", "Hideous Laughter"], y), "spellSlots": SLOTS.duplicate(true)})
		var ws = await _table_sheet(wz)
		var ff := Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}, {"id": "b1", "name": "Sorrel", "art": "bandit"},
			{"id": "b2", "name": "Kenny", "art": "bandit"}, {"id": "b3", "name": "Bram", "art": "bandit"}], net.device_id())
		Fight.set_init(ff, "me1", 18, 14)
		for b in ["b1", "b2", "b3"]:
			Fight.set_init(ff, b, 1, 1)
		Fight.next(ff)
		net.fight = ff
		net.my_turn()
		var new_turn := func() -> void:
			for k in 4:
				Fight.next(ff)
			net.turn = {}
			net.my_turn()
		var si := {}
		for j in ws.s.spells.size():
			si[str(ws.s.spells[j].name)] = j
		var conds := func() -> Array: return _sent(net, "attack").filter(func(r): return r.get("cond") is Array)
		var cast := func(n: String, lv: int) -> void:
			net._out.clear()
			await ws._cast(int(si.get(n, -1)), lv)

		# Hold Person with a 4th-level slot: Sorrel (aimed first), then Kenny, then Bram; three saves.
		cast.call("Hold Person", 4)
		await _frames()
		var p1: Array = _pickers()
		var l1: Array = _labels(p1[0]) if p1.size() else []
		ok("%s Hold Person, a 4th-level slot: the picker again, \"Second target (Hold Person, 2 of 3)\", Sorrel (picked) not listed, That's all" % y, p1.size() == 1
			and l1.has("Second target (Hold Person, 2 of 3)") and l1.has("Kenny") and l1.has("Bram") and not l1.has("Sorrel") and l1.has("That's all"), l1)
		if p1.size():
			p1[0]._pick("b2")
		await _frames()
		var p2: Array = _pickers()
		var l2: Array = _labels(p2[0]) if p2.size() else []
		ok("…then \"Third target (Hold Person, 3 of 3)\", neither Sorrel nor Kenny listed", p2.size() == 1 and l2.has("Third target (Hold Person, 3 of 3)") and l2.has("Bram")
			and not l2.has("Kenny") and not l2.has("Sorrel"), l2)
		if p2.size():
			p2[0]._pick("b3")
		await _frames()
		var got: Array = conds.call()
		ok("…3 save lines on the DM's card, to 3 different creatures, each Paralyzed on a failed WIS save", got.size() == 3 and got.map(func(r): return str(r.to_id)) == ["b1", "b2", "b3"]
			and got.all(func(r): return r.cond == ["Paralyzed"] and str(r.save_ab) == "wis" and r.get("conc", false) == true), got)
		ok("…one 4th-level slot spent, my token still aimed at Sorrel", int(wz.spellSlots.standard[3].used) == 1 and str(net.my_target().get("id", "")) == "b1", [wz.spellSlots.standard[3], net.my_target()])
		# That's all after the second.
		new_turn.call()
		cast.call("Hold Person", 4)
		await _frames()
		p1 = _pickers()
		if p1.size():
			p1[0]._pick("b3")
		await _frames()
		var tapped := tap_text("That's all")
		await _frames()
		got = conds.call()
		ok("…That's all after the second: 2 saves (Sorrel, Bram)", tapped and _pickers().is_empty() and got.map(func(r): return str(r.to_id)) == ["b1", "b3"], [tapped, got])
		# Closed: nothing cast, the slot kept.
		new_turn.call()
		var used3 := int(wz.spellSlots.standard[2].used)
		cast.call("Hold Person", 3)
		await _frames()
		p1 = _pickers()
		if p1.size():
			p1[0]._finish({"cancel": true})
		await _frames()
		ok("…the second picker closed: not cast, nothing sent, the 3rd-level slot kept", p1.size() == 1 and conds.call().is_empty() and int(wz.spellSlots.standard[2].used) == used3,
			[p1.size(), conds.call(), wz.spellSlots.standard[2]])
		# At its own level: one, no second question.
		new_turn.call()
		cast.call("Hold Person", 2)
		await _frames()
		ok("…at its own level (2nd): no second question, 1 save (Sorrel)", _pickers().is_empty() and conds.call().map(func(r): return str(r.to_id)) == ["b1"], [_pickers().size(), conds.call()])
		for p in _pickers():
			p._finish({"cancel": true})
		# Hideous Laughter with a 3rd-level slot: 2014 one creature; 2024 one more each level above 1st.
		new_turn.call()
		cast.call("Hideous Laughter", 3)
		await _frames()
		if y == "2014":
			ok("2014 Hideous Laughter with a 3rd-level slot: one target, no second question", _pickers().is_empty() and conds.call().size() == 1, [_pickers().size(), conds.call()])
		else:
			p1 = _pickers()
			l1 = _labels(p1[0]) if p1.size() else []
			ok("2024 Hideous Laughter with a 3rd-level slot: \"Second target (Hideous Laughter, 2 of 3)\"", l1.has("Second target (Hideous Laughter, 2 of 3)"), l1)
			if p1.size():
				p1[0]._pick("b2")
			await _frames()
			tap_text("That's all")
			await _frames()
			ok("…two saves (Sorrel, Kenny), Prone and Incapacitated", conds.call().map(func(r): return str(r.to_id)) == ["b1", "b2"] and conds.call().all(func(r): return r.cond == ["Prone", "Incapacitated"]), conds.call())
		for p in _pickers():
			p._finish({"cancel": true})
		# 2014's "within 30 feet of each other" said on the picker (SRD 5.1 Hold Person).
		if y == "2014":
			new_turn.call()
			cast.call("Hold Person", 3)
			await _frames()
			p1 = _pickers()
			ok("2014 Hold Person: the picker says they must be within 30 ft of each other", p1.size() == 1 and _labels(p1[0]).any(func(l): return l.contains("within 30 ft of each other")), _labels(p1[0]) if p1.size() else [])
			for p in p1:
				p._finish({"cancel": true})
			await _frames()
		net.fight = {}
		net.turn = {}
		await _clear()
	# No picker (out of a fight): one target, as before.
	var wo := _pc("2014", "Wizard", 7, {"spells": _srd(["Hold Person"], "2014"), "spellSlots": SLOTS.duplicate(true)})
	var wso = await _table_sheet(wo)
	net._out.clear()
	await wso._cast(0, 4)
	await _frames()
	var out_f: Array = _sent(net, "attack").filter(func(r): return r.get("cond") is Array)
	ok("out of a fight (no picker): Hold Person with a 4th-level slot goes to the one aimed at, as before", _pickers().is_empty() and out_f.map(func(r): return str(r.to_id)) == ["b1"], out_f)
	await _clear()
