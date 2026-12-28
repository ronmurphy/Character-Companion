# Casting rules from Duet's SRD gaps (2026-12-20), the owner's design: #23, 2024's free casts (Favored
# Enemy's Hunter's Mark, a feat's or species' spell) spent first, then a slot as any prepared spell
# (2014 and an item's spells keep to their uses); #15, Quickened Spell: a row in the turn's Bonus list,
# an action spell cast as the bonus action for 2 sorcery points (2024: no level 1+ spell before or
# after it in the turn; 2014: the bonus-action spell rule). Characters are built here: no test
# character needed. The Quickened Spell checks go through taps, as a player's.
# Run through tests/all.sh (srd_casts), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const Rules := preload("res://core/engine.gd")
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
		"abilities": {"str": {"base": 10}, "dex": {"base": 14}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 14}, "cha": {"base": 16}},
		"items": [], "spells": [], "features": [], "modifiers": [], "resources": [], "hp": {"base": 30}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

# 2024's Favored Enemy as D&D Beyond sends it: Hunter's Mark with its own uses and no slot.
static func _hm(used: int, mx := 2, source := "Favored Enemy") -> Dictionary:
	return {"name": "Hunter's Mark", "level": 1, "source": source, "prepared": true, "alwaysPrepared": true, "castingTime": "1 bonus action",
		"range": {"origin": "Ranged", "feet": 90}, "duration": "Concentration, up to 1 hour", "concentration": true, "usesSlot": false,
		"uses": {"max": mx, "used": used, "reset": "long"}}

static func _ranger(year: String, used: int, slots := [{"level": 1, "max": 3, "used": 0}]) -> Dictionary:
	return _pc(year, "Ranger", 5, {"spells": [_hm(used)], "spellSlots": {"standard": slots.duplicate(true)}})

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false)

func _said(n: Node, text: String) -> bool:
	return _labels(n).any(func(l): return str(l.text).contains(text))

