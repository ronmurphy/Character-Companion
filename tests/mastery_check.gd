# 2024's Weapon Mastery (core/mastery.gd; SRD 5.2 "Mastery Properties"): who has it and with which
# weapons, what each of the eight does on the DM's device (ui/hit_card.gd _mast_apply), when Sap, Slow
# and Vex end (core/fight.gd mast_put), what a monster's roll and speed make of them (ui/dm_card.gd,
# ui/map_view.gd), and the player's own side: Vex, Graze on a natural 1, Cleave, Nick, the window.
# Through tests/all.sh (mastery): it needs its own settings. -- OUT_DIR
extends SceneTree

const Net := preload("res://core/table_net.gd")
const M := preload("res://core/mastery.gd")
const Fight := preload("res://core/fight.gd")
const Rules := preload("res://core/engine.gd")
const Monsters := preload("res://core/monsters.gd")
const Maker := preload("res://core/maker.gd")
const Themes := preload("res://ui/themes.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const HitCard := preload("res://ui/hit_card.gd")

const CHECKS := 93  # all of them: a crash half way isn't "0 failed"

var failed := 0
var ran := 0
var out := "/tmp"

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

static func weapon(n: String, dice: String, typ: String, props := [], more := {}) -> Dictionary:
	return {"id": "w-" + n.to_lower().replace(" ", "-"), "name": n, "equipped": true, "quantity": 1, "weapon": {"baseType": n, "category": "martial", "attack": "melee",
		"damage": dice, "damageType": typ, "properties": props}.merged(more, true)}

static func hero(cls := "Fighter", lv := 5, items := [], year := "2024", more := {}) -> Dictionary:
	var fe := [{"name": "Weapon Mastery"}] + ([{"name": "Tactical Master"}] if cls == "Fighter" and lv >= 9 else [])
	return {"id": "eri", "identity": {"name": "Eri"}, "meta": {"rules": year, "rulesSet": true}, "classes": [{"name": cls, "level": lv, "hitDie": 10}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 12}}, "hp": {"base": 40}, "state": {}, "features": fe, "items": items, "spells": [], "resources": [],
		"modifiers": [{"type": "proficiency", "subType": "simple-weapons"}, {"type": "proficiency", "subType": "martial-weapons"}]}.merged(more, true)

