# What a monster does beyond its attack rolls, on the DM's device: its concentration, more of its traits' advantage,
# its extra dice, its uses a day, Dodge, healing (ui/dm_card.gd, ui/hit_card.gd, core/table_net.gd, core/monsters.gd;
# the leftovers of docs/srd/14-monsters.md, 09-combat.md and 10-spellcasting.md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (monster_magic): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const DmCard := preload("res://ui/dm_card.gd")
const K := preload("res://ui/kit.gd")
const DmDo := preload("res://core/dm_do.gd")
const MapView := preload("res://ui/map_view.gd")
const ALL_OF_THEM := 168

var net
var mv
var gob := {}
var eri := {}
var pal := {}
var keep := []  # spell rows built to look at, freed at the end

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _table()
	await _concentration()
	await _edges()
	await _extra()
	await _uses()
	await _heals()
	for b in keep:
		b.free()
	mv.queue_free()
	await _frames()
	await _player_side()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("monster_magic: %d failed" % failed)
	quit(1 if failed else 0)

func act(key: String, y: String, n: String) -> Dictionary:
	for sec in ["actions", "legendary", "bonus"]:
		for a in Monsters.stats(key, y).get(sec, []):
			if str(a.name).begins_with(n):
				return a
	return {}

func has_word(l: Array, w: String) -> bool:
	return l.any(func(x): return str(x).contains(w))

func words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if n != null else []

func be(art: String, y := "2014", hp := 0) -> Dictionary:
	gob["art"] = art
	gob["ed"] = y
	Monsters.dm_year = y
	var st := Monsters.of(gob)
	gob["hp_max"] = hp if hp > 0 else int(st.hp)
	gob["hp"] = gob.hp_max
	return st

func _table() -> void:
	net = Net.get_net(self)
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("mm.png"))
	gob = {"id": "g1", "name": "Vex", "art": "mage", "ed": "2014", "hp": 40, "hp_max": 40, "ac": 13, "target": "eri", "c": 11, "r": 10}
	eri = {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	pal = {"id": "g2", "name": "Grik", "art": "goblin", "ed": "2014", "hp": 7, "hp_max": 7, "c": 15, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("mm.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, eri, pal], "npcs": []}]}
	net.shared_file = "mm.png"
	net.role = "host"
	net.fight = fight3()
	net.fight.cur = "g1"
	net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}}
	net.combat_log = []
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	mv._sync_turn()

func has_cond(id: String, n: String) -> bool:
	return not Fight._cond_of(Fight.entry(net.fight, id), n).is_empty()

# A player's attack on it, through the DM's card: the card's box.
func hit(n: int) -> Control:
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "attack": "Longsword", "to": "Vex", "to_id": "g1", "dmg": n, "type": "psychic", "spell": true, "ed": "2014", "dev": "dev1", "roll": 40}, net, 15)
	return root.get_node_or_null("HitCards/Box")

func wipe(box: Node) -> void:
	for c in box.get_children() if box != null else []:
		c.free()

func dm_tick() -> void:
	net._mconc_at = -9999
	net._mconc_tick(Time.get_ticks_msec())

# ---------- 1. its concentration ----------

