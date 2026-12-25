# The level 3 spells as the free rules have them (docs/srd/spells-3.md): who's asked for, what's sent to the DM's device,
# what it does there. With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_three): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const InApp := preload("res://core/in_app.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const SLOTS := [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0}, {"level": 5, "max": 9, "used": 0}]
const ALL_OF_THEM := 53

var net
var Sub := GDScript.new()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	# A sheet that notes who it asks for and what it says, and answers the app's question card.
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nvar said := \"\"\nvar asked := []\nvar answers := {}\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \" → Goblin\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _ask_type(what: String, list: Array, last: String, words := {}, q := \"which type?\", note := \"\") -> String:\n\tasked.append([what, list, q])\n\treturn str(answers.get(what, \"\"))\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	await _friends()
	await _touch()
	await _saves()
	_data()
	await _turns()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("spells_three: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- a caster in a fight, on their turn ----------

static func spells(names: Array, y: String) -> Array:
	return names.map(func(n): return SrdSpells.find(n, y).duplicate(true).merged({"source": "Wizard", "ability": "int", "prepared": true, "alwaysPrepared": false, "usesSlot": int(SrdSpells.find(n, y).level) > 0, "uses": null}, true))

static func caster(y: String, names: Array, more := {}) -> Dictionary:
	return hero("Wizard", 9, [], y, {"abilities": {"str": {"base": 8}, "dex": {"base": 12}, "con": {"base": 12}, "int": {"base": 18}, "wis": {"base": 10}, "cha": {"base": 10}},
		"spells": spells(names, y), "spellSlots": {"standard": SLOTS.duplicate(true)}}.merged(more, true))

func sheet(c: Dictionary):
	table_of(net, c)
	net.lock_off = true
	var sh = Sub.new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

# Cast it: "Who is it for?" is answered with to (rows of HealTo.targets, by name). What went out: messages to the table.
func cast(sh, n: String, lv := 3, to := []) -> Array:
	sh.aims.clear()
	sh.asked.clear()
	sh.said = ""
	net.turn = {}
	sent(net)
	sh._cast(sh.ch.spells.find_custom(func(x): return str(x.name) == n), lv)
	for k in 30:
		await process_frame
		for p in root.get_children():
			if p.get_script() == HealPick and not p.is_queued_for_deletion():
				var l: Array = p._targets.filter(func(x): return str(x.name) in to or (str(x.kind) == "me" and "me" in to))
				p._finish({"to": l} if l.size() else {"cancel": true})
	return sent(net)

func bye(sh) -> void:
	sh.queue_free()
	await _frames()

# ---------- spells on friends: who it's for, and nobody to attack ----------

func _friends() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Haste", "Beacon of Hope", "Bless", "Enlarge/Reduce", "Protection from Evil and Good", "Magic Circle", "Gaseous Form"])
		var sh = await sheet(c)
		sh.answers = {"Enlarge/Reduce": "Enlarge"}
		for n in ["Haste", "Beacon of Hope", "Bless", "Enlarge/Reduce", "Protection from Evil and Good", "Magic Circle", "Gaseous Form"]:
			await cast(sh, n, 3, ["me"])
			ok("%s %s: nobody to attack asked for" % [y, n], sh.aims.is_empty() and not sh.said.contains("Goblin") and sh.said.contains(n), [sh.aims, sh.said])
		var fx := Play.d20_effects(c, "save", "dex")
		ok("%s Gaseous Form is on the sheet: DEX saves with advantage, %s" % [y, "nonmagical damage halved" if y == "2014" else "no Prone, and bludgeoning halved"], str(fx.adv).contains("Gaseous Form")
			and str(Rules.compute(c).defenses.resistances).to_lower().contains("nonmagical" if y == "2014" else "bludgeoning") and (y == "2014" or str(Rules.compute(c).defenses.immunities).to_lower().contains("prone")), [fx, Rules.compute(c).defenses])
		ok("…no save of its own, on an older sheet either", Rules.compute(c.merged({"spells": [c.spells[6].merged({"save": "con"}, true)]}, true)).spells[0].save == null)
		await bye(sh)
	ok("a higher slot: one more in 2024 only", int(InApp.buff_of("Gaseous Form", "2024").get("up", 0)) == 1 and not InApp.buff_of("Gaseous Form", "2014").has("up"))

# ---------- Vampiric Touch, Bestow Curse ----------

func _touch() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Vampiric Touch", "Bestow Curse"])
		c.state["damage"] = 30
		var sh = await sheet(c)
		var hit := {}
		var said := func(id: String, more: Dictionary):
			net._log_merge({"id": id, "k": "hit", "from": "Vampiric Touch (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false}.merged(more, true))
			net.combat_changed.emit()
		var swing := func(again: bool) -> Dictionary:
			for i in 40:  # (a natural 1 sends nothing)
				seed(i)
				var first := []
				if again:
					net.turn = {}
					sent(net)
					sh.roll_later(0)
					await _frames(12)
				else:
					first = await cast(sh, "Vampiric Touch")
				for m in attacks_in(sent(net) if again else first):
					if not m.get("nat1", false):
						return m
			return {}
		for again in [false, true]:
			c.state["damage"] = 30
			hit = await swing.call(again)
			ok("%s Vampiric Touch%s: aimed in your reach" % [y, " again" if again else ""], sh.aims.size() > 0 and sh.aims[-1] == ["Vampiric Touch", 5], sh.aims)
			ok("…nobody healed before the DM's word", int(c.state.damage) == 30)
			said.call("%s-%s" % [y, again], {"taken": int(hit.get("dmg", 0)) / 2})
			await _frames(8)
			ok("…half of what it took, after its resistance", int(c.state.damage) == 30 - int(hit.get("dmg", 0)) / 2 / 2 and int(hit.get("dmg", 0)) >= 4, [c.state.damage, hit.get("dmg")])
			hit = await swing.call(again)
			var was := int(c.state.damage)
			said.call("%s-%s-m" % [y, again], {"taken": 0, "miss": true})
			await _frames(8)
			ok("…a miss heals nothing", int(c.state.damage) == was)
		hit = await swing.call(false)
		c.state["damage"] = 30
		said.call(y + "-down", {"taken": int(hit.get("dmg", 0)), "down": true})
		await _frames(8)
		ok("%s …and one it drops heals too" % y, int(c.state.damage) == 30 - int(hit.get("dmg", 0)) / 2, c.state.damage)
		# The curse.
		sh.answers = {"Bestow Curse": "1d8 more from your hits"}
		var l := attacks_in(await cast(sh, "Bestow Curse"))
		ok("%s Bestow Curse: which one is asked, its WIS save goes to the DM" % y, sh.aims == [["Bestow Curse", 5]] and l.size() == 1 and l[0].save_ab == "wis" and l[0].fail == "1d8 more from your hits" and int(l[0].dmg) == 0 and str(sh.asked).contains("which curse?"), [sh.aims, l, sh.asked])
		ok("…%s" % ("a Dodge, in 2024" if y == "2024" else "an action lost, in 2014"), str(sh.asked).contains("Dodge") == (y == "2024"), sh.asked)
		ok("…its extra 1d8 asks for none", not sh._spell_saves(sh.s.spells[1]))
		await bye(sh)

# ---------- saves against an area ----------

func _saves() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Hypnotic Pattern", "Stinking Cloud", "Plant Growth"])
		var sh = await sheet(c)
		var l := attacks_in(await cast(sh, "Hypnotic Pattern"))
		ok("%s Hypnotic Pattern: damage ends it" % y, l.size() == 1 and l[0].get("cond_wake", false) == true, l)
		l = attacks_in(await cast(sh, "Stinking Cloud"))
		ok("%s Stinking Cloud: a CON save as its turn starts, %s" % [y, "its action lost on a failure" if y == "2014" else "Poisoned on a failure"], l.size() == 1 and l[0].save_ab == "con" and l[0].get("at_turn", false) == true
			and (str(l[0].get("fail", "")).contains("action") and l[0].get("cond", []).is_empty() if y == "2014" else l[0].cond == ["Poisoned"]), l)
		# Plant Growth: "1 action or 8 hours": the action.
		Play.concentrate(c, "Detect Magic", "", 1)
		await cast(sh, "Plant Growth")
		ok("%s Plant Growth: your action, and what you concentrate on stays" % y, str(net.turn.get("did", [])).contains("Plant Growth") and net.turn.get("action", false) and Play.concentration(c) == "Detect Magic", [net.turn, Play.concentration(c)])
		ok("…an action for the one-spell rules and the turn lock too", str(Fight.spell_info(c.spells[2]).ct) == "action" and sh._cast_kind(c.spells[2]) == "cast")
		await bye(sh)

func _data() -> void:
	ok("2014 Water Walk: its piece of cork", str(SrdSpells.find("Water Walk", "2014").components).contains("a piece of cork"))

# ---------- on the DM's device ----------

func at_dm(tokens: Array) -> void:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": tokens}]}
	net.shared_file = "m.png"
	net.role = "host"
	net.combat_log = []
	net.fight = fight3()
	net._buzz_turn()

func turn_of(id: String) -> void:
	net.fight.cur = id
	net._buzz_turn()
	await _frames(3)

func _hits(spell: String) -> Array:
	return net.combat_log.filter(func(e): return e is Dictionary and str(e.get("k", "")) == "hit" and str(e.get("from", "")).begins_with(spell))

func clear() -> void:
	if root.has_node("HitCards/Box"):
		for c in root.get_node("HitCards/Box").get_children():
			c.free()

func _turns() -> void:
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 10}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 20}
	at_dm([gob, grik, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 2, "r": 10}])
	Fight.entry(net.fight, "eri")["conc"] = "Stinking Cloud"
	net.combat_log.append({"k": "area", "id": "a1", "name": "Stinking Cloud", "dev": "dev1", "shape": "sphere", "feet": 20, "c": 11.0, "r": 10.0})
	var r := {"who": "Eri", "dev": "dev1", "attack": "Stinking Cloud", "to": "Goblin", "to_id": "g1", "dmg": 0, "type": "", "save": true, "save_ab": "con", "dc": 30, "half": false, "cond": ["Poisoned"], "cond_left": 1,
		"conc": true, "at_turn": true, "ed": "2024", "magic": true}
	net._attack_ui(r.duplicate(true))
	await _frames()
	ok("a creature in the cloud: no save at the cast", _hits("Stinking Cloud").is_empty() and not Play.CONDITIONS.is_empty() and Fight.entry(net.fight, "g1").conds.is_empty(), net.combat_log)
	await turn_of("g1")
	ok("…as its turn starts: Poisoned on a failure", _hits("Stinking Cloud").size() == 1 and str(Fight.entry(net.fight, "g1").conds).contains("Poisoned"), [net.combat_log, Fight.entry(net.fight, "g1")])
	await turn_of("g2")
	ok("…one that isn't in it: not asked", _hits("Stinking Cloud").size() == 1)
	Fight.entry(net.fight, "g1").conds = []
	grik.r = 11
	gob.c = 25
	net.fight.round = 3
	await turn_of("g1")
	ok("…the next round, out of it by then: not asked", _hits("Stinking Cloud").size() == 1)
	await turn_of("g2")
	ok("…and one that came in is", _hits("Stinking Cloud").size() == 2 and str(_hits("Stinking Cloud")[-1].to) == "Grik", _hits("Stinking Cloud"))
	Fight.entry(net.fight, "g2").conds = []
	Fight.entry(net.fight, "eri").erase("conc")
	net.fight.round = 4
	await turn_of("eri")
	await turn_of("g2")
	ok("…the caster's concentration gone: no more", _hits("Stinking Cloud").size() == 2 and net._zones.is_empty())
	# Web holds the one it caught: not asked again. Aimed, with no area on the map: once.
	net._attack_ui(r.merged({"attack": "Web", "cond": ["Restrained"], "to": "Grik", "to_id": "g2", "conc": false}, true))
	await _frames()
	net.fight.round = 5
	await turn_of("eri")
	await turn_of("g2")
	net.fight.round = 6
	await turn_of("eri")
	await turn_of("g2")
	ok("aimed at one, with no map: its save once", _hits("Web").size() == 1, _hits("Web"))
	net.fight = {}
	net._buzz_turn()
	ok("the fight over: nothing kept", net._zones.is_empty())
	clear()