func atk(ch: Dictionary, n: String) -> Dictionary:
	for a in Rules.compute(ch).attacks:
		if str(a.name) == n:
			return a
	return {}

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_who()
	_ends()
	_ops()
	await _dm()
	await _player()
	await _nick()
	await _window()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		failed += 1
	print("mastery: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- who, with what ----------

func _who() -> void:
	var by := func(c: String, lv: int) -> int: return M.count(hero(c, lv))
	ok("how many kinds, by class and level", [by.call("Fighter", 1), by.call("Fighter", 4), by.call("Fighter", 10), by.call("Fighter", 16)] == [3, 4, 5, 6]
		and [by.call("Barbarian", 1), by.call("Barbarian", 4), by.call("Barbarian", 10)] == [2, 3, 4] and by.call("Rogue", 20) == 2 and by.call("Paladin", 5) == 2 and by.call("Ranger", 5) == 2)
	var two := hero("Fighter", 1)
	two.classes.append({"name": "Rogue", "level": 1})
	ok("two classes: each its own", M.count(two) == 5)
	ok("2014 has none", M.count(hero("Fighter", 5, [], "2014")) == 0 and M.kinds(hero("Fighter", 5, [], "2014")).is_empty())
	ok("nor a wizard", M.count(hero("Wizard", 5, [], "2024", {"features": []})) == 0)
	var kit := [weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"}), weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"]),
		weapon("Longbow", "1d8", "Piercing", ["Ammunition", "Heavy", "Two-Handed"], {"attack": "ranged", "range": 150, "longRange": 600}), weapon("Maul", "2d6", "Bludgeoning", ["Heavy", "Two-Handed"])]
	var f := hero("Fighter", 1, kit)
	ok("nobody picked yet: the first ones they carry, no more than the rules give", M.kinds(f) == ["Longsword", "Greataxe", "Longbow"] and not M.picked(f), M.kinds(f))
	ok("a barbarian's are melee weapons", M.kinds(hero("Barbarian", 1, [kit[2], kit[0], kit[1]])) == ["Longsword", "Greataxe"] and not M.may_pick(hero("Barbarian", 1), "Longbow") and M.may_pick(two, "Longbow"))
	var ls := atk(f, "Longsword")
	ok("a Longsword's line: Sap, with the modifier and DC 8 + 3 + 2", str(ls.get("mastery", "")) == "Sap" and int(ls.mastMod) == 3 and int(ls.mastDc) == 13 and str(ls.notes).contains("Mastery: Sap"), ls)
	ok("a Longbow's: Slow, by Dexterity", atk(f, "Longbow").mastery == "Slow" and int(atk(f, "Longbow").mastMod) == 2)
	ok("the fourth weapon isn't one of the three", not atk(f, "Maul").has("mastery") and atk(f, "Maul").mastTag == {"p": "Topple", "kind": "Maul", "on": false}, atk(f, "Maul"))
	M.set_kinds(f, ["Maul", "Longsword", "Nonsense", "Maul", "Greataxe", "Longbow"])
	ok("the player's own picks count, known weapons, once each, three", M.kinds(f) == ["Maul", "Longsword", "Greataxe"] and atk(f, "Maul").mastery == "Topple" and not atk(f, "Longbow").has("mastery"), M.kinds(f))
	ok("not proficient: no mastery", not atk(hero("Rogue", 1, [kit[1]], "2024", {"modifiers": []}), "Greataxe").has("mastery"))
	ok("Cleave's second hit: without the modifier", str(atk(f, "Greataxe").cleave) == "1d12 Slashing" and str(atk(f, "Greataxe").damage).begins_with("1d12+3"), atk(f, "Greataxe"))
	ok("…a negative one stays in", str(atk(hero("Fighter", 1, [kit[1]], "2024", {"abilities": {"str": {"base": 8}}}), "Greataxe").cleave) == "1d12-1 Slashing", atk(hero("Fighter", 1, [kit[1]], "2024", {"abilities": {"str": {"base": 8}}}), "Greataxe"))
	ok("no swaps before level 9", M.swap_of(f, "Maul") == "")
	var g := hero("Fighter", 9, [kit[1]])
	M.set_swap(g, "Greataxe", "Push")
	ok("Tactical Master: Push instead", atk(g, "Greataxe").mastery == "Push" and not atk(g, "Greataxe").has("cleave"))
	M.set_swap(g, "Greataxe", "Topple")
	ok("…only Push, Sap or Slow: else its own again", atk(g, "Greataxe").mastery == "Cleave")
	M.set_off(f, "Topple", true)
	M.set_off(f, "Sap", true)
	ok("Topple left off: not sent; Sap can't be", M.sent(f, atk(f, "Maul")).is_empty() and M.sent(f, atk(f, "Longsword")) == {"p": "Sap", "mod": 3, "dc": 13})
	ok("Cleave and Nick don't go to the DM", M.sent(f, atk(f, "Greataxe")).is_empty())
	ok("from a message: only what it may be", M.clean({"p": "Vex", "mod": 99, "dc": 500}) == {"p": "Vex", "mod": 10, "dc": 30} and M.clean({"p": "Doom"}).is_empty() and M.clean("x").is_empty())
	var made: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Fighter", "species": "Human", "level": 5})))
	ok("a fighter made here has it on their weapons", Rules.compute(made).attacks.any(func(a): return a.has("mastery")), Rules.compute(made).attacks.map(func(a): return a.name))

# ---------- when they end ----------

