# The level 3 spells as the free rules have them (docs/srd/spells-3.md): who's asked for, what's sent to the DM's device,
# what it does there. With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_three): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const InApp := preload("res://core/in_app.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Walls := preload("res://core/walls.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const SLOTS := [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0}, {"level": 5, "max": 9, "used": 0}]
const ALL_OF_THEM := 123

var net
var Sub := GDScript.new()
var picks := []  # what's tapped in each "who?" card of a cast, by token id ("" that's all, "x" closed)
var words_in := ""  # and what those cards said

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
		+ "func _ask_type(what: String, list: Array, last: String, words := {}, q := \"which type?\", note := \"\") -> String:\n\tasked.append([what, list, q])\n\treturn str(answers.get(what, \"\"))\n" \
		+ "var goes := {}\nfunc _veil_ask(_sp: Dictionary, _lv: int) -> Dictionary:\n\treturn goes\n" \
		+ "var blinks := 0\nfunc _roll_text_real(dice: String, title := \"\", a = false) -> Array:\n\treturn await super(dice, title, a) if blinks == 0 else [\"d\", blinks]\n" \
		+ "var dcs := []\nvar total := 1\n" \
		+ "func _d20(kind: String, ab: String, bonus: int, title := \"\", extra := \"\", more := {}) -> Array:\n\tif not more.has(\"dc\"):\n\t\treturn await super(kind, ab, bonus, title, extra, more)\n\tdcs.append([kind, ab, bonus, more.dc])\n\treturn [\"d20\", total, false, []]\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	await _friends()
	await _touch()
	await _saves()
	_data()
	await _turns()
	await _stops()
	await _dispels()
	await _npc()
	await _small()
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
		load("res://tests/srd_area_check.gd")._drawn(root)
		for p in root.get_children():
			if p.get_script() == HealPick and not p.is_queued_for_deletion():
				var l: Array = p._targets.filter(func(x): return str(x.name) in to or (str(x.kind) == "me" and "me" in to))
				p._finish({"to": l} if l.size() else {"cancel": true})
			elif p.get_script() == TargetPick and not p.is_queued_for_deletion() and picks.size():
				words_in += str(p.find_children("*", "Label", true, false).map(func(x): return x.text))
				var id: String = picks.pop_front()
				p._finish({"cancel": true} if id == "x" else {"id": id, "name": {"g1": "Goblin", "g2": "Grik", "g3": "Far one"}.get(id, "")})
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
	await turn_of("eri")
	await turn_of("g2")
	ok("…one it holds already isn't asked again", _hits("Stinking Cloud").size() == 2)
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
	Fight.entry(net.fight, "g2").conds = []
	net.fight.round = 6
	await turn_of("eri")
	await turn_of("g2")
	ok("aimed at one, with no map: its save once", _hits("Web").size() == 1, _hits("Web"))
	net.fight = {}
	net._buzz_turn()
	ok("the fight over: nothing kept", net._zones.is_empty())
	clear()

# ---------- Counterspell, Wind Wall ----------