func _run() -> void:
	await _free_casts()
	await _quickened()
	print("srd_casts: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- #23: 2024's free casts, then slots ----------
func _free_casts() -> void:
	# Hunter's Mark, 2024 ranger: its 2 free casts spent, a level 1 slot left: cast with the slot.
	var r24 := _ranger("2024", 2)
	ok("#23: 2024 Hunter's Mark, free casts 2 of 2 spent, a level 1 slot left: cast at level 1", Play.cast(r24, 0, -1) == 1, Play.last_spent)
	ok("…its level 1 slot spent, its uses as they were", int(r24.spellSlots.standard[0].used) == 1 and int(r24.spells[0].uses.used) == 2 and Play.last_spent.get("key", "") == "slot:1",
		[r24.spellSlots, r24.spells[0].uses, Play.last_spent])
	ok("…Play.can_cast, quick_level and cast_options agree (level 1, the slots)", Play.can_cast(r24, 0) and Play.quick_level(r24, 0) == 1 and Play.cast_options(r24, 0).size() == 1,
		[Play.can_cast(r24, 0), Play.quick_level(r24, 0), Play.cast_options(r24, 0)])
	# Free casts left: one of them, no slot, and no slot buttons while they last.
	var f24 := _ranger("2024", 1)
	ok("#23: a free cast left: cast at level 1, the use spent, no slot", Play.cast(f24, 0, -1) == 1 and int(f24.spells[0].uses.used) == 2 and int(f24.spellSlots.standard[0].used) == 0,
		[f24.spells[0].uses, f24.spellSlots])
	ok("…a free cast left: no slot buttons yet", Play.cast_options(_ranger("2024", 0), 0).is_empty())
	# Its own level's slots spent, a level 2 left: the higher slot asked for, as any prepared spell.
	var h24 := _ranger("2024", 2, [{"level": 1, "max": 4, "used": 4}, {"level": 2, "max": 2, "used": 0}])
	ok("#23: free casts and level 1 slots spent: quick_level -1 (the higher-slot question), a level 2 slot castable",
		Play.quick_level(h24, 0) == -1 and Play.can_cast(h24, 0) and Play.cast(h24, 0, 2) == 2 and int(h24.spellSlots.standard[1].used) == 1, [Play.quick_level(h24, 0), h24.spellSlots])
	# Nothing left at all: -1, and "No uses left" stays the sheet's words.
	var n24 := _ranger("2024", 2, [{"level": 1, "max": 2, "used": 2}])
	ok("#23: no free cast and no slot: -1", Play.cast(n24, 0, -1) == -1 and not Play.can_cast(n24, 0), Play.last_spent)
	# 2014 as it was: its uses only.
	var r14 := _ranger("2014", 2)
	ok("#23: 2014 with its uses spent: -1 as before, no slot spent", Play.cast(r14, 0, -1) == -1 and int(r14.spellSlots.standard[0].used) == 0 and Play.cast_options(r14, 0).is_empty(),
		[r14.spellSlots, Play.cast_options(r14, 0)])
	# An item's spell never takes a slot: D&D Beyond's (its source the item's name), or the app's (item).
	var it24 := _pc("2024", "Ranger", 5, {"items": [{"id": "w1", "name": "Wand of Webs", "quantity": 1}], "spells": [_hm(2, 2, "Wand of Webs")],
		"spellSlots": {"standard": [{"level": 1, "max": 3, "used": 0}]}})
	it24.spells[0]["name"] = "Web"
	ok("#23: 2024, an item's spell with its uses spent: -1, no slot", Play.cast(it24, 0, -1) == -1 and int(it24.spellSlots.standard[0].used) == 0, it24.spellSlots)
	it24.spells[0].uses["used"] = 1
	Play.cast(it24, 0, -1)
	var PlayS: Script = load("res://core/play.gd")  # by name: the check runs on the old code too
	var iw := str(PlayS.call("free_words", PlayS.call("free_cast", it24, it24.spells[0]))) if PlayS.has_method("free_words") else "(no free_words)"
	ok("…its last use: said as the item's, \"From Wand of Webs: 0 left\"", iw == "From Wand of Webs: 0 left", iw)
	# A separate counter named Favored Enemy, and Hunter's Mark a plain prepared spell: the counter first.
	var c24 := _pc("2024", "Ranger", 5, {"spells": [{"name": "Hunter's Mark", "level": 1, "source": "Ranger", "prepared": true, "alwaysPrepared": true,
		"castingTime": "1 bonus action", "usesSlot": true, "uses": null, "concentration": true}],
		"resources": [{"name": "Favored Enemy", "max": 2, "used": 0, "reset": "long"}], "spellSlots": {"standard": [{"level": 1, "max": 3, "used": 3}, {"level": 2, "max": 2, "used": 0}]}})
	ok("#23: a Favored Enemy counter, level 1 slots spent: Cast is still at level 1 (quick_level 1)", Play.quick_level(c24, 0) == 1, Play.quick_level(c24, 0))
	ok("…cast: the counter spent, no slot", Play.cast(c24, 0, 1) == 1 and int(c24.resources[0].used) == 1 and int(c24.spellSlots.standard[1].used) == 0
		and str(Play.last_spent.get("free", "")) == "res:0", [c24.resources, c24.spellSlots, Play.last_spent])
	ok("…given back (the DM's Undo, a closed pad): \"a use of Favored Enemy\"", Play.unspend(c24, Play.last_spent) == "a use of Favored Enemy" and int(c24.resources[0].used) == 0, c24.resources)
	ok("…a level 2 slot picked on purpose is a slot (an upcast), not a free cast", Play.cast(c24, 0, 2) == 2 and int(c24.resources[0].used) == 0 and int(c24.spellSlots.standard[1].used) == 1,
		[c24.resources, c24.spellSlots])
	c24.resources[0]["used"] = 2
	ok("…the counter spent and level 1 slots gone: the higher-slot question (quick_level -1)", Play.quick_level(c24, 0) == -1, Play.quick_level(c24, 0))
	var c14 := c24.duplicate(true)
	c14.meta.rules = "2014"
	c14.resources[0]["used"] = 0
	ok("…2014: no free casts from a counter (Favored Enemy has none in SRD 5.1): level 1 slots spent, the higher-slot question", Play.quick_level(c14, 0) == -1 and Play.cast(c14, 0, 1) == -1
		and int(c14.resources[0].used) == 0, [Play.quick_level(c14, 0), c14.resources])
	# The Bonus list's row says what's left: free casts, then the slots.
	var bl := Bonus._spell_line(r24, 0, r24.spells[0])
	ok("#23: the Bonus list's Hunter's Mark row, free casts spent: its slots", bl.contains("a level 1 slot (2 left)"), bl)
	ok("…a counter's row: \"Favored Enemy: 2 of 2 left\"", Bonus._spell_line(c14.merged({"meta": {"rules": "2024"}}, true), 0, c14.spells[0]).contains("Favored Enemy: 2 of 2 left"),
		Bonus._spell_line(c14.merged({"meta": {"rules": "2024"}}, true), 0, c14.spells[0]))
	# The turn lock (2024: one slot a turn): a free cast is fine after a slotted spell; once the free
	# casts are spent it's a slot, and refused.
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.role = "guest"
	net._dm = "dmdev"
	var tl := _ranger("2024", 1)
	net.ch = tl
	net.fight = {"on": true, "id": "f23", "round": 1, "cur": "p1", "list": [{"id": "p1", "name": "Wren", "dev": net.device_id()}, {"id": "g1", "name": "Goblin", "dev": ""}]}
	net.turn = {}
	net.my_turn()
	net.spell_cast({"lv": 1, "ct": "action", "slot": true})  # Cure Wounds with a slot, this turn
	ok("#23: 2024, a slot spent this turn: Hunter's Mark's free cast still allowed", net.act_block("bonus", 0, {"spell": tl.spells[0]}) == "", net.act_block("bonus", 0, {"spell": tl.spells[0]}))
	tl.spells[0].uses["used"] = 2
	ok("…its free casts spent: it takes a slot, refused (one a turn)", net.act_block("bonus", 0, {"spell": tl.spells[0]}).begins_with("A spell slot is spent this turn already"),
		net.act_block("bonus", 0, {"spell": tl.spells[0]}))
	net.fight = {}
	net.turn = {}
	net.role = ""
	# The cast's message (outside a fight): "Free cast (Favored Enemy): 1 left", then a slot's level.
	var ms := _ranger("2024", 0)
	load("res://core/srd_spells.gd").fill(ms)
	net.ch = ms
	var sh = load("res://ui/sheet.gd").new().setup(ms)
	root.add_child(sh)
	await _frames()
	await sh._cast(0, -1)
	await _frames()
	ok("#23: the sheet's Cast, a free cast: \"Free cast (Favored Enemy): 1 left\", no slot", _said(root, "Free cast (Favored Enemy): 1 left") and int(ms.spellSlots.standard[0].used) == 0,
		[_labels(root).map(func(l): return l.text).filter(func(x): return str(x).contains("Free") or str(x).contains("Hunter")), ms.spellSlots])
	await sh._cast(0, -1)
	await _frames()
	await sh._cast(0, -1)
	await _frames()
	ok("…the third: \"Hunter's Mark · level 1 slot\", the slot spent", _said(root, "Hunter's Mark · level 1 slot") and int(ms.spellSlots.standard[0].used) == 1 and int(ms.spells[0].uses.used) == 2,
		[ms.spellSlots, ms.spells[0].uses])
	sh.queue_free()
	await _frames()

# ---------- #15: Quickened Spell ----------
# A tap on the control showing text (a chip, a button), as a finger would. False when none shows it.
func _tap(n: Node, text: String) -> bool:
	for l in _labels(n):
		if str(l.text) != text:
			continue
		var c: Node = l
		while c is Control:
			if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					c.gui_input.emit(ev)
				return true
			c = c.get_parent()
	return false

static func _sorc(year: String, pts_used := 0, more := {}) -> Dictionary:
	var sp := func(n: String, lv: int, ct: String, origin: String, feet: int, conc: bool) -> Dictionary:
		return {"name": n, "level": lv, "source": "Sorcerer", "prepared": true, "castingTime": ct, "range": {"origin": origin, "feet": feet},
			"duration": "Concentration, up to 1 minute" if conc else "Instantaneous", "concentration": conc, "usesSlot": lv > 0, "uses": null}
	var ch := _pc(year, "Sorcerer", 5, {"identity": {"name": "Ash"},
		"features": [{"name": "Metamagic Options: Quickened Spell", "source": "Sorcerer 3", "kind": "option", "description": "Change a spell's casting time to a bonus action."}],
		"resources": [{"name": "Sorcery Points", "max": 4, "used": pts_used, "reset": "long"}],
		"spells": [sp.call("Detect Magic", 1, "1 action", "Self", 0, true), sp.call("Blur", 2, "1 action", "Self", 0, true),
			sp.call("Prestidigitation", 0, "1 action", "Ranged", 10, false), sp.call("Misty Step", 2, "1 bonus action", "Self", 0, false),
			sp.call("Fire Bolt", 0, "1 action", "Ranged", 120, false)],
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}})
	ch.merge(more, true)
	load("res://core/srd_spells.gd").fill(ch)
	return ch