func fight3() -> Dictionary:
	var f := Fight.new_fight()
	f.round = 2
	for x in [["eri", "Eri", "dev1"], ["g1", "Goblin", ""], ["holt", "Holt", "dev2"], ["g2", "Grik", ""]]:
		f.list.append({"id": x[0], "name": x[1], "dev": x[2], "art": "goblin" if x[2] == "" else "", "init": 10, "d": 5, "tie": 10, "conds": []})
	f.cur = "eri"
	return f

func _ends() -> void:
	var f := fight3()
	for p in ["Sap", "Slow", "Vex"]:
		Fight.mast_put(f, "g1", {"p": p, "by": "eri", "uid": "h" + p})
	var e := Fight.entry(f, "g1")
	ok("on the creature hit, by name", Fight.mast_by(e, "Sap") == ["Eri"] and Fight.mast_word(e.mast[1]) == "Slowed by Eri")
	Fight.next(f)
	Fight.next(f)
	Fight.next(f)
	ok("still there on Grik's turn", e.get("mast", []).size() == 3 and str(f.cur) == "g2", e)
	Fight.next(f)
	ok("Eri's next turn starts: Sap and Slow end, Vex stays", str(f.cur) == "eri" and Fight.mast_by(e, "Sap").is_empty() and Fight.mast_by(e, "Slow").is_empty() and Fight.mast_by(e, "Vex") == ["Eri"], e)
	Fight.next(f)
	ok("…and Vex at the end of it", not e.has("mast"), e)
	Fight.mast_put(f, "g1", {"p": "Vex", "by": "eri", "uid": "h9"})
	for i in 4:
		Fight.next(f)
	ok("Vex from an opportunity attack: to the end of the coming turn too", str(f.cur) == "g1" and not e.has("mast"), [f.cur, e])
	f.cur = "eri"
	Fight.mast_put(f, "g1", {"p": "Slow", "by": "eri", "uid": "a"})
	Fight.mast_put(f, "g1", {"p": "Slow", "by": "holt", "uid": "b"})
	Fight.mast_put(f, "g1", {"p": "Slow", "by": "holt", "uid": "b"})
	ok("the same hit counts once", e.mast.size() == 2)
	ok("one hit taken back leaves the other", Fight.mast_off(f, "g1", "a") and Fight.mast_by(e, "Slow") == ["Holt"])
	Fight.mast_put(f, "g1", {"p": "Vex", "by": "eri", "uid": "c"})
	Fight.mast_put(f, "g1", {"p": "Vex", "by": "holt", "uid": "d"})
	ok("Eri's roll uses Eri's Vex only", Fight.mast_use(f, "g1", "Vex", "eri") and Fight.mast_by(e, "Vex") == ["Holt"] and not Fight.mast_use(f, "g1", "Vex", "eri"))
	Fight.remove(f, "holt")
	ok("Holt leaves the fight: theirs go", not e.has("mast"), e)
	ok("nothing for one who isn't there, nor an unknown word", not Fight.mast_put(f, "zz", {"p": "Sap", "by": "eri", "uid": "e"}) and not Fight.mast_put(f, "g1", {"p": "Doom", "by": "eri", "uid": "e"}))

func _ops() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.role = "host"
	net.fight = fight3()
	var op := {"op": "mastery", "id": "g1", "p": "Vex", "by": "eri", "uid": "u1", "on": true}
	net._fight_apply("dev1", op)
	ok("a player can't put one on: the DM's device says it hit", not Fight.entry(net.fight, "g1").has("mast"))
	net._fight_apply(net.device_id(), op)
	net._fight_apply("dev2", {"op": "mastery_used", "id": "g1", "p": "Vex", "by": "eri"})
	ok("nor use up another's Vex", Fight.mast_by(Fight.entry(net.fight, "g1"), "Vex") == ["Eri"])
	net._fight_apply("dev1", {"op": "mastery_used", "id": "g1", "p": "Vex", "by": "eri"})
	ok("their own, yes", not Fight.entry(net.fight, "g1").has("mast"))
	net.fight = {}

