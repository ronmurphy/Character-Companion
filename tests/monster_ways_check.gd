# What a creature does on its turn besides hitting (SRD 5.1 pages 257 to 259, SRD 5.2 pages 183 and 257): Hide (core/hide.gd
# creature, ui/dm_card.gd hide_it), and a power that comes back on a d6 with nothing to roll or save against (_has_row).
# With tests/duet_monsters_check.gd's table and helpers. Through tests/all.sh (monster_ways): it needs its own settings. -- OUT_DIR
extends "res://tests/duet_monsters_check.gd"

const Hide := preload("res://core/hide.gd")
const Sheet := preload("res://core/engine.gd")
const WAYS := 42

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_who_hides()
	await _hides("2014")
	await _hides("2024")
	await _found()
	await _rows()
	await _used()
	if ran != WAYS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or WAYS is old)" % [ran, WAYS])
		failed += 1
	print("monster_ways: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- hiding ----------

func _who_hides() -> void:
	var names := {}
	for y in ["2014", "2024"]:
		names[y] = []
		for k in _all_of(y):
			if Hide.bonus_of(_all_of(y)[k]) != "":
				names[y].append(k)
		names[y].sort()
	ok("2014: a goblin, a shadow and a spy hide as a bonus action", names["2014"] == ["goblin", "shadow", "spy"], names["2014"])
	ok("2024: the eleven that do", names["2024"] == ["assassin", "goblin-boss", "goblin-minion", "goblin-warrior", "panther", "saber-toothed-tiger", "shadow", "spy", "tiger", "weretiger-hybrid", "weretiger-tiger"], names["2024"])
	ok("the total is in its name, whatever else is on it", [Hide.creature([]), Hide.creature(["Prone", "Hidden 17"]), Hide.creature([{"n": "Hidden 8"}]), Hide.creature(["Exhaustion 3"])] == [0, 17, 8, 0])

func _its_turn(id: String) -> void:
	net.fight.cur = id
	mv._sync_turn()

# Eri's passive Perception on the table's copy of her sheet.
func _eri_pp() -> int:
	return Hide.passive_of(net.sheet_for("dev1"))

func _hidden_as(id: String, n: int) -> void:
	DmCard._hidden_op(net, id, n, true)

func _row_of(id: String, y: String, n: String) -> Dictionary:
	return DmCard.adv_rules(mv, _t(id), Monsters.of(_t(id)), act(y, str(_t(id).art), n))

func _hides(y: String) -> void:
	var g := "goblin" if y == "2014" else "goblin-warrior"
	await _foes_on([tok("g", "Grik", g, 11, 10, {"ed": y, "target": "eri"})], y)
	_its_turn("g")
	var line: Control = DmCard.move_line(mv, _t("g"))
	root.add_child(line)
	ok(y + ": Hide is in its row, a bonus action", line.find_child("Hide", true, false) != null and str(line.find_child("Hide", true, false).tooltip_text).contains("a bonus action (Nimble Escape)"), line.get_children().map(func(c): return str(c.name)))
	line.queue_free()
	# Its own roll, till it hides: the total kept is the one in the history.
	for i in 60:
		DmCard.hide_it(mv, "g")
		if Hide.creature(conds(net, "g")) > 0:
			break
	var n := Hide.creature(conds(net, "g"))
	var l: Dictionary = net.combat_log.filter(func(x): return str(x.get("what", "")) == "Hide")[-1]
	ok(y + ": …its Stealth kept, the DM's alone", n > 0 and int(l.total) == n and l.dm_only == true and Fight._cond_of(Fight.entry(net.fight, "g"), "Hidden %d" % n).get("sec", false) == true, [n, l])
	ok(y + ": …its bonus action, against DC 15 in 2024 only", str(l.cost) == "bonus" and int(l.dc) == (15 if y == "2024" else 1) and (y == "2014" or n >= 15), l)
	ok(y + ": …no line of it for the players", not net.combat_log.any(func(x): return str(x.get("text", "")).contains("Hidden") and x.get("dm_only", false) != true))
	DmCard.hide_it(mv, "g")
	ok(y + ": a tap again: not hidden", Hide.creature(conds(net, "g")) == 0, conds(net, "g"))
	# Unnoticed, noticed.
	var pp := _eri_pp()
	var atk := "Scimitar"
	_hidden_as("g", pp + 1)
	var r := _row_of("g", y, atk)
	ok(y + ": one over Eri's passive Perception: advantage, and why", int(r.mode) == 1 and "Eri doesn't notice it: it's hidden" in r.adv and DmCard.noticed_said(mv, net, _t("g")) == "Nobody notices it", r)
	_hidden_as("g", pp)
	r = _row_of("g", y, atk)
	ok(y + ": equal to it: she notices", int(r.mode) == 0 and str(r.sees).contains("Eri notices it") and DmCard.noticed_said(mv, net, _t("g")) == "Noticed by Eri", r)
	ok(y + ": …the last roll is the one that counts", conds(net, "g") == ["Hidden %d" % pp], conds(net, "g"))
	# The attack ends it, and only the first has it.
	_hidden_as("g", pp + 1)
	var st := DmCard._state(mv, _t("g"))
	st.lines = DmCard._roll(Monsters.of(_t("g")), act(y, g, atk), mv, st, _t("g"))
	ok(y + ": it attacks: with advantage, and not hidden after, hit or miss", int(st.mode) == 1 and conds(net, "g").is_empty() and int(_row_of("g", y, atk).mode) == 0, [st.mode, conds(net, "g")])
	ok(y + ": …she didn't see it coming (Uncanny Dodge)", DmCard.seen_from(mv, _t("g"), "eri").unseen == true)
	DmCard._roll(Monsters.of(_t("g")), act(y, g, atk), mv, st, _t("g"))
	ok(y + ": …the second she does", DmCard.seen_from(mv, _t("g"), "eri").unseen == false)

func _found() -> void:
	# A shot with Eri beside it: she's no "enemy who can see you" while she doesn't notice it.
	await _foes_on([tok("g", "Grik", "goblin", 11, 10, {"ed": "2014", "target": "eri"})])
	_its_turn("g")
	ok("a bow beside Eri: disadvantage", int(_row_of("g", "2014", "Shortbow").mode) == -1)
	_hidden_as("g", _eri_pp() + 1)
	ok("…hidden from her: advantage alone", int(_row_of("g", "2014", "Shortbow").mode) == 1, _row_of("g", "2014", "Shortbow"))
	net.fight_op({"op": "next"})
	ok("it stays hidden as turns go by", Hide.creature(conds(net, "g")) == _eri_pp() + 1, conds(net, "g"))
	ok("no sheet on the DM's device: a passive 10", Hide.passive_of({}) == 10)
	var o: Dictionary = {"ed": "2024", "target": "eri"}
	await _foes_on([tok("o", "Ogre", "ogre", 11, 10, o)], "2024")
	_its_turn("o")
	var line: Control = DmCard.move_line(mv, _t("o"))
	root.add_child(line)
	var hr := line.find_child("Hide", true, false)
	ok("an ogre may hide too, with its action: under More, it's no sneak", hr != null and not hr.is_visible_in_tree() and str(hr.find_children("*", "Label", true, false).map(func(l): return l.text)).contains("its action"), hr)
	line.queue_free()

# ---------- Recharge, with nothing to roll or save against ----------

# Every one of them in both books (2026-12-28). 2024's pit fiend has its spells' box instead, with their d6 (ui/dm_cast.gd).
const PLAIN := {"2014": ["blink-dog Teleport", "clay-golem Haste"],
	"2024": ["blink-dog Teleport", "clay-golem Hasten", "drider Magic of the Spider Queen", "frost-giant War Cry", "ice-devil Ice Wall", "marilith Teleport", "roc Swoop", "vampire-bat Charm", "vampire-mist Charm", "vampire-vampire Charm"]}

func _rows() -> void:
	for y in ["2014", "2024"]:
		var got := []
		var none := []
		var boxed := []
		for k in _all_of(y):
			var m: Dictionary = _all_of(y)[k]
			var rows: Array = DmCard._acts(m).filter(func(a): return DmCard._has_row(a))
			for a in rows:
				if not DmCard._rolls(a):
					got.append("%s %s" % [k, str(a.name).get_slice(" (", 0)])
			for sec in ["actions", "bonus"]:
				for a in (m.get(sec, []) if m.get(sec) is Array else []):
					if str(a.name) == load("res://ui/dm_cast.gd").recharged(m):
						boxed.append("%s %s" % [k, str(a.name).get_slice(" (", 0)])
					elif Monsters.recharge_of(a) > 0 and not rows.any(func(x): return str(x.get("of", x.name)).get_slice(" (", 0) == str(a.name).get_slice(" (", 0)):
						none.append("%s %s" % [k, a.name])
		got.sort()
		ok(y + ": those with nothing to roll have a row", got == PLAIN[y], got)
		ok(y + ": …and nothing that recharges is without one", none.is_empty(), none)
		ok(y + ": …but the pit fiend's spells, in their box", boxed == ([] if y == "2014" else ["pit-fiend Hellfire Spellcasting"]), boxed)

func _said_in(c: Control) -> Array:
	return c.find_children("*", "Label", true, false).map(func(l): return l.text)

func _used() -> void:
	await _foes_on([tok("d", "Rex", "blink-dog", 11, 10, {"ed": "2024", "target": "eri"})], "2024")
	_its_turn("d")
	var row := func(id: String, n: String) -> Control:
		var st := Monsters.of(_t(id))
		var acts := DmCard._acts(st)
		for i in acts.size():
			if str(acts[i].name).begins_with(n):
				var c: Control = DmCard._attack_row(mv, _t(id), st, acts[i], i, DmCard._state(mv, _t(id)))
				root.add_child(c)
				return c
		return null
	var c: Control = row.call("d", "Teleport")
	var said := " | ".join(_said_in(c))
	ok("a blink dog's Teleport: what it does, and Use", said.contains("Teleports up to 40 feet to an unoccupied space it can see") and "Use" in _said_in(c) and not "I rolled" in _said_in(c) and not said.contains("DC"), said)
	_press(c, "Use")
	await _frames()
	c.queue_free()
	var st := DmCard._state(mv, _t("d"))
	ok("…used: spent, its words, aimed at nobody, nothing to send", Fight.entry(net.fight, "d").get("spent", {}) == {"Teleport (bonus action)": 4} and str(st.lines[0][0]) == "Teleport (bonus action)" and str(st.lines[1][0]).begins_with("The dog teleports") and not st.has("send"), [Fight.entry(net.fight, "d"), st.lines])
	c = row.call("d", "Teleport")
	ok("…\"Used · 4–6\" till its d6", "Used · 4–6" in _said_in(c), _said_in(c))
	c.queue_free()
	var back := Fight.turn_start(Fight.entry(net.fight, "d"), func(): return 4)
	ok("…a 4 at its turn's start: back", back == [{"name": "Teleport (bonus action)", "d": 4, "back": true}] and not Fight.entry(net.fight, "d").has("spent"), back)
	await _foes_on([tok("c", "Clay", "clay-golem", 11, 10, {"ed": "2024", "target": "eri"}), tok("v", "Vlad", "vampire-vampire", 12, 10, {"ed": "2024", "target": "eri"})], "2024")
	_its_turn("c")
	c = row.call("c", "Hasten")
	_press(c, "Use")
	await _frames()
	c.queue_free()
	ok("a clay golem's Hasten: its Dash and Disengage taken", int(mv.monster_turn.get("dash", 0)) == 1 and mv.monster_turn.get("disengage", false) == true, mv.monster_turn)
	_its_turn("v")
	c = row.call("v", "Charm")
	said = " | ".join(_said_in(c))
	c.queue_free()
	st = DmCard._state(mv, _t("v"))
	st.lines = DmCard._roll(Monsters.of(_t("v")), act("2024", "vampire-vampire", "Charm"), mv, st, _t("v"))
	ok("a vampire's Charm: short in its row, whole when used, at whom", said.contains("Casts Charm Person") and not said.contains("requiring") and str(st.lines[0][0]) == "Charm → Eri" and str(st.lines[1][0]).contains("spell save DC 17"), [said, st.lines])