func _stops() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Counterspell", "Wind Wall"])
		var sh = await sheet(c)
		var dc := int(sh.s.spells[0].computed.dc)
		net.fight.cur = "g2"  # its turn, not yours
		picks = ["x"]
		await cast(sh, "Counterspell")
		ok("%s Counterspell: whose spell? closed: not cast" % y, words_in.contains("casting?") and int(c.spellSlots.standard[2].used) == 0, [words_in, c.spellSlots])
		picks = ["g2"]
		sh.answers = {"Counterspell": "low"}
		var l := attacks_in(await cast(sh, "Counterspell"))
		ok("%s …your own aim stays" % y, str(c.maps[0].tokens[0].target) == "g1" and sh.said.contains("Grik"), sh.said)
		if y == "2024":
			ok("2024: Grik's CON save on the DM's card, its spell wasted on a failure", l.size() == 1 and l[0].to_id == "g2" and l[0].save_ab == "con" and int(l[0].dc) == dc and l[0].fail == "its spell is wasted" and int(l[0].dmg) == 0 and l[0].cond.is_empty(), l)
			ok("…no level asked, no check", sh.asked.is_empty() and sh.dcs.is_empty())
		else:
			ok("2014: no save; up to the slot's level it fails, with no roll", l.is_empty() and sh.asked.size() == 1 and sh.asked[0][1] == ["low", "4", "5", "6", "7", "8", "9"] and sh.dcs.is_empty() and str(net.combat_log).contains("level 3 or lower fails"), [l, sh.asked, net.combat_log])
			sh.answers = {"Counterspell": "6"}
			for won in [true, false]:
				sh.dcs = []
				sh.total = 16 if won else 15
				picks = ["g2"]
				net.reaction_used = false  # (one a round: each of these is in a round of its own)
				await cast(sh, "Counterspell", 5)
				ok("…a level 6 spell, a level 5 slot: a check with the spellcasting ability, DC 16: %d" % sh.total, sh.asked[0][1][1] == "6" and sh.dcs == [["check", "int", int(sh.s.checks.int.total), 16]] and str(net.combat_log[-1]).contains("the spell fails" if won else "goes on"), [sh.asked, sh.dcs, net.combat_log[-1]])
		# Wind Wall: all in it.
		net.fight.cur = "eri"
		picks = ["g2", ""]
		l = attacks_in(await cast(sh, "Wind Wall"))
		ok("%s Wind Wall: a STR save for each in it, the same roll" % y, l.size() == 2 and l.map(func(a): return a.to_id) == ["g1", "g2"] and l[0].save_ab == "str" and l[0].dmg == l[1].dmg and int(l[0].dmg) >= (3 if y == "2014" else 4), l)
		await bye(sh)

# ---------- Dispel Magic ----------

static func haste(lv: int, more := {}) -> Dictionary:
	return {"name": "Haste", "level": lv, "by": "Bad", "from": "x", "key": "h%d" % lv}.merged(more, true)