# ---------- the DM's device ----------

func _dm() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 14}
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, grik, eri]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	net.sheets["dev1"] = hero()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var hit := func(p: String, more := {}) -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": p, "dmg": 5, "type": "slashing", "roll": 18, "nofx": true,
			"mastery": {"p": p, "mod": 3, "dc": 13}}.merged(more, true), net)
		var hb: Node = root.get_node("HitCards/Box")
		return hb.get_child(hb.get_child_count() - 1).get_meta("s")
	var holder := func() -> Node: return root.get_node("HitCards/Box").get_child(-1)
	var e := func() -> Dictionary: return Fight.entry(net.fight, "g1")
	var clear := func():
		for c in root.get_node("HitCards/Box").get_children():
			c.free()
		gob.hp = 30
		gob["target"] = "eri"  # (at 0 HP it aims at nobody)
		gob.c = 11
		gob.r = 10
		e.call().erase("mast")
		e.call().conds = []
	var logged := func(s: Dictionary) -> String: return CombatLog.words(net.log_entry(str(s.log_id)), th)[1]

	# Sap, Slow, Vex: on with the hit, off when the DM says it missed.
	for p in ["Sap", "Slow", "Vex"]:
		var s: Dictionary = hit.call(p)
		ok("%s: on it with the hit, said to everyone" % p, Fight.mast_by(e.call(), p) == ["Eri"] and logged.call(s).contains(p + ": "), [e.call(), logged.call(s)])
		HitCard._dm_apply(self, th, net, s, holder.call(), 1)
		ok("%s: \"It misses\" takes it off again" % p, not e.call().has("mast") and not logged.call(s).contains(p + ": ") and int(gob.hp) == 30, [e.call(), logged.call(s)])
		clear.call()
	hit.call("Vex", {"dmg": 0})
	ok("Vex needs damage dealt", not e.call().has("mast"))
	hit.call("Sap", {"dmg": 0})
	ok("Sap doesn't", Fight.mast_by(e.call(), "Sap") == ["Eri"])
	clear.call()
	hit.call("Sap", {"dmg": 40})
	ok("nothing on one that's down", int(gob.hp) == 0 and not e.call().has("mast"), [gob.hp, e.call()])
	clear.call()

	# Graze.
	var g: Dictionary = hit.call("Graze", {"roll": 9})
	ok("Graze: a miss still deals the modifier", int(gob.hp) == 27 and logged.call(g).begins_with("missed · 3 slashing") and logged.call(g).contains("Graze"), [gob.hp, logged.call(g)])
	HitCard._dm_apply(self, th, net, g, holder.call(), 0)
	ok("…\"It hits\": the whole of it instead", int(gob.hp) == 25 and not logged.call(g).contains("Graze"), [gob.hp, logged.call(g)])
	clear.call()
	g = hit.call("Graze", {"roll": 16, "nat1": true, "dmg": 0})
	ok("a natural 1 grazes too, whatever its total", int(gob.hp) == 27 and logged.call(g).begins_with("missed · 3"), [gob.hp, logged.call(g)])
	HitCard._dm_apply(self, th, net, g, holder.call(), 1)
	ok("…and Undo gives it back", int(gob.hp) == 30)
	clear.call()
	g = hit.call("Graze", {"roll": 9, "mastery": {"p": "Graze", "mod": -1, "dc": 9}})
	ok("a negative modifier: nothing", int(gob.hp) == 30 and logged.call(g) == "missed" or logged.call(g).begins_with("missed · HP"), logged.call(g))
	clear.call()

	# Topple: its save, rolled here; DC 30 always fails, DC 1 never.
	var prone := func() -> bool: return (e.call().conds as Array).any(func(c): return str(c.n) == "Prone")
	var s: Dictionary = hit.call("Topple", {"mastery": {"p": "Topple", "mod": 3, "dc": 30}})
	ok("Topple: a failed CON save, Prone", prone.call() and logged.call(s).contains("Topple: falls prone") and not logged.call(s).contains("DC"), logged.call(s))
	ok("its dice are the DM's to see", net.log_entry(str(s.log_id)).rolls.any(func(r): return str(r).contains("CON save") and str(r).contains("DC 30")), net.log_entry(str(s.log_id)).rolls)
	HitCard._dm_mast(self, th, net, s, holder.call())
	ok("the DM's \"It stays up\"", not prone.call() and logged.call(s).contains("stays up"), logged.call(s))
	HitCard._dm_mast(self, th, net, s, holder.call())
	HitCard._dm_apply(self, th, net, s, holder.call(), 1)
	ok("\"It misses\": not Prone from this", not prone.call())
	clear.call()
	Fight.set_cond(net.fight, "g1", "Prone", true)
	s = hit.call("Topple", {"mastery": {"p": "Topple", "mod": 3, "dc": 30}})
	HitCard._dm_apply(self, th, net, s, holder.call(), 1)
	ok("Prone before the hit: left alone", prone.call())
	clear.call()
	s = hit.call("Topple", {"mastery": {"p": "Topple", "mod": 3, "dc": 1}})
	ok("a save made: it stays up", not prone.call() and logged.call(s).contains("stays up"))
	clear.call()
	gob.art = "ochre-jelly"
	s = hit.call("Topple", {"mastery": {"p": "Topple", "mod": 3, "dc": 30}, "roll": 25})
	ok("one that can't be prone isn't", not prone.call() and str(s.mast_line).contains("can't be knocked prone"), [s.mast_line, Monsters.of(gob).get("cond_immune")])
	gob.art = "goblin"
	clear.call()

	# Push.
	s = hit.call("Push")
	ok("Push: 10 ft straight away", [gob.c, gob.r] == [13, 10] and logged.call(s).contains("Push: 10 ft back"), [gob.c, gob.r, logged.call(s)])
	HitCard._dm_mast(self, th, net, s, holder.call())
	ok("\"Don't push it\": back where it stood", [gob.c, gob.r] == [11, 10], [gob.c, gob.r])
	HitCard._dm_mast(self, th, net, s, holder.call())
	HitCard._dm_apply(self, th, net, s, holder.call(), 1)
	ok("a miss after all: back too", [gob.c, gob.r] == [11, 10], [gob.c, gob.r])
	clear.call()
	gob.r = 11
	s = hit.call("Push")
	ok("from a corner: a diagonal", [gob.c, gob.r] == [13, 13], [gob.c, gob.r])
	clear.call()
	gob.c = 20
	gob.r = 11
	s = hit.call("Push")
	ok("from far off: the nearest straight line, not a diagonal", [gob.c, gob.r] == [22, 11], [gob.c, gob.r])
	clear.call()
	grik.c = 13
	grik.r = 10
	s = hit.call("Push")
	ok("another creature in the way: as far as it goes", [gob.c, gob.r] == [12, 10] and str(s.mast_line).contains("5 ft back, then"), [gob.c, s.mast_line])
	clear.call()
	grik.hp = 0
	s = hit.call("Push")
	ok("…one that's down doesn't stop it", gob.c == 13)
	grik.hp = 30
	grik.c = 11
	grik.r = 14
	clear.call()
	gob["size"] = "Huge"
	s = hit.call("Push")
	ok("a Huge one doesn't move", gob.c == 11 and str(s.mast_line).contains("too big"), [gob.c, s.mast_line])
	gob["size"] = "Large"
	clear.call()
	s = hit.call("Push")
	ok("a Large one does", gob.c == 13)
	gob.erase("size")
	clear.call()

	# What its own turn makes of Sap and Slow.
	var DmCard = load("res://ui/dm_card.gd")
	var stat: Dictionary = Monsters.of(gob)
	var scim: Dictionary = stat.actions.filter(func(x): return x.has("hit"))[0]
	var st := {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1}
	hit.call("Sap")
	var am: Dictionary = DmCard.adv_for(mv, gob, stat, scim, st)
	ok("sapped: its attack has disadvantage, and says why", int(am.mode) == -1 and str(am.rules.dis).contains("sapped by Eri"), am)
	DmCard._roll(stat, scim, mv, st, gob)
	ok("…one roll uses it up", not e.call().has("mast") and int(DmCard.adv_for(mv, gob, stat, scim, st).mode) == 0, e.call())
	# The DM's own dice, typed in: they use up a Sap and a player's Help too.
	hit.call("Sap")
	Fight.help_add(net.fight, "eri", "help", {"by": "g2", "name": "Grik", "for": "g1"})
	var typed: Control = DmCard._typed(mv, stat, scim, st, gob)
	root.add_child(typed)
	typed.find_children("", "LineEdit", true, false)[0].text = "10"
	tap(_up(_label("Done ›")))
	ok("typed dice use up Sap and Help as well", not e.call().has("mast") and not Fight.entry(net.fight, "eri").has("help"), [e.call(), Fight.entry(net.fight, "eri")])
	typed.queue_free()
	var fast: int = mv.speed_squares(gob)
	hit.call("Slow")
	hit.call("Slow")
	ok("slowed: 10 ft less, two hits the same", fast == 6 and mv.speed_squares(gob) == 4, [fast, mv.speed_squares(gob)])
	mv.queue_free()
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	await _frames()

