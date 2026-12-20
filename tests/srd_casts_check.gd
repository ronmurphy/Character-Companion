# Casting rules from Duet's SRD gaps (2026-12-20), the owner's design: #23, 2024's free casts (Favored
# Enemy's Hunter's Mark, a feat's or species' spell) spent first, then a slot as any prepared spell
# (2014 and an item's spells keep to their uses). Characters are built here: no test character needed.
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