func _concentration() -> void:
	for x in [["mage", "2014", ["Detect Magic", "Fly", "Greater Invisibility", "Suggestion"]], ["mage", "2024", ["Detect Magic", "Fly", "Invisibility"]],
			["deva", "2024", ["Detect Evil and Good"]], ["imp", "2014", ["Invisibility"]], ["harpy", "2024", ["Luring Song"]], ["tarrasque", "2024", []], ["goblin", "2014", []]]:
		var got := Monsters.conc_spells(Monsters.stats(x[0], x[1]), x[1])
		ok("%s %s concentrates on…" % [x[1], x[0]], got == x[2], got)
	var st := be("mage")
	ok("its save: DC 10, or half the damage", Monsters.conc_save(st, 12, 10, "2014").dc == 10 and Monsters.conc_save(st, 50, 10, "2014").dc == 25)
	ok("…2024's no more than 30", Monsters.conc_save(st, 90, 10, "2014").dc == 45 and Monsters.conc_save(st, 90, 10, "2024").dc == 30)
	ok("…meets it: it holds", Monsters.conc_save(st, 4, 10, "2014").up and not Monsters.conc_save(st, 4, 9, "2014").up, Monsters.conc_save(st, 4, 10, "2014"))

	# The DM says on what, on its card; the chip there and in the turn order.
	var rows: Control = DmCard.fight_rows(mv, gob)
	ok("its card, none yet, no turn order to ask in: nothing", rows.find_child("Concentrating", true, false) == null)
	net.conc_put("g1", "Hold Person")
	ok("it concentrates", net.conc_of("g1") == "Hold Person")
	rows.free()
	rows = DmCard.fight_rows(mv, gob)
	ok("…its card says so", has_word(words(rows), "Concentrating: Hold Person"), words(rows))
	rows.free()
	var tu = load("res://ui/turn_ui.gd").new()
	tu.net = net
	tu.t = Themes.get_theme("obsidian")
	ok("…the DM's turn order too", tu._marks(Fight.entry(net.fight, "g1")).any(func(m): return m.key == "concentration" and m.n == "Hold Person"))
	net.dm = "dev1"
	ok("…not a player's", not net.is_dm() and not tu._marks(Fight.entry(net.fight, "g1")).any(func(m): return m.key == "concentration"))
	net.dm = ""
	ok("a condition put on in its turn is its spell's", tu._held_now("eri") == "g1")
	await _pops(tu)
	ok("History: the DM's alone", net.combat_log.any(func(e): return str(e.get("text", "")).contains("concentrating on Hold Person") and e.get("dm_only", false)), net.combat_log)

	# What it holds goes with it, and only that.
	var paralyze := func(): net.fight_op({"op": "cond", "id": "eri", "n": "Paralyzed", "on": true, "by": "m:g1", "spell": "Hold Person"})
	paralyze.call()
	net.fight_op({"op": "cond", "id": "eri", "n": "Poisoned", "on": true})
	net.conc_put("g1", "")
	ok("it stops: Eri isn't Paralyzed", not has_cond("eri", "Paralyzed") and has_cond("eri", "Poisoned"))
	net.conc_put("g1", "Hold Person")
	ok("…on again the same turn (a mistap): she is", has_cond("eri", "Paralyzed"))
	net.conc_put("g1", "Suggestion")
	ok("another spell: the first one's hold ends", not has_cond("eri", "Paralyzed") and net.conc_of("g1") == "Suggestion")
	net.conc_put("g1", "Hold Person")
	paralyze.call()

	# A hit: its save, with its DC, one for the hit; the DM's other call; taken back.
	be("mage", "2014", 200)
	var box: Control = hit(80)
	await _frames()
	ok("80 damage: DC 40, it ends", has_word(words(box), "vs DC 40: it ends") and net.conc_of("g1") == "" and not has_cond("eri", "Paralyzed"), words(box))
	ok("…History for the DM, not the players' line", net.combat_log.any(func(e): return str(e.get("text", "")).contains("vs DC 40") and e.get("dm_only", false)) and not net.combat_log.any(func(e): return str(e.get("k", "")) == "hit" and JSON.stringify(e).contains("oncentration")), net.combat_log)
	tap(_up(_label("It keeps concentrating")))
	await _frames()
	ok("…\"It keeps concentrating\": held again", net.conc_of("g1") == "Hold Person" and has_cond("eri", "Paralyzed") and has_word(words(box), "your call"), words(box))
	tap(_up(_label("It stops concentrating")))
	await _frames()
	ok("…and off", net.conc_of("g1") == "")
	tap(_up(_label("It misses")))
	await _frames()
	ok("…\"It misses\": no save, it goes on", net.conc_of("g1") == "Hold Person" and has_cond("eri", "Paralyzed") and not has_word(words(box), "Concentration on"), words(box))
	wipe(box)
	be("adult-red-dragon")
	box = hit(9)
	await _frames()
	ok("9 damage on a dragon with +13: DC 10, it holds", has_word(words(box), "vs DC 10: it holds") and net.conc_of("g1") == "Hold Person", words(box))
	wipe(box)

	# With no card: the DM's −, a reaction.
	be("mage", "2014", 200)
	DmCard.set_hp(mv, gob, 100)
	ok("the DM's −100: DC 50, it ends", net.conc_of("g1") == "" and net.combat_log.any(func(e): return str(e.get("text", "")).contains("vs DC 50")))
	net.conc_put("g1", "Hold Person")
	net.hurt_token("g1", -20, "Eri's potion")
	ok("a heal asks for nothing", net.conc_of("g1") == "Hold Person")
	net.hurt_token("g1", 90, "Hellish Rebuke", "fire")
	ok("a reaction's damage does", net.conc_of("g1") == "")
	net.conc_put("g1", "Hold Person")

	# Incapacitated, or dropped: it ends, no save.
	paralyze.call()
	Fight.set_cond(net.fight, "g1", "Stunned", true)
	dm_tick()
	ok("Stunned: it ends", net.conc_of("g1") == "" and not has_cond("eri", "Paralyzed"))
	Fight.set_cond(net.fight, "g1", "Stunned", false)
	dm_tick()
	ok("…taken back at once: it goes on", net.conc_of("g1") == "Hold Person" and has_cond("eri", "Paralyzed"))
	gob["hp"] = 0
	dm_tick()
	ok("down: it ends", net.conc_of("g1") == "")
	net.fight.round = 3
	gob["hp"] = 5
	dm_tick()
	ok("…healed a round later: it's over", net.conc_of("g1") == "")
	net.fight.round = 2
	net._mconc_off.clear()

	# A save the DM calls for it: whoever fails is held by it.
	net.conc_put("g1", "Hold Person")
	Fight.set_cond(net.fight, "eri", "Poisoned", false)
	var ids: Array = net.call_save(["dev1"], {"what": "Hold Person", "ab": "WIS", "dc": 14, "cond": "Paralyzed"})
	net.conc_asked(ids, "g1", ["Paralyzed"])
	dm_tick()
	ok("asked: nothing yet", net._mconc_ask.size() == 1)
	net.log_put({"id": ids[0], "k": "hit", "saved": false})
	net._fight_apply_one("dev1", {"op": "sheet_conds", "names": ["Paralyzed"]})
	dm_tick()
	ok("she failed: held by it", str(Fight.entry(net.fight, "eri").get("by_spell", {}).get("Paralyzed", {}).get("dev", "")) == "m:g1" and net._mconc_ask.is_empty(), Fight.entry(net.fight, "eri"))
	net.conc_put("g1", "")
	ok("…and free as it ends", not has_cond("eri", "Paralyzed"))
	ids = net.call_save(["dev1"], {"what": "Hold Person", "ab": "WIS", "dc": 14, "cond": "Paralyzed"})
	net.conc_put("g1", "Suggestion")
	net.conc_asked(ids, "g1", ["Paralyzed"])
	net.log_put({"id": ids[0], "k": "hit", "saved": true})
	dm_tick()
	ok("she saved: nothing to hold", net._mconc_ask.is_empty())
	# An older app's DM device sends no "conc"; a player's can't.
	net._fight_apply_one("dev1", {"op": "conc", "id": "g1", "spell": "Fly"})
	ok("a player can't say it", net.conc_of("g1") == "Suggestion")
	net.conc_put("g1", "")