# ---------- the player's device ----------

func sent(net) -> Array:
	var txt := ""
	for b in net._out:
		txt += (b as PackedByteArray).get_string_from_utf8()
	net._out.clear()
	return Array(txt.split("\n", false)).map(func(l): return JSON.parse_string(l))

func attacks_in(l: Array) -> Array:
	return l.filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "attack").map(func(m): return m.m.r)

func table_of(net, me: Dictionary) -> void:
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = me
	net.shared_file = "t.jpg"
	net.turn = {}
	net.combat_log = []
	me["maps"] = [{"map": "user://t.jpg", "table": true, "grid": {"across": 30, "down": 30}, "tokens": [{"id": "eri", "name": "Eri", "me": true, "c": 5, "r": 5, "target": "g1"},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 6, "r": 5, "hp": 7}, {"id": "g2", "name": "Grik", "art": "goblin", "c": 6, "r": 6, "hp": 7},
		{"id": "g3", "name": "Far one", "art": "goblin", "c": 7, "r": 5, "hp": 7}]}]
	var f := fight3()
	f.list[0].dev = net.device_id()
	f.list.append({"id": "g3", "name": "Far one", "dev": "", "init": 1, "d": 1, "tie": 1, "conds": []})
	net.fight = f
	net._out.clear()