func _dispels() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Dispel Magic"])
		c.abilities["int"] = {"base": 18}
		var sh = await sheet(c)
		# On yourself: a level 3 one ends, a level 5 one on a check.
		ItemPlay.add_spell(c, haste(3))
		ItemPlay.add_spell(c, {"name": "Bless", "level": 5, "by": "Bad", "from": "x", "key": "b5"})
		sh.total = 14
		await cast(sh, "Dispel Magic", 3, ["me"])
		ok("%s Dispel Magic on you: Haste (level 3) ends; Bless at level 5: a check, DC 15" % y, sh.dcs == [["check", "int", int(sh.s.checks.int.total), 15]] and on_me(c) == ["Bless"] and sh.asked.is_empty(), [sh.dcs, on_me(c), sh.asked])
		sh.total = 15
		await cast(sh, "Dispel Magic", 3, ["me"])
		ok("…made: gone; Haste's lethargy is no spell to end", on_me(c).is_empty() and (ItemPlay.all_on(c).size() == 1), ItemPlay.all_on(c))
		sh.dcs = []
		# On Holt: his device ends them and says what's left.
		net._guest_players = [{"id": "dev2", "name": "Holt"}]
		var l := await cast(sh, "Dispel Magic", 4, ["Holt"])
		var m := relayed(l, "dispel")
		ok("…on another player: sent to their device, the slot's level with it", m.size() == 1 and m[0].to == "dev2" and int(m[0].m.d.lv) == 4 and m[0].m.d.ask == true and sh.asked.is_empty(), l)
		var holt := caster(y, [])
		ItemPlay.add_spell(holt, haste(4))
		ItemPlay.add_spell(holt, {"name": "Bless", "level": 6, "by": "Bad", "from": "x", "key": "b6"})
		net.ch = holt
		sent(net)
		net._dispel_in(m[0].m.d if m.size() else {}, "eridev")
		var back := relayed(sent(net), "dispel_left")
		ok("…there: the level 4 one ends, the level 6 one is told back", on_me(holt) == ["Bless"] and back.size() == 1 and back[0].to == "eridev" and back[0].m.d.left.size() == 1 and int(back[0].m.d.left[0].level) == 6, [on_me(holt), back])
		net.ch = c
		sh.total = 16
		await sh.dispel_left("dev2", back[0].m.d if back.size() else {})
		var again := relayed(sent(net), "dispel")
		ok("…the caster's check, DC 16; made, it ends there", sh.dcs == [["check", "int", int(sh.s.checks.int.total), 16]] and again.size() == 1, [sh.dcs, again])
		net.ch = holt
		net._dispel_in(again[0].m.d if again.size() else {}, "eridev")
		ok("…gone", on_me(holt).is_empty(), on_me(holt))
		net._dispel_in({"lv": 3, "ask": true, "ab": "int"}, "eridev")
		back = relayed(sent(net), "dispel_left")
		net.ch = c
		sh.answers = {"Dispel Magic": "low"}
		sh.asked = []
		await sh.dispel_left("dev2", back[-1].m.d if back.size() else {})
		ok("…none the app knows of (an enemy's Hold Person): the DM's word on its level", sh.asked.size() == 1, [back, sh.asked])
		# On a creature: the DM's device.
		l = await cast(sh, "Dispel Magic", 3, ["Goblin"])
		m = relayed(l, "dispel_tok")
		ok("…on a creature: told to the DM's device, and the level asked for the rest", m.size() == 1 and m[0].to == "dmdev" and m[0].m.d.tok == "g1" and sh.asked.size() == 1, [l, sh.asked])
		await bye(sh)
	# There.
	at_dm([{"id": "g1", "name": "Goblin", "art": "goblin", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 10}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 2, "r": 10}])
	for x in [["Paralyzed", "Hold Person"], ["Restrained", "Reverse Gravity"], ["Prone", ""]]:
		net.fight_op({"op": "cond", "id": "g1", "n": x[0], "on": true}.merged({"by": "dev1", "spell": x[1]} if x[1] != "" else {}))
	net._note_wait = {}
	net._relay_or_wait("dev2", "dev1", {"t": "dispel", "d": {"lv": 3}})
	ok("a phone asleep: the dispel waits for it, as a buff does", net._note_wait.get("dev2", []).size() == 1, net._note_wait)
	net._note_wait = {}
	net._dispel_tok_in({"tok": "g1", "lv": 3, "by": "Eri"})
	ok("on the DM's: Hold Person's Paralyzed ends; Reverse Gravity's (level 7) and Prone stay", str(Fight.entry(net.fight, "g1").conds.map(func(x): return x.n)) == str(["Restrained", "Prone"]), Fight.entry(net.fight, "g1"))
	net.fight = {}
	net._buzz_turn()
	clear()

func on_me(c: Dictionary) -> Array:
	return ItemPlay.all_on(c).filter(func(r): return not r.get("tired", false)).map(func(r): return str(r.name))

func relayed(l: Array, kind: String) -> Array:
	return l.filter(func(m): return m.get("t") == "relay" and m.m.get("t") == kind)

# ---------- Revivify on the DM's NPC ----------

func _npc() -> void:
	var c := caster("2024", ["Revivify"])
	table_of(net, c)
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}]
	c.maps[0].tokens[1].merge({"npc": "Gerta", "hp": 0, "hp_max": 22}, true)
	c.maps[0].tokens[2].merge({"npc": "Hob", "hp": 3, "hp_max": 22}, true)
	c.maps[0].tokens[3].hp = 0
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = Themes.get_theme("obsidian")
	tu.net = net
	tu.ch = c
	root.add_child(tu)
	await process_frame
	ok("Revivify: an NPC at 0 hit points is among the dead; one that's up, or a monster, isn't", tu.dead_players().map(func(e): return str(e.id)) == ["g1"], tu.dead_players())
	tu.revive("Revivify")
	var b: Node = tu.find_child("Revive_g1", true, false)
	sent(net)
	tu._revive_npc(tu.dead_players()[0] if tu.dead_players().size() else {"id": "", "name": "", "hp_max": 0}, "Revivify")
	var l := relayed(sent(net), "heal_tok")
	ok("…its chip; 1 hit point, on the DM's device", b != null and l.size() == 1 and l[0].m.g.tok == "g1" and int(l[0].m.g.n) == 1 and l[0].m.g.what == "Revivify", l)
	tu.queue_free()
	await _frames()

