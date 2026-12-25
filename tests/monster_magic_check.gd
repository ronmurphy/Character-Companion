# What a monster does beyond its attack rolls, on the DM's device: its concentration, more of its traits' advantage,
# its extra dice, its uses a day, Dodge, healing (ui/dm_card.gd, ui/hit_card.gd, core/table_net.gd, core/monsters.gd;
# the leftovers of docs/srd/14-monsters.md, 09-combat.md and 10-spellcasting.md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (monster_magic): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const DmCard := preload("res://ui/dm_card.gd")
const MapView := preload("res://ui/map_view.gd")
const ALL_OF_THEM := 48

var net
var mv
var gob := {}
var eri := {}
var pal := {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _table()
	await _concentration()
	mv.queue_free()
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
	ok("…not a player's", net.is_dm() or not tu._marks(Fight.entry(net.fight, "g1")).any(func(m): return m.key == "concentration"))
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