# The DM's pop-ups: what it concentrates on, whose spell holds a condition, and Call a save's chip.
func _pops(tu) -> void:
	tu.set_character(net.ch, "obsidian")
	tu.active = true
	root.add_child(tu)
	await _frames()
	net.conc_put("g1", "")
	var rows: Control = DmCard.fight_rows(mv, gob)
	ok("its card: Concentrating ›, with a turn order to ask in", rows.find_child("ConcPick", true, false) != null, words(rows))
	rows.free()
	rows = DmCard.fight_rows(mv, pal)
	ok("…a goblin's: no spell, no chip", rows.find_child("ConcPick", true, false) == null)
	rows.free()
	tu.conc_pop("g1")
	ok("its spells to pick", words(tu._pop).has("Suggestion") and words(tu._pop).has("Fly"), words(tu._pop))
	tap(_up(_label("Suggestion")))
	ok("…a tap: it is", net.conc_of("g1") == "Suggestion")
	net.conc_put("g1", "Hold Person")
	tu.cond_pop("eri")
	ok("a condition: ends with Vex's Hold Person", words(tu._pop).has("Vex's Hold Person"), words(tu._pop))
	tap(_up(_label("Paralyzed")))
	var by: Dictionary = Fight.entry(net.fight, "eri").get("by_spell", {})
	ok("…put on, held by it", by.get("Paralyzed", {}) == {"dev": "m:g1", "spell": "Hold Person"}, by)
	tu.cond_pop("eri")
	tap(_up(_label("Prone")))
	ok("…Prone isn't", has_cond("eri", "Prone") and not Fight.entry(net.fight, "eri").by_spell.has("Prone"))
	tu.cond_pop("eri")
	tap(_up(_label("no spell")))
	tap(_up(_label("Blinded")))
	ok("…nor one the DM says no to", has_cond("eri", "Blinded") and not Fight.entry(net.fight, "eri").by_spell.has("Blinded"))
	for n in ["Paralyzed", "Prone", "Blinded"]:
		Fight.set_cond(net.fight, "eri", n, false)
	var sc = load("res://ui/save_call.gd").open(self, Themes.get_theme("obsidian"), net)
	await _frames()
	sc._who = {"dev1": true}
	sc._conds = ["Paralyzed"]
	sc._fill()
	ok("Call a save: held by it, lit in its turn", words(sc).has("Held by Vex's Hold Person") and sc._held_by() == "g1", words(sc))
	sc._send()
	ok("…sent with it", net._mconc_ask.size() == 1, net._mconc_ask)
	net._mconc_ask.clear()
	tu.queue_free()
	await _frames()

# ---------- 2. advantage and disadvantage by itself; 5. Dodge ----------

func why(a: Dictionary, side := "adv") -> Array:
	return DmCard.adv_rules(mv, gob, Monsters.of(gob), a).get(side, [])

func chips(tk: Dictionary) -> Control:
	return DmCard.move_line(mv, tk)