# ---------- Call Lightning, Fly, Daylight, Blink, Spirit Guardians ----------

func _small() -> void:
	ok("2024's Fly: you can hover", str(InApp.buff_of("Fly", "2024").text).contains("hover") and not str(InApp.buff_of("Fly", "2014").text).contains("hover"))
	for y in ["2014", "2024"]:
		var c := caster(y, ["Call Lightning", "Daylight", "Blink", "Spirit Guardians"])
		var sh = await sheet(c)
		sh.answers = {"Call Lightning": ""}
		await cast(sh, "Call Lightning")
		ok("%s Call Lightning: in a storm? closed: not cast" % y, sh.asked.size() == 1 and int(c.spellSlots.standard[2].used) == 0, sh.asked)
		for w in [["no", 3], ["yes", 4]]:
			sh.answers = {"Call Lightning": w[0]}
			await cast(sh, "Call Lightning")
			ok("…%s: %dd10, again too" % w, sh.said.contains("%dd10" % w[1]) and sh._dice_at(sh.s.spells[0], 3) == "%dd10" % w[1] and sh._dice_at(sh.s.spells[0], 5) == "%dd10" % (w[1] + 2), sh.said)
		# Daylight.
		await cast(sh, "Daylight")
		ok("%s Daylight, a map in daylight: nothing asked" % y, sh.asked.is_empty() and not c.maps[0].tokens[0].has("light"), sh.asked)
		c.maps[0]["light"] = "dark"
		sh.answers = {"Daylight": "spot"}
		await cast(sh, "Daylight")
		ok("…a dark one, at a spot with nothing to put it on: the DM's", sh.asked.size() == (1 if y == "2014" else 0) and not c.maps[0].tokens[0].has("light") and sh.said.contains("s to light"), sh.said)
		var had := int(c.spellSlots.standard[2].used)
		sh.goes = {"cancel": true}
		await cast(sh, "Daylight")
		ok("…closed while it's placed: not cast", int(c.spellSlots.standard[2].used) == had)
		sh.goes = {"origin": Vector2(5, 5), "feet": 60, "area": {"shape": "sphere", "size": 60, "at": Vector2(5, 5)}, "mid": Vector2(5, 5)}
		await cast(sh, "Daylight")
		var shines: Array = net.combat_log.filter(func(e): return str(e.get("name", "")) == "Daylight" and e.get("stays") is Dictionary)
		ok("…placed: it lies there an hour, its level with it, and lights the map (core/spell_light.gd)", shines.size() == 1 and int(shines[0].stays.lv) == 3 and shines[0].stays.conc == false and not shines[0].has("veil") and int(c.spellSlots.standard[2].used) == had + 1 \
			and load("res://core/spell_light.gd").lay(net) and Walls.spell_lights.values()[0].lights[0].bright == 12.0, shines)
		net.log_put({"id": shines[0].id, "cleared": true} if shines.size() else {"k": "x"})
		load("res://core/spell_light.gd").lay(net)
		sh.goes = {}
		sh.answers = {"Daylight": "me"}
		await cast(sh, "Daylight")