func _player() -> void:
	var net = Net.get_net(self)
	var axe := weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])
	var gs := weapon("Greatsword", "2d6", "Slashing", ["Heavy", "Two-Handed"])
	var ss := weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])
	var me := hero("Fighter", 5, [axe, gs, ss])
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	ok("the sheet: a tag for each weapon's mastery", sh.find_children("MastTag", "", true, false).size() >= 3, sh.find_children("MastTag", "", true, false).size())
	# Vex.
	ok("no Vex on it: nothing", not sh._target_fx(atk(me, "Shortsword")).has("vex"))
	Fight.mast_put(net.fight, "g1", {"p": "Vex", "by": "eri", "uid": "v1"})
	var fx: Dictionary = sh._target_fx(atk(me, "Shortsword"))
	ok("Vex: advantage on the next attack on it, with why", str(fx.get("adv", [])).contains("Vex"), fx)
	await sh._hit_roll(5, "Shortsword", atk(me, "Shortsword"))
	ok("…used by that roll, here and for everyone", not sh._target_fx(atk(me, "Shortsword")).has("vex") and sent(net).any(func(m): return m.get("t") == "fight_op" and m.op.op == "mastery_used" and m.op.by == "eri"))
	# What goes with an attack; a natural 1 with a Greatsword.
	var seen := {}
	for i in 600:
		seed(i)
		await sh.rail_attack(atk(me, "Greatsword"))
		for r in attacks_in(sent(net)):
			seen["nat1" if r.get("nat1", false) else "roll"] = r
		if seen.size() == 2:
			break
	ok("an attack takes its mastery along", seen.get("roll", {}).get("mastery") == {"p": "Graze", "mod": 3.0, "dc": 14.0} and int(seen.roll.dmg) > 0, seen.get("roll"))
	ok("a natural 1 with Graze goes to the DM too", seen.has("nat1") and int(seen.nat1.dmg) == 0 and seen.nat1.mastery.p == "Graze", seen.get("nat1"))
	# Cleave: after the DM's device says it hit.
	var said := func(n: String, id: String, miss := false):
		net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % n, "to": "Goblin", "by_dev": net.device_id(), "miss": miss, "down": false, "undone": false, "taken": 0 if miss else 6})
		net.combat_changed.emit()
	var swing := func():
		for i in 40:
			seed(1000 + i)
			await sh.rail_attack(atk(me, "Greataxe"))
			if attacks_in(sent(net)).size():
				return
	await swing.call()
	ok("Cleave waits for the DM's word", not sh._cleave_wait.is_empty())
	said.call("Greataxe", "c1", true)
	await _frames(8)
	ok("a miss: nothing asked", sh._cleave_wait.is_empty() and _label("Cleave · who else?") == null)
	await swing.call()
	said.call("Greataxe", "c2")
	await _frames(8)
	ok("a hit: who else? The one beside it in reach, not the one behind", _label("Cleave · who else?") != null and _label("Grik") != null and _label("Far one") == null)
	seed(3)
	sent(net)
	tap(_up(_label("Grik")))
	await _frames(8)
	var out2 := sent(net)
	var cl := attacks_in(out2)
	for i in 40:  # (a natural 1 sends nothing)
		if cl.size():
			break
		sh._cleaved = ""
		await swing.call()
		said.call("Greataxe", "c3-%d" % i)
		await _frames(8)
		seed(50 + i)
		sent(net)
		tap(_up(_label("Grik")))
		await _frames(8)
		cl = attacks_in(sent(net))
	ok("the second attack: at Grik, no mastery of its own", cl.size() == 1 and str(cl[0].to_id) == "g2" and str(cl[0].attack) == "Greataxe (Cleave)" and not cl[0].has("mastery") and int(cl[0].dmg) <= 24, cl)
	ok("…without the modifier in its damage", cl.size() == 1 and str(cl[0].rolls).contains("1d12") and not str(cl[0].rolls[-1]).contains("+ 3"), cl)
	ok("…and the aim is back on the first", str(net.my_target().id) == "g1")
	await swing.call()
	ok("once a turn", sh._cleave_wait.is_empty())
	sh.queue_free()
	net.lock_off = false
	await _frames()