func _edges() -> void:
	net.combat_log = []
	net.fight = fight3()
	net.fight.cur = "g1"
	mv._sync_turn()
	for x in [["hunter-shark", "2014", "Bite"], ["sahuagin", "2014", "Bite"], ["sahuagin-warrior", "2024", "Claw"], ["piranha", "2024", "Bite"]]:
		be(x[0], x[1])
		net.sheets["dev1"].state = {}
		ok("%s %s: a target at full hit points, nothing" % [x[1], x[0]], why(act(x[0], x[1], x[2])).is_empty(), why(act(x[0], x[1], x[2])))
		net.sheets["dev1"].state = {"damage": 3}
		ok("…a hurt one: advantage", has_word(why(act(x[0], x[1], x[2])), "Eri is hurt"), [why(act(x[0], x[1], x[2])), Rules.compute(net.sheets.dev1).hitPoints])
	be("sahuagin")
	eri["c"] = 13
	ok("2014's Blood Frenzy is for melee: not its thrown spear", why(act("sahuagin", "2014", "Spear")).is_empty(), why(act("sahuagin", "2014", "Spear")))
	eri["c"] = 10
	net.sheets["dev1"].state = {}

	# Reckless: its chip, its turn, attacks on it.
	be("goblin")
	ok("a goblin has no Reckless", chips(gob).find_child("Reckless", true, false) == null)
	be("berserker")
	var axe := act("berserker", "2014", "Greataxe")
	ok("a berserker's axe, plain", why(axe).is_empty())
	tap(chips(gob).find_child("Reckless", true, false))
	ok("Reckless: advantage", why(axe) == ["Reckless"], why(axe))
	var on_it := func() -> Dictionary: return load("res://core/attack_mode.gd").mode([], Fight.entry(net.fight, "g1").conds, 1, false, "Vex")
	ok("…and attacks on it", on_it.call().mode == 1 and has_word(on_it.call().adv, "attacks recklessly"), on_it.call())
	Fight.set_cond(net.fight, "g1", "Grappled", true)
	ok("…its chip while it's held too, Dodge isn't", chips(gob).find_child("Reckless", true, false) != null and chips(gob).find_child("Dodge", true, false) == null)
	Fight.set_cond(net.fight, "g1", "Grappled", false)
	net.fight_op({"op": "next"})
	mv._sync_turn()
	ok("…off its turn only theirs", why(axe).is_empty() and on_it.call().mode == 1, why(axe))
	while str(net.fight.cur) != "g1":
		net.fight_op({"op": "next"})
	mv._sync_turn()
	ok("…over as its next turn starts", on_it.call().mode == 0)

	# Dodge.
	tap(chips(gob).find_child("Dodge", true, false))
	ok("Dodge: attacks on it at disadvantage", on_it.call().mode == -1, on_it.call())
	var dex := func() -> Dictionary: return load("res://core/save_edge.gd").at(net, gob, "dex")
	ok("…its DEX saves at advantage", dex.call().mode == 1, dex.call())
	Fight.set_cond(net.fight, "g1", "Grappled", true)
	ok("…not at Speed 0", on_it.call().mode == 0 and dex.call().mode == 0)
	Fight.set_cond(net.fight, "g1", "Grappled", false)
	tap(chips(gob).find_child("Dodge", true, false))
	ok("…a tap takes it back", on_it.call().mode == 0)
	tap(chips(gob).find_child("Dodge", true, false))
	net.fight_op({"op": "next"})
	ok("…it lasts through Eri's turn", on_it.call().mode == -1)
	while str(net.fight.cur) != "g1":
		net.fight_op({"op": "next"})
	mv._sync_turn()
	ok("…to its next", on_it.call().mode == 0)

	# Sunlight: a word, on a map that's bright.
	var box := func() -> Array:
		var b: Control = DmCard._adv_box(mv, gob, Monsters.of(gob), DmCard._acts(Monsters.of(gob)), DmCard._state(mv, gob))
		var w := words(b)
		b.free()
		return w
	for x in [["kobold", "2014", "In sunlight"], ["shadow", "2024", "In sunlight"], ["cloaker", "2024", "In bright light"]]:
		be(x[0], x[1])
		ok("%s %s: a word by the switch" % [x[1], x[0]], has_word(box.call(), x[2]), box.call())
	# …and the number its checks would be in it: 2014's Perception, a shadow's checks and saves, every 2024 check.
	var sun := func(key: String, y: String, what: String) -> String: return DmCard.sun_check(mv, Monsters.stats(key, y), what)
	ok("in sunlight: 2014's kobold sees worse, its Stealth is as it was", sun.call("kobold", "2014", "Perception") == "Sunlight Sensitivity" and sun.call("kobold", "2014", "Stealth") == "" and sun.call("kobold", "2014", "WIS save") == "")
	ok("…a shadow's checks and saves, both years", ["2014", "2024"].all(func(y): return sun.call("shadow", y, "Stealth") != "" and sun.call("shadow", y, "WIS save") != ""))
	ok("…2024's kobold: every check, no save", sun.call("kobold-warrior", "2024", "Stealth") != "" and sun.call("kobold-warrior", "2024", "WIS save") == "" and sun.call("wolf", "2024", "Perception") == "")
	be("kobold")
	var low := 0
	for i in 60:
		DmCard._check_roll(mv, gob, DmCard._state(mv, gob), "Perception", -2)
		var l: Array = DmCard._state(mv, gob).lines.map(func(x): return str(x[0]))
		var got := int(l[1].get_slice("= ", 1))
		var worse := int(l.filter(func(x): return x.begins_with("In sunlight"))[0].get_slice("disadvantage, ", 1))
		low += int(worse < got) if worse <= got else 1000
	ok("…said under the roll, never higher than it, and often lower", low > 5 and low < 60, low)
	DmCard._state(mv, gob).lines = []
	net.ch.maps[0]["light"] = "dark"
	ok("…none on a dark map", not has_word(box.call(), "light") and sun.call("kobold", "2014", "Perception") == "", box.call())
	# 2014's bearded devil: "can't be frightened while it can see an allied creature within 30 feet of it".
	be("bearded-devil")
	var steady := func() -> bool: return "Frightened" in HitCard._immune_to(Monsters.now(net, gob))
	ok("Steadfast: with an ally 20 ft away it can't be frightened", steady.call(), Monsters.now(net, gob).get("cond_immune"))
	pal["hp"] = 0
	ok("…one that's down is no help", not steady.call())
	pal["hp"] = 7
	pal["c"] = 18
	ok("…nor one 35 ft away; Eri beside it isn't its ally", not steady.call())
	pal["c"] = 15
	net.fight_op({"op": "cond", "id": "g1", "n": "Blinded", "on": true})
	ok("…nor while it's Blinded", not steady.call())
	net.fight_op({"op": "cond", "id": "g1", "n": "Blinded", "on": false})
	net.ch.maps[0].erase("light")
	be("wolf")
	ok("…nor a wolf", not has_word(box.call(), "light"), box.call())

	# Aura of Authority, attacks and saves.
	be("hobgoblin-warrior", "2024")
	pal.merge({"art": "hobgoblin-captain", "ed": "2024", "hp": 58, "hp_max": 58, "c": 13}, true)
	var sword := act("hobgoblin-warrior", "2024", "Longsword")
	ok("a captain within 10 ft: advantage", has_word(why(sword), "Aura of Authority (Grik)"), why(sword))
	ok("…saves too", has_word(dex.call().adv, "Aura of Authority"), dex.call())
	pal["c"] = 14
	ok("…not at 15 ft", why(sword).is_empty() and dex.call().adv.is_empty(), why(sword))
	pal["c"] = 13
	Fight.set_cond(net.fight, "g2", "Stunned", true)
	ok("…nor from a Stunned one", why(sword).is_empty())
	Fight.set_cond(net.fight, "g2", "Stunned", false)
	be("hobgoblin-captain", "2024")
	pal["c"] = 30
	ok("…itself too", has_word(why(act("hobgoblin-captain", "2024", "Greatsword")), "Aura of Authority (Vex)"), why(act("hobgoblin-captain", "2024", "Greatsword")))

	# Aversion to Fire, till the end of its next turn; the DM's to know.
	be("flesh-golem", "2014", 93)
	var slam := act("flesh-golem", "2014", "Slam")
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "attack": "Fire Bolt", "to": "Vex", "to_id": "g1", "dmg": 9, "type": "fire", "spell": true, "ed": "2014", "dev": "dev1", "roll": 40}, net, 15)
	await _frames()
	ok("fire on a flesh golem: its attacks at disadvantage", has_word(why(slam, "dis"), "Aversion to Fire"), why(slam, "dis"))
	ok("…its checks too", load("res://core/checks.gd").monster_bad(Fight.entry(net.fight, "g1").conds).size() == 1)
	ok("…said to the DM only", Fight._cond_of(Fight.entry(net.fight, "g1"), "Aversion to Fire").get("sec", false) and not net.combat_log.any(func(e): return str(e.get("text", "")).contains("Aversion") and not e.get("dm_only", false)), net.combat_log)
	tap(_up(_label("It misses")))
	await _frames()
	ok("…\"It misses\": gone", why(slam, "dis").is_empty(), why(slam, "dis"))
	wipe(root.get_node_or_null("HitCards/Box"))
	net.hurt_token("g1", 5, "Hellish Rebuke", "fire")
	net.fight_op({"op": "next"})
	ok("on its own turn: the next one's end is a round away", has_word(why(slam, "dis"), "Aversion"))
	while str(net.fight.cur) != "g1":
		net.fight_op({"op": "next"})
	mv._sync_turn()
	ok("…it counts all that turn", has_word(why(slam, "dis"), "Aversion"))
	net.fight_op({"op": "next"})
	ok("…and no longer", why(slam, "dis").is_empty(), why(slam, "dis"))
	while str(net.fight.cur) != "g1":
		net.fight_op({"op": "next"})
	mv._sync_turn()

	# Blurred Form, for a monster's attack and a player's.
	pal.merge({"art": "steam-mephit", "ed": "2024", "c": 12}, true)
	gob["target"] = "g2"
	be("wolf", "2024")
	ok("a steam mephit is blurred", has_word(why(act("wolf", "2024", "Bite"), "dis"), "is blurred"), why(act("wolf", "2024", "Bite"), "dis"))
	ok("…not Incapacitated", not Monsters.blurred(pal, ["Stunned"]) and Monsters.blurred(pal, ["Prone"]) and not Monsters.blurred(pal.merged({"ed": "2014"}, true), []))
	gob["target"] = "eri"
	pal.merge({"art": "goblin", "ed": "2014", "hp": 7, "hp_max": 7, "c": 15}, true)