static func _quick_row(ch: Dictionary) -> Dictionary:
	for e in Bonus.options(ch, Rules.compute(ch)):
		if str(e.name) == "Quickened Spell":
			return e
	return {}

func _quickened() -> void:
	# The row: with the feature (D&D Beyond's Metamagic pick, the name anywhere) and a Sorcery Points counter.
	var so := _sorc("2024")
	var row := _quick_row(so)
	ok("#15: a 2024 sorcerer with 4 sorcery points: the Bonus list has Quickened Spell", not row.is_empty() and str(row.get("group", "")) == "Features", row)
	ok("…its line, its points as uses, its button", str(row.get("line", "")) == "2 sorcery points: cast an action spell as your bonus action"
		and int(row.get("uses", {}).get("max", 0)) == 4 and int(row.get("uses", {}).get("left", 0)) == 4 and row.get("btns", []) == ["Pick a spell"] and row.get("ok", false) == true, row)
	var none1 := _sorc("2024")
	none1.features = []
	var none2 := _sorc("2024")
	none2.resources = []
	ok("…not without the feature, nor without the counter", _quick_row(none1).is_empty() and _quick_row(none2).is_empty())
	var low := _quick_row(_sorc("2024", 3))
	ok("#15: 1 point left: the row says so, its button dimmed", low.get("ok", true) == false and str(low.get("note", "")).contains("it takes 2 (1 left)"), low)

	# In a fight, on your turn (2024): the list, the cast, the bonus action used, the action free.
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = so
	var f: Dictionary = Fight.start([{"id": "a", "name": "Ash", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "a", 18, 14)
	Fight.set_init(f, "b", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	var sh = load("res://ui/sheet.gd").new().setup(so)
	root.add_child(sh)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(so, "obsidian")
	ui.active = true
	ui.net = net
	await _frames()
	ui._bonus_list()
	await _frames()
	ok("#15: the turn's Bonus list shows the row and its line", _said(ui._pop, "Quickened Spell") and _said(ui._pop, "2 sorcery points: cast an action spell as your bonus action"))
	var tapped := _tap(ui._pop, "Pick a spell")
	await _frames()
	var chips: Array = _labels(ui._pop).map(func(l): return str(l.text)) if ui._pop != null and is_instance_valid(ui._pop) else []
	ok("…Pick a spell: the action spells (Detect Magic, Blur, Prestidigitation), not Misty Step (a bonus action already)",
		tapped and chips.has("Detect Magic, level 1") and chips.has("Blur, level 2") and chips.has("Prestidigitation") and not chips.any(func(x): return x.begins_with("Misty Step")), chips)
	var tapped2 := _tap(ui._pop, "Detect Magic, level 1") if ui._pop != null and is_instance_valid(ui._pop) else false
	await _frames(6)
	var tu: Dictionary = net.my_turn()
	ok("#15: Detect Magic quickened: 2 sorcery points and a level 1 slot spent", tapped2 and int(so.resources[0].used) == 2 and int(so.spellSlots.standard[0].used) == 1, [tapped2, so.resources, so.spellSlots])
	ok("…the bonus action used, the action still free", tu.get("bonus", false) == true and tu.get("action", true) == false and net.act_block("cast") == "", [tu, net.act_block("cast")])
	ok("…the turn says so (\"Quickened Detect Magic\") and keeps it as a quick bonus-action spell", (tu.get("did", []) as Array).has("Bonus: Quickened Detect Magic")
		and (tu.get("spells", []) as Array).size() == 1 and tu.spells[0].get("quick", false) == true and str(tu.spells[0].get("ct", "")) == "bonus", tu)
	ok("…the message says it", _said(root, "Quickened Spell: your bonus action, 2 sorcery points (2 left)"))
	var si := {}
	for j in so.spells.size():
		si[str(so.spells[j].name)] = j
	var blur: Dictionary = sh.s.spells[si["Blur"]]
	ok("#15 (2024): after it, a level 1+ spell with the action is refused", net.act_block("cast", 0, {"spell": blur}) == "After a Quickened Spell, only cantrips this turn.", net.act_block("cast", 0, {"spell": blur}))
	await sh._cast(si["Blur"], -1)
	await _frames()
	ok("…tapped anyway: not cast, no level 2 slot spent", int(so.spellSlots.standard[1].used) == 0, so.spellSlots)
	ok("…a cantrip with the action is fine", net.act_block("cast", 0, {"spell": sh.s.spells[si["Prestidigitation"]]}) == "")
	# The next round: a level 1 spell with the action first, then Quickened Spell is refused (2024).
	net.fight.round = 2
	net.turn = {}
	net.my_turn()
	await sh._cast(si["Detect Magic"], -1)
	await _frames()
	ok("#15 (2024): a level 1 spell cast first: Quickened Spell refused", net.act_block("bonus", 0, {"spell": blur, "quick": true}) == "A spell of level 1 or higher was cast this turn: no Quickened Spell now.",
		net.act_block("bonus", 0, {"spell": blur, "quick": true}))
	ui._bonus_list()
	await _frames()
	_tap(ui._pop, "Pick a spell")
	await _frames()
	var pts := int(so.resources[0].used)
	if ui._pop != null and is_instance_valid(ui._pop):
		_tap(ui._pop, "Blur, level 2")
	await _frames(6)
	ok("…tapped anyway: no points, no slot, the bonus action unused", int(so.resources[0].used) == pts and int(so.spellSlots.standard[1].used) == 0 and net.my_turn().get("bonus", true) == false,
		[so.resources, so.spellSlots, net.my_turn()])
	# 2014: the bonus-action spell rule counts it (SRD 5.1): only a cantrip of 1 action with the action.
	var q14 := {"lv": 1, "ct": "bonus", "slot": true, "quick": true}
	ok("#15 (2014): after a quickened spell, a level 2 spell with the action is refused; a cantrip is fine",
		Fight.spell_block("2014", [q14], {"lv": 2, "ct": "action", "slot": true}) == "You cast a bonus-action spell this turn: only a cantrip of 1 action now."
		and Fight.spell_block("2014", [q14], {"lv": 0, "ct": "action", "slot": false}) == "")
	ok("…2014, a level 1 spell with the action first: a quickened one refused; after a cantrip, fine",
		Fight.spell_block("2014", [{"lv": 1, "ct": "action", "slot": true}], q14).begins_with("Another spell was cast this turn")
		and Fight.spell_block("2014", [{"lv": 0, "ct": "action", "slot": false}], q14) == "")
	ok("…2024: a quickened cantrip after a cantrip with the action is fine",
		Fight.spell_block("2024", [{"lv": 0, "ct": "action", "slot": false}], {"lv": 0, "ct": "bonus", "slot": false, "quick": true}) == "")
	# A 2014 sorcerer at the table: quickened Detect Magic, then Blur with the action refused.
	var s14 := _sorc("2014")
	net.ch = s14
	net.fight.round = 3
	net.turn = {}
	net.my_turn()
	sh.queue_free()
	ui.queue_free()
	await _frames()
	var Sub := GDScript.new()  # its to-hit pad closed, no target asked (Fire Bolt's quickened cast below)
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn []\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n"
	Sub.reload()
	sh = Sub.new().setup(s14)
	root.add_child(sh)
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(s14, "obsidian")
	ui.active = true
	ui.net = net
	await _frames()
	ui._bonus_list()
	await _frames()
	_tap(ui._pop, "Pick a spell")
	await _frames()
	if ui._pop != null and is_instance_valid(ui._pop):
		_tap(ui._pop, "Detect Magic, level 1")
	await _frames(6)
	ok("#15 (2014): quickened Detect Magic: 2 points, the bonus action", int(s14.resources[0].used) == 2 and net.my_turn().get("bonus", false) == true and net.my_turn().get("action", true) == false,
		[s14.resources, net.my_turn()])
	ok("…then Blur with the action: refused, only a cantrip of 1 action", net.act_block("cast", 0, {"spell": sh.s.spells[si["Blur"]]}) == "You cast a bonus-action spell this turn: only a cantrip of 1 action now.",
		net.act_block("cast", 0, {"spell": sh.s.spells[si["Blur"]]}))
	# A quickened Fire Bolt whose to-hit pad is closed: not cast, the points and the bonus action back
	# (MUST_KNOW: a closed question passes nothing).
	net.fight.round = 4
	net.turn = {}
	net.my_turn()
	ui._bonus_list()
	await _frames()
	_tap(ui._pop, "Pick a spell")
	await _frames()
	var fb_tap := _tap(ui._pop, "Fire Bolt") if ui._pop != null and is_instance_valid(ui._pop) else false
	await _frames(6)
	ok("#15: a quickened Fire Bolt, its to-hit pad closed: the 2 points and the bonus action back", fb_tap and int(s14.resources[0].used) == 2 and net.my_turn().get("bonus", true) == false
		and not (net.my_turn().get("did", []) as Array).has("Bonus: Quickened Fire Bolt") and _said(root, "Given back: 2 sorcery points."), [fb_tap, s14.resources, net.my_turn()])
	# Under 2 points (the next round): the button says so, nothing opens, nothing spent.
	s14.resources[0]["used"] = 3
	net.fight.round = 5
	net.turn = {}
	net.my_turn()
	var slots14 := int(s14.spellSlots.standard[0].used)
	ui._bonus_list()
	await _frames()
	_tap(ui._pop, "Pick a spell")
	await _frames()
	var shown: Array = _labels(ui._pop).map(func(l): return str(l.text)) if ui._pop != null and is_instance_valid(ui._pop) else []
	ok("#15: 1 point left: Pick a spell opens no list, nothing spent, it says why", not shown.has("Detect Magic, level 1") and int(s14.resources[0].used) == 3
		and int(s14.spellSlots.standard[0].used) == slots14 and net.my_turn().get("bonus", true) == false and _said(root, "Not enough sorcery points: it takes 2 (1 left)"), [shown, s14.resources])
	# Outside a fight (no turn lock): the list's cast (sheet.rail_cast, quickened) spends the points and casts.
	net.fight = {}
	net.turn = {}
	var out := _sorc("2024")
	net.ch = out
	sh.queue_free()
	ui.queue_free()
	await _frames()
	sh = load("res://ui/sheet.gd").new().setup(out)
	root.add_child(sh)
	await _frames()
	if sh.get_method_argument_count("rail_cast") >= 2:  # (the old code's has one: the check runs on it too)
		sh.call("rail_cast", si["Detect Magic"], true)
	await _frames(6)
	ok("#15: outside a fight: 2 points and the slot spent, the spell cast (concentrating)", int(out.resources[0].used) == 2 and int(out.spellSlots.standard[0].used) == 1
		and Play.concentration(out) == "Detect Magic", [out.resources, out.spellSlots, Play.concentration(out)])
	# The DM's Undo of a quickened heal, or a closed pad: the slot and the points back together.
	out.resources[0]["used"] = 2
	out.spellSlots.standard[0]["used"] = 1
	var back := Play.unspend(out, {"key": "slot:1", "level": 1, "quick": {"key": "res:0", "n": 2}})
	ok("#15: given back: \"your 1st-level slot and 2 sorcery points\"", back == "your 1st-level slot and 2 sorcery points" and int(out.resources[0].used) == 0 and int(out.spellSlots.standard[0].used) == 0,
		[back, out.resources, out.spellSlots])
	net.role = ""
	sh.queue_free()
	await _frames()