# (2024: "an object that isn't being worn or carried".)
		if y == "2024":
			ok("…2024's never on something you hold", sh.asked.is_empty() and Walls.token_light(c.maps[0].tokens[0]) != "daylight", c.maps[0].tokens[0])
		else:
			ok("…on something you hold: your token's light, 60 ft and 60 more, and in the Light button's list", Walls.token_light(c.maps[0].tokens[0]) == "daylight" and Walls.LIGHTS.daylight == [60, 120] and Walls.gear_lights(c).any(func(g): return g.k == "daylight"), c.maps[0].tokens[0])
		# Blink: on the Status card, a roll as your turn ends, back as the next starts.
		await cast(sh, "Blink")
		ok("%s Blink is on you" % y, on_me(c) == ["Blink"] and sh.asked.is_empty() and sh.aims.is_empty(), [on_me(c), sh.aims])
		net._grow_key = ""
		net._buzz_turn()
		ok("…no roll while it's your turn", not str(net.combat_log).contains("Eri's Blink:"))
		net.fight.cur = "g1"
		net._buzz_turn()
		await _frames(12)
		var line: Array = net.combat_log.filter(func(e): return str(e.get("text", "")).contains("Eri's Blink: "))
		var n := int(str(line[0].text).get_slice("Blink: ", 1)) if line.size() else 0
		ok("…it ends: a roll, gone on %s" % ("11 or higher" if y == "2014" else "4 to 6"), line.size() == 1 and str(line[0].text).contains("Ethereal") == (n >= (11 if y == "2014" else 4)) and n >= 1 and n <= (20 if y == "2014" else 6), net.combat_log)
		var gone := []
		for k in ([10, 11] if y == "2014" else [3, 4]):
			sh.blinks = k
			await sh.blink_roll()
			gone.append(ItemPlay.records(c)[0].get("gone"))
		ok("…%s" % ("10 stays, 11 goes" if y == "2014" else "3 stays, 4 goes"), gone == [false, true], gone)
		net.fight.round += 1
		net.fight.cur = "eri"
		net._buzz_turn()
		ok("…back as the next one starts", str(net.combat_log).contains("Eri is back from the Ethereal Plane") and not ItemPlay.records(c)[0].has("gone"), net.combat_log)
		# Spirit Guardians, on the caster's device.
		var said := []
		Play.concentrate(c, "Spirit Guardians", "", 3)
		net._aura_at = -1000
		net.status = "At the table"
		net._aura_tick()
		net.status = ""
		c.maps[0].tokens[3].c = 9  # the far one: 20 ft away
		for id in ["g1", "holt", "g3", "holt"]:
			net.fight.cur = id
			net.alert = {}
			net._buzz_turn()
			said.append(str(net.alert.get("text", "")))
		ok("%s Spirit Guardians: a creature that %s its turn within 15 ft, and no other" % [y, "starts" if y == "2014" else "ends"], said.map(func(x): return x.contains("Spirit Guardians")) == [y == "2014", y == "2024", false, false] and str(said).contains("Goblin %s its turn in your Spirit Guardians: roll its damage." % ("starts" if y == "2014" else "ends")), said)
		await bye(sh)
	# On the DM's map: half its speed.
	at_dm([{"id": "g1", "name": "Goblin", "art": "goblin", "speed": "30 ft.", "hp": 30, "c": 5, "r": 10}, {"id": "g2", "name": "Grik", "art": "goblin", "hp": 30, "c": 6, "r": 10}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 2, "r": 10}])
	net.combat_log.append({"k": "fx", "fx": "aura", "dev": "dev1", "auras": [{"kind": "spirits", "name": "Spirit Guardians", "feet": 15, "dt": "radiant"}]})
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	ok("Spirit Guardians, the DM's map: half its speed within 15 ft, all of it at 20", mv.slowed_ft(net.ch.maps[0].tokens[0], 30) == 15 and mv.slowed_ft(net.ch.maps[0].tokens[1], 30) == 0, [mv.slowed_ft(net.ch.maps[0].tokens[0], 30), net.spirits_on(net.ch.maps[0].tokens[0])])
	mv.queue_free()
	net.fight = {}
	net._buzz_turn()