# ---------- 3. extra dice once a turn; a single range ----------

# Rolled till it hits (Eri's AC is known): the state after.
func hits(a: Dictionary) -> Dictionary:
	var state := DmCard._state(mv, gob)
	for i in 200:
		var once := str(state.get("once", ""))
		state.lines = DmCard._roll(Monsters.of(gob), a, mv, state, gob)
		DmCard._charge_after(mv, gob, Monsters.of(gob), a, state)
		if not state.get("send", {}).get("miss", true):
			return state
		ok("a miss uses nothing", str(state.get("once", "")) == once) if str(state.get("once", "")) != once else null
	return state

func charge_row(state: Dictionary) -> Control:
	return DmCard._charge_rows(mv, state)

func _extra() -> void:
	mv.card_state.clear()
	be("hobgoblin")
	pal["c"] = 9
	var sword := act("hobgoblin", "2014", "Longsword")
	var state := hits(sword)
	var row := charge_row(state)
	ok("Martial Advantage, an ally beside Eri: its 2d6 in the hit", state.get("charge", {}).get("on", false) and has_word(words(row), "Martial Advantage: Grik is next to Eri") and int(state.send.dmg) == int(state.first_dmg) + int(state.charge.delta), [state.get("charge"), words(row)])
	ok("…slashing, as the sword", str(state.send.type) == "slashing" and state.send.by == {"slashing": int(state.send.dmg)}, state.send)
	row.free()
	state = hits(sword)
	ok("…once a turn", not state.has("charge"), state.get("charge"))
	net.fight.round = 5
	state = hits(sword)
	row = charge_row(state)
	tap(row.find_child("Charge", true, false))
	ok("…the next turn again; × takes it off", not state.charge.on and int(state.send.dmg) == int(state.first_dmg), state.charge)
	row.free()
	state = hits(sword)
	ok("…and it's there for the next hit", state.has("charge") and state.charge.on)
	net.fight.round = 6
	Fight.set_cond(net.fight, "g2", "Stunned", true)
	ok("…not with a Stunned ally", not hits(sword).has("charge"))
	Fight.set_cond(net.fight, "g2", "Stunned", false)
	pal["c"] = 15
	ok("…nor nobody near", not hits(sword).has("charge"))

	be("spy")
	sword = act("spy", "2014", "Shortsword")
	ok("a spy's Sneak Attack: nobody near, no advantage: none", not hits(sword).has("charge"))
	Fight.set_cond(net.fight, "eri", "Restrained", true)
	state = hits(sword)
	ok("…with advantage: 2d6", state.get("charge", {}).get("on", false) and str(state.charge.s.dice) == "2d6" and str(state.charge.auto) == "advantage", state.get("charge"))
	net.fight.round = 7
	Fight.set_cond(net.fight, "eri", "Restrained", false)
	Fight.set_cond(net.fight, "g1", "Poisoned", true)
	pal["c"] = 9
	ok("…not at disadvantage, an ally or no", not hits(sword).has("charge"))
	Fight.set_cond(net.fight, "g1", "Poisoned", false)
	var typed: Control = DmCard._typed(mv, Monsters.of(gob), sword, DmCard._state(mv, gob), gob)
	ok("the DM's own dice: a box for them", has_word(words(typed), "2d6 (Sneak Attack)"), words(typed))
	typed.free()
	pal["c"] = 15

	# A single range.
	be("mage", "2024")
	gob["c"] = 0
	eri["c"] = 25
	var burst := act("mage", "2024", "Arcane Burst")
	ok("a mage's 120 ft, Eri at 125: a word", str(DmCard.adv_rules(mv, gob, Monsters.of(gob), burst).get("past", "")) == "Eri is 125 ft away: past its range of 120 ft", DmCard.adv_rules(mv, gob, Monsters.of(gob), burst))
	var r: Control = DmCard._attack_row(mv, gob, Monsters.of(gob), burst, 0, DmCard._state(mv, gob))
	ok("…on its row", has_word(words(r), "past its range of 120 ft"), words(r))
	r.free()
	eri["c"] = 24
	ok("…none at 120", not DmCard.adv_rules(mv, gob, Monsters.of(gob), burst).has("past"))
	gob["c"] = 11
	eri["c"] = 10
	await _frames()