# ---------- Nick ----------

func _nick() -> void:
	var net = Net.get_net(self)
	var d := weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light"])
	var s := weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])
	var me := hero("Rogue", 5, [s, d])
	table_of(net, me)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	ui.set_character(me, "obsidian")
	await _frames()
	var row := func() -> Dictionary: return ui._bonus_opts().filter(func(x): return str(x.kind) == "offhand")[0]
	ok("before any attack: no Nick yet", not row.call().has("nick"))
	seed(7)
	await sh.rail_attack(atk(me, "Shortsword"))
	var tu: Dictionary = net.my_turn()
	ok("after a Light weapon's attack: the Dagger's is part of the Attack action", int(tu.attacks) == 1 and row.call().get("nick", []).map(func(a): return a.name) == ["Dagger"], [tu, row.call()])
	ui._action_list()
	await _frames()
	ok("…a chip in the Action list", ui.find_child("NickChip", true, false) != null)
	ui._offhand_list(row.call())
	await _frames()
	var c := _label_with("Nick: Dagger")
	ok("…and on its weapon", c != null)
	if c != null:
		tap(_up(c))
	await _frames(8)
	ok("made: the bonus action is still there, and no attack of the Action gone", tu.get("nicked", false) and not tu.bonus and int(tu.attacks) == 1, tu)
	ok("…once a turn", not row.call().has("nick") and str(row.call().note).contains("Nick"), row.call())
	ui.queue_free()
	sh.queue_free()
	await _frames()

