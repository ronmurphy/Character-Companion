# Fighting in the dark (core/sight.gd; SRD 5.1 pages 65 and 94, 5.2 pages 11 and 14): who sees whom in the map's light
# gives an attack advantage or disadvantage, on a player's sheet, on the DM's card and for the DM's test party. With
# tests/channel_check.gd's table and helpers. Through tests/all.sh (dark_fight): it needs its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Sight := preload("res://core/sight.gd")
const Walls := preload("res://core/walls.gd")
const Hide := preload("res://core/hide.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const DmCard := preload("res://ui/dm_card.gd")
const ALL := 52

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_eyes()
	_light()
	_mode()
	await _player_rolls()
	await _dm_rolls()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("dark_fight: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the eyes ----------

func _eyes() -> void:
	var of := func(k: String, y := "2014") -> Dictionary: return Sight.of_block(Monsters.stats(k, y))
	ok("a goblin's darkvision: 60 ft; a bandit has none", of.call("goblin") == {"dark": 60, "only": 0} and of.call("bandit") == {"dark": 0, "only": 0}, [of.call("goblin"), of.call("bandit")])
	ok("a grimlock: by blindsight, and blind past it", of.call("grimlock") == {"dark": 30, "only": 30, "blindsight": 30}, of.call("grimlock"))
	ok("no stat block: not known, so it sees", Sight.of_block({}) == {} and Sight.unseen({}, Walls.DARK, 5) == "")
	ok("in the dark: seen within its reach, not past it", Sight.unseen({"dark": 60, "only": 0}, Walls.DARK, 60) == "" and Sight.unseen({"dark": 60, "only": 0}, Walls.DARK, 65) == "dark")
	ok("dim or bright: seen", Sight.unseen({"dark": 0, "only": 0}, Walls.DIM, 5) == "" and Sight.unseen({"dark": 0, "only": 0}, Walls.BRIGHT, 200) == "")
	ok("blind past its blindsight, in any light", Sight.unseen({"dark": 30, "only": 30}, Walls.BRIGHT, 35) == "far" and Sight.unseen({"dark": 30, "only": 30}, Walls.DARK, 30) == "")
	var c := hero()
	ok("a player's, from the sheet", Sight.of_sheet(c, Rules.compute(c)) == {"dark": 0, "only": 0} and Sight.of_sheet({}, {}) == {})
	var d := _seer(c, 60)
	ok("…with darkvision", Sight.of_sheet(d, Rules.compute(d)).dark == 60, Sight.of_sheet(d, Rules.compute(d)))
	d.features = d.features + [{"name": "Devil's Sight"}]
	ok("…with Devil's Sight, 120 ft", Sight.of_sheet(d, Rules.compute(d)).dark == 120)

static func _seer(c: Dictionary, ft: int) -> Dictionary:
	var d := c.duplicate(true)
	d.modifiers = d.modifiers + [{"type": "sense", "subType": "darkvision", "value": ft}]
	return d

# ---------- the light ----------

func _light() -> void:
	var a := {"id": "a", "c": 5, "r": 5}
	var b := {"id": "b", "c": 15, "r": 5}
	var rec := {"map": "x", "light": "dark", "grid": {"across": 30, "down": 30}}
	ok("a dark place, no light: dark", Sight.light_at(rec, [a, b], a) == Walls.DARK)
	ok("by day: bright, in the dim: dim", Sight.light_at(rec.merged({"light": "day"}, true), [a, b], a) == Walls.BRIGHT and Sight.light_at(rec.merged({"light": "dim"}, true), [a, b], a) == Walls.DIM)
	a["light"] = "torch"
	ok("a torch in hand: bright there, dark 50 ft off", Sight.light_at(rec, [a, b], a) == Walls.BRIGHT and Sight.light_at(rec, [a, b], b) == Walls.DARK)
	b.c = 11
	ok("…dim 30 ft off", Sight.light_at(rec, [a, b], b) == Walls.DIM)
	var shut := rec.merged({"walls": [{"k": "wall", "a": [8, 0], "b": [8, 30]}]})
	ok("…and a wall stops it", Sight.light_at(shut, [a, b], b) == Walls.DARK, Sight.light_at(shut, [a, b], b))
	b.erase("light")
	a.erase("light")
	b["light"] = "torch"
	b["hide"] = true
	ok("a torch on a monster the DM hides lights the DM's map only", Sight.light_at(rec, [a, b], b, true) == Walls.BRIGHT and Sight.light_at(rec, [a, b], b) == Walls.DARK)

# ---------- the roll ----------

func _mode() -> void:
	var m := func(att: Array, tgt: Array, ex: Dictionary) -> Dictionary: return AttackMode.mode(att, tgt, 1, false, "Eri", ex)
	ok("it can't see the target: disadvantage", int(m.call([], [], {"no_see": "it can't see Eri in the dark"}).mode) == -1)
	ok("the target can't see it: advantage", int(m.call([], [], {"not_seen": "Eri can't see it in the dark"}).mode) == 1)
	ok("neither sees the other: they cancel", int(m.call([], [], {"no_see": "x", "not_seen": "y"}).mode) == 0)
	ok("Dodge does nothing against one it can't see", int(m.call([], ["Dodging"], {}).mode) == -1 and m.call([], ["Dodging"], {"not_seen": "y"}).dis.is_empty())
	ok("said once: Blinded, or Invisible, is why already", m.call(["Blinded"], [], {"no_see": "x"}).dis.size() == 1 and m.call([], ["Invisible"], {"no_see": "x"}).dis.size() == 1
		and m.call(["Invisible"], [], {"not_seen": "y"}).adv.size() == 1 and m.call([], ["Blinded"], {"not_seen": "y"}).adv.size() == 1)

# ---------- a player's roll ----------

func _player_rolls() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var bow := weapon("Shortbow", "1d6", "Piercing", ["Ammunition", "Two-Handed"], {"attack": "ranged", "range": 80, "longRange": 320})
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing"), bow], "2024")
	table_of(net, me)
	net.map_in = true
	var rec: Dictionary = me.maps[0]
	var eri: Dictionary = rec.tokens[0]
	var gob: Dictionary = rec.tokens[1]
	rec.tokens = [eri, gob]
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var fx := func(n := "Longsword") -> Dictionary: return sh._target_fx(atk(me, n))
	ok("by daylight: nothing", fx.call().is_empty(), fx.call())
	rec["light"] = "dim"
	ok("in dim light: nothing", fx.call().is_empty(), fx.call())
	rec["light"] = "dark"
	ok("a human in the dark: disadvantage on the goblin beside them, and why", fx.call().get("dis", []) == ["you can't see Goblin in the dark"] and fx.call().adv.is_empty(), fx.call())
	Fight.mast_put(net.fight, "g1", {"p": "Lit", "by": "eri", "uid": "l", "till": "end", "spell": "Starry Wisp"})
	ok("…not with a Starry Wisp on it: it glows", fx.call().get("dis", []).is_empty(), fx.call())
	Fight.mast_use(net.fight, "g1", "Lit")
	gob.art = "bandit"
	ok("…a bandit can't see either: both", fx.call().dis.size() == 1 and fx.call().adv == ["Goblin can't see you in the dark"], fx.call())
	eri["light"] = "torch"
	ok("a torch in hand: they see each other", fx.call().is_empty(), fx.call())
	eri.erase("light")
	gob["light"] = "torch"
	gob.c = 20
	ok("a bandit with a torch 75 ft off, Eri in the dark: advantage", fx.call("Shortbow").get("adv", []) == ["Goblin can't see you in the dark"] and fx.call("Shortbow").dis.is_empty(), fx.call("Shortbow"))
	gob.erase("light")
	gob.c = 6
	gob.art = "made-up-thing"
	ok("a creature with no stat block here: no advantage given away", fx.call().get("adv", []).is_empty() and fx.call().dis.size() == 1, fx.call())
	gob.art = "goblin"
	me.modifiers = _seer(me, 60).modifiers
	sh._changed()
	await _frames()
	ok("with darkvision: nothing", fx.call().is_empty(), fx.call())
	gob.c = 19
	ok("…65 ft off and more, neither sees", fx.call("Shortbow").get("dis", []) == ["you can't see Goblin in the dark"] and fx.call("Shortbow").get("adv", []) == ["Goblin can't see you in the dark"], fx.call("Shortbow"))
	me.modifiers = hero().modifiers
	sh._changed()
	await _frames()
	gob.c = 6
	gob.art = "bandit"
	var near := func() -> bool: return str(fx.call("Shortbow").get("dis", [])).contains("within 5 ft of you")
	ok("a bow beside a bandit that can't see you: not for that", not near.call(), fx.call("Shortbow"))
	gob.art = "goblin"
	ok("…beside a goblin, which can: yes", near.call(), fx.call("Shortbow"))
	Play.set_condition(me, "Blinded", true)
	ok("Blinded already: the dark isn't said too", not str(fx.call().get("dis", [])).contains("dark"), fx.call())
	Play.set_condition(me, "Blinded", false)
	rec["light"] = "day"
	Fight.set_cond(net.fight, "g1", "Dodging", true)
	ok("a dodging goblin: disadvantage", str(fx.call().get("dis", [])).contains("dodging"), fx.call())
	Play.set_condition(me, "Invisible", true)
	ok("…not when you're invisible: it can't see you", not str(fx.call().get("dis", [])).contains("dodging"), fx.call())
	Play.set_condition(me, "Invisible", false)
	Fight.set_cond(net.fight, "g1", "Dodging", false)
	gob.art = "grimlock"
	gob.c = 15
	ok("a grimlock 50 ft off by day: blind past 30 ft", fx.call("Shortbow").get("adv", []) == ["Goblin can't see you from that far"], fx.call("Shortbow"))
	gob.art = "bandit"
	gob.c = 6
	rec["light"] = "dark"
	net.house = {"dark": "off"}
	ok("the DM's switch off: nothing", fx.call().is_empty(), fx.call())
	net.house = {}
	ok("…and on again", fx.call().get("dis", []).size() == 1)
	me.meta.rules = "2014"
	me.features = me.features + [{"name": "Feral Senses"}]
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	ok("2014's Feral Senses: no disadvantage from the dark, nor on an invisible one", fx.call().get("dis", []).is_empty(), fx.call())
	me.features.pop_back()
	ok("…without it, there is", str(fx.call().get("dis", [])).contains("invisible"), fx.call())
	Fight.set_cond(net.fight, "g1", "Invisible", false)
	net.map_in = false
	ok("the table's map not here: nothing's worked out from the last one", not str(fx.call()).contains("dark"), fx.call())
	net.map_in = true
	sh.queue_free()
	await _frames()

# ---------- the DM's card ----------

func _dm_rolls() -> void:
	var net = Net.get_net(self)
	var gob := tok("g", "Goblin", "goblin", 11, 10, {"target": "eri"})
	_dm_table(net, [gob])
	net.away["dev1"] = {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}  # she's at the table (her torch counts)
	var me := hero("Fighter", 5, [], "2014")
	net.sheets["dev1"] = me
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames(8)
	gob = mv._tokens()[0]
	var eri: Dictionary = mv._tokens()[-1]
	var rec: Dictionary = mv.current()
	var r := func() -> Dictionary: return DmCard.adv_rules(mv, gob, Monsters.of(gob), Monsters.of(gob).actions[0])
	ok("by daylight: an ordinary roll", int(r.call().mode) == 0 and r.call().adv.is_empty(), r.call())
	rec["light"] = "dark"
	ok("a goblin on a human in the dark: advantage, and why", int(r.call().mode) == 1 and r.call().adv == ["Eri can't see it in the dark"], r.call())
	gob.art = "bandit"
	ok("a bandit: neither sees, they cancel", int(r.call().mode) == 0 and r.call().dis == ["it can't see Eri in the dark"] and r.call().adv.size() == 1, r.call())
	eri["light"] = "torch"
	ok("a torch in Eri's hand: an ordinary roll", int(r.call().mode) == 0 and r.call().adv.is_empty() and r.call().dis.is_empty(), r.call())
	gob.c = 20
	ok("…50 ft off, it walks up first: looked at then", r.call().adv.is_empty() and r.call().dis.is_empty(), r.call())
	gob.art = "goblin"
	var shot := func() -> Dictionary: return DmCard.adv_rules(mv, gob, Monsters.of(gob), Monsters.of(gob).actions[1])
	ok("…its bow from there, out of the light: Eri doesn't see it", shot.call().adv == ["Eri can't see it in the dark"] and not str(shot.call().dis).contains("dark"), shot.call())
	gob.art = "bandit"
	eri.erase("light")
	gob.c = 11
	net.sheets["dev1"] = _seer(me, 60)
	ok("Eri with darkvision, on a bandit's attack: disadvantage", int(r.call().mode) == -1 and r.call().adv.is_empty(), r.call())
	net.sheets.erase("dev1")
	ok("no sheet of theirs here: nothing's said of what they see", r.call().adv.is_empty(), r.call())
	net.sheets["dev1"] = me
	net.house = {"dark": "off"}
	ok("the switch off: an ordinary roll", int(r.call().mode) == 0 and r.call().dis.is_empty(), r.call())
	net.house = {}
	# A player who isn't here tonight: their torch burns on nobody's map (the host alone still has their token).
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	gob.art = "goblin"
	var toks: Array = mv._tokens() + [{"id": "holt", "name": "Holt", "owner": "dev9", "c": int(eri.c) + 1, "r": int(eri.r), "light": "torch"}]
	ok("Holt isn't here: his torch lights nothing", Sight.light_at(rec, toks, eri, true) == Walls.DARK, Sight.light_at(rec, toks, eri, true))
	net.away["dev9"] = {"char": "Holt", "name": "", "until": Time.get_ticks_msec() + 600000}
	ok("…only his phone is asleep: it does", Sight.light_at(rec, toks, eri, true) == Walls.BRIGHT, Sight.light_at(rec, toks, eri, true))
	net.away.erase("dev9")
	mv.queue_free()
	await _frames()