# ---------- uses a day, and what recharges after a rest ----------

func use_chip(row: Node, n: String) -> Control:
	for c in row.find_children("*", "Control", true, false):
		if str(c.get_meta("use", "")) == n:
			return c
	return null

func left(n: String) -> String:
	var row: Control = DmCard._day_uses(mv, gob, Monsters.of(gob))
	var c := use_chip(row, n) if row != null else null
	var said: String = words(c)[0] if c != null else ""
	if row != null:
		row.free()
	if said == "":  # a spell's row: "1 of 1 left today"
		var m := RegEx.create_from_string("(\\d+) of (\\d+) left today").search(" ".join(words(spell_row(n))))
		said = "%s %s/%s" % [n, m.get_string(1), m.get_string(2)] if m != null else ""
	return said

func use(n: String) -> void:
	var row: Control = DmCard._day_uses(mv, gob, Monsters.of(gob))
	var c := use_chip(row, n) if row != null else null
	if c == null:
		c = spell_row(n).find_child("Cast", true, false)
	tap(c)
	if row != null:
		row.free()

# A spell so many times a day has its row in its own list since 2026-12-28 (ui/dm_cast.gd), under "1/day".
func spell_row(n: String) -> Control:
	var state := DmCard._state(mv, gob)
	for g in load("res://core/monster_cast.gd").of(Monsters.of(gob)):
		if g.spells.any(func(x): return x.use == n):
			state["cast_open"] = g.key
	var b: Control = load("res://ui/dm_cast.gd").box(mv, gob, Monsters.of(gob), state)
	keep.append(b)
	return b.find_children("Spell*", "Control", true, false).filter(func(c): return str(c.get_meta("spell", "")).begins_with(n))[0]