# ---------- its window ----------

# On a phone held sideways the window's own buttons are in sight, whatever the list is scrolled to.
func _sideways(card: Control, btn: Control) -> bool:
	var up: Node = btn.get_parent() if btn != null else null
	while up != null and up != card:
		if up is ScrollContainer:
			return false
		up = up.get_parent()
	return up == card and card != null and card.get_global_rect().encloses(btn.get_global_rect()) and root.get_visible_rect().encloses(card.get_global_rect())

func _window() -> void:
	var me := hero("Fighter", 9, [weapon("Longsword", "1d8", "Slashing"), weapon("Maul", "2d6", "Bludgeoning", ["Heavy", "Two-Handed"])])
	var got := []
	var go := func(): got.append(await load("res://ui/mastery.gd").ask(self, Themes.get_theme("obsidian"), me, "Maul"))
	go.call()
	await _frames()
	var w = root.get_node_or_null("MasteryPick")
	ok("the window: what it does, the swaps, leave it off", w != null and _label_with("makes a CON save") != null and w.find_child("Swap_Push", true, false) != null and w.find_child("MayOff", true, false) != null)
	tap(w.find_child("MayOff", true, false))
	await _frames()
	ok("Topple left off", M.is_off(me, "Topple"))
	tap(w.find_child("Swap_Slow", true, false))
	await _frames()
	ok("swapped for Slow", atk(me, "Maul").mastery == "Slow")
	tap(w.find_child("More", true, false))
	await _frames()
	var was := [root.size, root.content_scale_size]
	root.size = Vector2i(915, 412)
	root.content_scale_size = Vector2i(915, 412)
	w._fill()
	await _frames()
	ok("a phone held sideways: Done stays in sight", _sideways(w._card, w.find_child("Done", true, false)), w._card.get_global_rect())
	root.size = was[0]
	root.content_scale_size = was[1]
	for k in ["Rapier", "Whip"]:
		tap(w.find_child("Kind_" + k, true, false))
		await _frames()
	tap(w.find_child("Kind_Club", true, false))
	await _frames()
	ok("four picked at level 9, a fifth refused with why", M.kinds(me) == ["Longsword", "Maul", "Rapier", "Whip"] and _label_with("take one off first") != null, M.kinds(me))
	tap(w.find_child("Kind_Maul", true, false))
	await _frames()
	ok("one taken off", M.kinds(me) == ["Longsword", "Rapier", "Whip"] and not atk(me, "Maul").has("mastery"))
	tap(w.find_child("Done", true, false))
	await _frames()
	ok("Done says it changed", got == [true])

func tap(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _up(c: Node) -> Control:
	while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
		c = c.get_parent()
	return c

func _labels(n: Node) -> Array:
	var l := [n] if n is Label else []
	for c in n.get_children():
		l.append_array(_labels(c))
	return l

func _label(text: String) -> Control:
	for l in _labels(root):
		if str(l.text) == text and l.is_visible_in_tree():
			return l
	return null

func _label_with(text: String) -> Control:
	for l in _labels(root):
		if str(l.text).contains(text) and l.is_visible_in_tree():
			return l
	return null