func _uses() -> void:
	var of_ := func(k: String, y: String) -> Array: return Monsters.day_uses(Monsters.stats(k, y)).map(func(x): return "%s %d%s" % [x.name, x.n, " rest" if x.rest else ""])
	ok("a drow's spells a day, 2014", of_.call("drow", "2014") == ["Darkness 1", "Faerie Fire 1"], of_.call("drow", "2014"))
	ok("a mage's, 2024: spells, Misty Step, Protective Magic", of_.call("mage", "2024") == ["Fireball 2", "Invisibility 2", "Cone of Cold 1", "Fly 1", "Misty Step 3", "Protective Magic 3"], of_.call("mage", "2024"))
	ok("a chain devil's chains: after a rest", of_.call("chain-devil", "2014") == ["Animate Chains 1 rest"], of_.call("chain-devil", "2014"))
	ok("a troll's Loathsome Limbs (4/day)", of_.call("troll", "2024") == ["Loathsome Limbs 4"], of_.call("troll", "2024"))
	ok("a dragon's Legendary Resistance isn't one of these, nor its breath", of_.call("adult-red-dragon", "2014") == [], of_.call("adult-red-dragon", "2014"))
	ok("a DM's own \"(Recharges after a Short or Long Rest)\"", Monsters.day_uses({"actions": [{"name": "Roar (Recharges after a Short or Long Rest)"}]}) == [{"name": "Roar", "n": 1, "rest": true}])

	be("deva")
	ok("a deva: 3 of 3 Healing Touches", left("Healing Touch") == "Healing Touch 3/3", left("Healing Touch"))
	var before = gob.get("day")
	use("Healing Touch")
	var once = gob.day
	use("Healing Touch")
	ok("…two used", left("Healing Touch") == "Healing Touch 1/3" and left("Commune") == "Commune 1/1", gob.day)
	ok("…a new dictionary each time (a guest DM sends what differs)", once == {"Healing Touch": 1} and before != once, once)
	use("Healing Touch")
	use("Healing Touch")
	ok("…a tap on a used-up one brings it back", left("Healing Touch") == "Healing Touch 3/3", gob.day)
	use("Commune")
	gob["lr"] = 2
	var row: Control = DmCard._day_uses(mv, gob, Monsters.of(gob))
	tap(row.find_child("DayNew", true, false))
	row.free()
	ok("…New day: all of it, Legendary Resistance too", left("Commune") == "Commune 1/1" and int(gob.lr) == 0, [gob.day, gob.lr])
	row = DmCard._day_uses(mv, gob, Monsters.of(gob))
	ok("…and no New day with nothing used", row.find_child("DayNew", true, false) == null)
	row.free()
	be("couatl")
	DmCard._state(mv, gob)["cast_open"] = "day1"
	row = load("res://ui/dm_cast.gd").box(mv, gob, Monsters.of(gob), DmCard._state(mv, gob))
	ok("…a couatl's ten wrap: no wider than a phone's card", row.get_combined_minimum_size().x <= 300 * K.S, row.get_combined_minimum_size().x / K.S)
	row.free()
	be("goblin")
	ok("a goblin has no such row", DmCard._day_uses(mv, gob, Monsters.of(gob)) == null)
	be("deva")
	var key := DmCard.counts_key(mv, gob)
	use("Commune")
	ok("the card is built again when a second DM uses one", DmCard.counts_key(mv, gob) != key)

	# An attack with dice counts itself (a vrock's Stunning Screech).
	be("vrock", "2024")
	gob["day"] = {}
	var screech := act("vrock", "2024", "Stunning Screech")
	var ar: Control = DmCard._attack_row(mv, gob, Monsters.of(gob), screech, 0, DmCard._state(mv, gob))
	ok("a vrock's screech: 1 of 1 left today, on its row", has_word(words(ar), "1 of 1 left today"), words(ar))
	mv.add_child(ar)
	for l in ar.find_children("*", "Label", true, false):
		if l.text in ["Roll", "Roll anyway"]:
			tap(_up(l))
	await _frames()
	ok("…rolled: used", gob.day == {"Stunning Screech": 1}, gob.day)
	ar.queue_free()

	# The rests: only out of a fight.
	be("chain-devil")
	gob["day"] = {"Animate Chains": 1}
	pal["art"] = "deva"
	pal["day"] = {"Commune": 1}
	pal["lr"] = 1
	net.rest_time(false)
	ok("an hour gone in a fight gives nothing back", gob.day == {"Animate Chains": 1}, gob.day)
	var f: Dictionary = net.fight
	net.fight = {}
	net.rest_time(false)
	ok("a short rest: the chains", gob.get("day", {}) == {} and pal.day == {"Commune": 1}, [gob.get("day"), pal.get("day")])
	net.rest_time(true)
	ok("a long one: the deva's Commune, and Legendary Resistance", pal.get("day", {}) == {} and int(pal.get("lr", 0)) == 0, pal)
	pal["art"] = "goblin"

	# A guest DM's token, as the host takes it.
	net._dm_tokens([{"id": "g1", "day": {"Commune": 1, "Odd": 0, "Many": 99}}], [])
	ok("a guest DM's count, kept in its bounds", gob.get("day") == {"Commune": 1, "Many": 20}, gob.get("day"))
	net._dm_tokens([{"id": "g1", "day": {}}], [])
	ok("…{} clears it", not gob.has("day"), gob.get("day"))
	net._dm_tokens([{"id": "g1", "day": "odd"}], [])
	ok("…anything else is nothing", not gob.has("day"))
	net.fight = f
	await _frames()

# ---------- hit points back: Absorption, and a swarm's none ----------

func golem_hit(x: Dictionary, d := 0) -> Dictionary:
	wipe(root.get_node_or_null("HitCards/Box"))
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "attack": "Fire", "to": "Golem", "to_id": "g1", "dmg": 21, "type": "fire", "spell": true, "magic": true, "ed": "2014", "dev": "dev1"}.merged(x, true), net, d)
	return root.get_node("HitCards/Box").get_child(0).get_meta("s")

func pick(s: Dictionary, k: int) -> void:
	HitCard._dm_apply(self, Themes.get_theme("obsidian"), net, s, root.get_node("HitCards/Box").get_child(0), k)

func _heals() -> void:
	for y in ["2014", "2024"]:
		be("iron-golem", y)
		gob["hp"] = 100
		var s := golem_hit({"roll": 40})
		ok("%s: 21 fire on an iron golem at 100: 121" % y, int(gob.hp) == 121, gob.hp)
		pick(s, 1)
		ok("…called a miss: 100 again", int(gob.hp) == 100, gob.hp)
		pick(s, 0)
		ok("…a hit after all: 121, once", int(gob.hp) == 121, gob.hp)
	gob["hp"] = 100
	var s := golem_hit({"save": true, "save_ab": "dex", "dc": 40, "half": true}, 1)
	ok("a Fireball it fails its save on: 21", int(gob.hp) == 121, gob.hp)
	pick(s, 1)
	ok("…saved: half, 10", int(gob.hp) == 110, gob.hp)
	gob["hp"] = int(gob.hp_max) - 5
	golem_hit({"roll": 40})
	ok("…never above its most", int(gob.hp) == int(gob.hp_max) and has_word(words(root.get_node("HitCards/Box")), "Absorption: it gets 5 HP back"), [gob.hp, words(root.get_node("HitCards/Box"))])
	gob["hp"] = 0
	golem_hit({"roll": 40})
	ok("…a destroyed one gets none", int(gob.hp) == 0, gob.hp)
	gob["hp"] = 100
	golem_hit({"roll": 40, "dmg": 30, "type": "slashing", "parts": [{"n": 10, "type": "fire"}]})
	ok("20 slashing by magic and 10 fire: 90", int(gob.hp) == 90, gob.hp)
	gob["hp"] = 100
	golem_hit({"roll": 40, "type": "cold"})
	ok("…cold only hurts", int(gob.hp) == 79, gob.hp)
	gob["hp"] = 100
	# Hellish Rebuke: the DM's tap on "Failed".
	net.combat_log = []
	HitCard.react(self, Themes.get_theme("obsidian"), {"id": "rb", "who": "Eri", "name": "Hellish Rebuke", "effect": "rebuke", "target": "Golem", "target_id": "g1", "dmg": 20, "type": "fire", "save": "dex", "dc": 40, "dev": "dev1"}, net, 1)
	await _frames()
	for l in root.find_children("*", "Label", true, false):
		if str(l.text).begins_with("Failed:"):
			tap(_up(l))
	ok("a Hellish Rebuke it fails: 120", int(gob.hp) == 120, gob.hp)
	var up_line: Array = net.combat_log.filter(func(e): return str(e.get("text", "")).contains("HP back"))
	ok("…that it heals is the DM's to see, not the players'", up_line.size() == 1 and up_line[0].get("dm_only", false) == true, up_line)
	gob["hp"] = 100
	# The DM's own "damage" step.
	var c := {"net": net, "m": mv, "rec": mv.current()}
	var who := [{"name": "Golem", "player": false, "tk": gob}]
	var r: Dictionary = DmDo._hp(c, {"do": "damage", "n": 12, "type": "fire", "why": ""}, who)
	ok("the DM's 12 fire: 112", int(gob.hp) == 112, [gob.hp, r.said])
	r.undo.call()
	ok("…undone: 100", int(gob.hp) == 100, gob.hp)
	r = DmDo._save(c, {"do": "save", "ab": "dex", "dc": 40, "half": true, "why": "", "dmg": {"n": 12, "type": "fire", "text": "12"}}, who)
	ok("…with a save it fails: 112", int(gob.hp) == 112, [gob.hp, r.said])

	gob["hp"] = 0
	DmDo._hp(c, {"do": "damage", "n": 12, "type": "fire", "why": ""}, who)
	ok("…a destroyed one stays so", int(gob.hp) == 0, gob.hp)

	for y in ["2014", "2024"]:
		be("swarm-of-bats", y)
		gob["hp"] = 5
		net.combat_log = []
		net.send_heal_token("g1", {"from": "Eri", "to": "Bats", "what": "Cure Wounds", "n": 8})
		ok("%s: a swarm isn't healed" % y, int(gob.hp) == 5, gob.hp)
		var line: Dictionary = net.combat_log.filter(func(e): return str(e.get("k", "")) == "heal")[-1]
		ok("…the history says why", str(line.get("no", "")) == "a swarm can't regain hit points", line)
		r = DmDo._hp(c, {"do": "heal", "n": 8, "type": "", "why": ""}, who)
		ok("…nor by the DM's heal step", int(gob.hp) == 5 and str(r.said).contains("can't regain"), r.said)
	net.send_heal_token("g2", {"from": "Eri", "to": "Grik", "what": "Cure Wounds", "n": 8})
	pal["hp"] = 1
	net.send_heal_token("g2", {"from": "Eri", "to": "Grik", "what": "Cure Wounds", "n": 3})
	ok("a goblin is", int(pal.hp) == 4, pal.hp)
	wipe(root.get_node_or_null("HitCards/Box"))
	be("goblin")
	await _frames()

# A player's own roll at a blurred mephit (ui/sheet.gd _target_fx): the player's device, the same map.
func _player_side() -> void:
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], "2024")
	c["maps"] = [{"map": out.path_join("mm.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [{"id": "eri", "name": "Eri", "me": true, "target": "g1", "c": 10, "r": 10}, {"id": "g1", "name": "Puff", "art": "steam-mephit", "ed": "2024", "c": 11, "r": 10}]}]
	net.ch = c
	net.fight = fight3()
	net.fight.cur = "eri"
	net.fight.list[0].dev = Net.device_id()
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var a := atk(c, "Longsword").merged({"opp": true})
	ok("a player's roll at a steam mephit: disadvantage", sh._target_fx(a).get("dis", []) == ["Puff is blurred"], sh._target_fx(a))
	Fight.set_cond(net.fight, "g1", "Incapacitated", true)
	ok("…not while it's Incapacitated", sh._target_fx(a).get("dis", []).is_empty(), sh._target_fx(a))
	sh.queue_free()
	await _frames()

	# A druid as an owl flies out of its reach: Flyby is the shape's own.
	var m = MapView.new().setup(c, Themes.get_theme("obsidian"))
	root.add_child(m)
	await _frames()
	var foe: Dictionary = c.maps[0].tokens[1]
	foe.merge({"art": "goblin", "ed": "2014"}, true)
	Fight.set_cond(net.fight, "g1", "Incapacitated", false)
	var me: Dictionary = c.maps[0].tokens[0]
	var asked := func() -> bool: return not m._opp_check(me, Vector2i(10, 10), Vector2i(4, 10)).is_empty()
	ok("walking off from a goblin: asked", asked.call())
	for y in ["2014", "2024"]:
		c["state"]["shape"] = {"key": "owl", "name": "Owl", "temp": 1, "rules": y}
		ok("%s: not as an owl" % y, not asked.call())
	ok("…no red stripes either", m.risk_zones(m._tokens(), {}).is_empty())
	c.state["conditions"] = [{"name": "Prone"}]
	ok("…but Prone, asked", asked.call())
	c.state["conditions"] = []
	c.state.shape = {"key": "wolf", "name": "Wolf", "temp": 1, "rules": "2014"}
	ok("…and as a wolf", asked.call())
	m._risk_turn = ""
	ok("…with its stripes", not m.risk_zones(m._tokens(), {}).is_empty())
	m.queue_free()
	await _frames()
