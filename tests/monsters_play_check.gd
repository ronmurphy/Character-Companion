# How the DM's card and the map play a monster's own rules (ui/dm_card.gd, ui/map_view.gd, core/monsters.gd):
# what the SRD read of section 14 found wrong (docs/srd/14-monsters.md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (monsters_play): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const DmCard := preload("res://ui/dm_card.gd")
const MapView := preload("res://ui/map_view.gd")
const ALL_OF_THEM := 96

var net
var mv
var gob := {}
var eri := {}
var pal := {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	await _table()
	await _speeds()
	_flyby()
	_allies()
	_bloodied()
	_grapplers()
	await _saves()
	_legendary()
	_in_play()
	await _golem()
	mv.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("monsters_play: %d failed" % failed)
	quit(1 if failed else 0)

func act(key: String, y: String, n: String) -> Dictionary:
	for sec in ["actions", "legendary", "bonus"]:
		for a in Monsters.stats(key, y).get(sec, []):
			if str(a.name).begins_with(n):
				return a
	return {}

# ---------- the words and the numbers ----------

func _words() -> void:
	var ft := func(k: String, y: String, best := false) -> int: return MapView.speed_feet(str(Monsters.stats(k, y).speed), best)
	ok("an adult red dragon flies 80, both years", ft.call("adult-red-dragon", "2014") == 80 and ft.call("adult-red-dragon", "2024") == 80)
	ok("a stirge 40", ft.call("stirge", "2014") == 40, ft.call("stirge", "2014"))
	ok("a goblin 30, no words 30", ft.call("goblin", "2014") == 30 and MapView.speed_feet("") == 30)
	ok("a crocodile 20 on land, 30 at best", ft.call("crocodile", "2014") == 20 and ft.call("crocodile", "2014", true) == 30)
	ok("a reef shark its 40", ft.call("reef-shark", "2014") == 40)
	ok("half on a save: a breath, both years", DmCard.saves_half(act("adult-red-dragon", "2014", "Fire Breath")) and DmCard.saves_half(act("adult-red-dragon", "2024", "Fire Breath")))
	ok("…not 2014's Wing Attack (\"half its flying speed\")", not DmCard.saves_half(act("adult-red-dragon", "2014", "Wing Attack")))
	ok("…nor Whelm, Constrict, Life Drain", not DmCard.saves_half(act("water-elemental", "2014", "Whelm")) and not DmCard.saves_half(act("couatl", "2024", "Constrict")) and not DmCard.saves_half(act("wight", "2024", "Life Drain")))
	ok("…one with no words: half", DmCard.saves_half({"name": "Blast"}))
	for w in ["DC 15 Dexterity save for half", "half on a save", "or half on a success", "save halves", "halved on a successful save", "or half of that damage"]:
		ok("…a DM's own \"%s\": half" % w, DmCard.saves_half({"name": "Blast", "desc": w}))
	for w in ["it flies up to half its Speed", "then it moves half the dragon's flying speed", "DC 15 or 2d6 fire"]:
		ok("…\"%s\": nothing" % w, not DmCard.saves_half({"name": "Blast", "desc": w}))
	ok("the kraken's own save isn't its target's", DmCard.dc_line(act("kraken", "2014", "Bite")) == "", DmCard.dc_line(act("kraken", "2014", "Bite")))
	ok("a bear hug's escape", DmCard.dc_line({"hit": 5, "desc": "Hit: 9 damage, and the target is grappled (escape DC 14)."}) == "Escape DC 14 (grappled)")
	ok("a giant spider's bite says its save", DmCard.dc_line(act("giant-spider", "2014", "Bite")) == "On a hit: DC 11 CON save, or 2d8 poison damage; half on a success (see the stat block)", DmCard.dc_line(act("giant-spider", "2014", "Bite")))
	ok("a spider's: nothing on a success", DmCard.dc_line(act("spider", "2014", "Bite")) == "On a hit: DC 9 CON save, or 1d4 poison damage (see the stat block)", DmCard.dc_line(act("spider", "2014", "Bite")))
	ok("a wolf's: its effect", DmCard.dc_line(act("wolf", "2014", "Bite")) == "On a hit: DC 11 STR save against its effect (see the stat block)", DmCard.dc_line(act("wolf", "2014", "Bite")))
	ok("a goblin's scimitar: nothing", DmCard.dc_line(act("goblin", "2014", "Scimitar")) == "")
	for n in ["Shortsword", "Light Crossbow"]:
		ok("the assassin's %s: the poison isn't in the hit" % n, act("assassin", "2014", n).dmg.size() == 1 and DmCard.dc_line(act("assassin", "2014", n)).contains("DC 15 CON save, or 7d6 poison"), act("assassin", "2014", n))
	ok("the aboleth's tentacle: 2d6 + 5, no acid", act("aboleth", "2014", "Tentacle").dmg == [{"dice": "2d6+5", "type": "bludgeoning"}], act("aboleth", "2014", "Tentacle").dmg)
	for k in ["deva", "erinyes", "balor"]:
		ok("a %s's weapon hits are magical" % k, DmCard.magic_hits(Monsters.stats(k, "2014")))
	ok("a priest's aren't", not DmCard.magic_hits(Monsters.stats("priest", "2014")) and not DmCard.magic_hits(Monsters.stats("goblin", "2014")))
	var fire: Array = Monsters.after_defences(Monsters.stats("iron-golem", "2014"), 20, "fire")
	ok("fire on an iron golem: none, and nothing of healing where the players read it", fire == [0, "immune to fire"], fire)
	ok("…the DM's words", Monsters.absorbs(Monsters.stats("iron-golem", "2014"), "piercing and fire") == "Fire Absorption: heal it by the fire damage instead")
	ok("…none for poison, nor a goblin", Monsters.absorbs(Monsters.stats("iron-golem", "2014"), "poison") == "" and Monsters.absorbs(Monsters.stats("goblin", "2014"), "fire") == "")

# ---------- at the table ----------

func _table() -> void:
	net = Net.get_net(self)
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("mp.png"))
	gob = {"id": "g1", "name": "Wolf", "art": "wolf", "ed": "2014", "hp": 11, "hp_max": 11, "ac": 13, "target": "eri", "c": 11, "r": 10}
	eri = {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	pal = {"id": "g2", "name": "Grik", "art": "goblin", "ed": "2014", "hp": 7, "hp_max": 7, "c": 9, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("mp.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, eri, pal],
		"npcs": [{"id": "np1", "name": "Tam", "key": "commoner", "ed": "2014", "mood": "friendly"}]}]}
	net.shared_file = "mp.png"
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

func be(art: String, y := "2014") -> Dictionary:
	gob["art"] = art
	gob["ed"] = y
	Monsters.dm_year = y
	return Monsters.of(gob)

func _speeds() -> void:
	be("giant-eagle")
	ok("a giant eagle's turn: 80 ft", mv.squares_left(gob) == 16, mv.squares_left(gob))
	be("crocodile")
	ok("a crocodile's squares: 20 ft", mv.squares_left(gob) == 4 and mv.allowed_squares(gob, true) == 6, [mv.squares_left(gob), mv.allowed_squares(gob, true)])
	gob.merge({"c": 20, "r": 20}, true)
	mv.monster_turn["moved"] = 0
	mv._drop(gob, Vector2i(27, 20))
	ok("…dragged 35 ft: back", int(gob.c) == 20, gob.c)
	mv._drop(gob, Vector2i(26, 20))
	ok("…30 ft, its swimming speed: it stands", int(gob.c) == 26 and mv.squares_left(gob) == 0, [gob.c, mv.squares_left(gob)])
	mv._drop(gob, Vector2i(27, 20))
	ok("…and no farther", int(gob.c) == 26, gob.c)
	be("goblin")
	gob.merge({"c": 20, "r": 20}, true)
	mv.monster_turn["moved"] = 0
	mv._drop(gob, Vector2i(27, 20))
	ok("a goblin's 35 ft: back, as before", int(gob.c) == 20, gob.c)
	gob.merge({"c": 11, "r": 10}, true)
	mv.monster_turn["moved"] = 0

	# Prone: it crawls and stands up on foot, then flies on with what's left.
	for x in [["giant-eagle", 1, 5, 15], ["adult-red-dragon", 4, 20, 12]]:
		be(x[0])
		Fight.set_cond(net.fight, "g1", "Prone", true)
		ok("a Prone %s crawls on foot" % x[0], mv.squares_left(gob) == x[1] and mv.allowed_squares(gob, true) <= 8, [mv.squares_left(gob), mv.allowed_squares(gob, true)])
		ok("…standing costs half its walking speed", mv.stand_feet(gob) == x[2], mv.stand_feet(gob))
		Fight.set_cond(net.fight, "g1", "Prone", false)
		mv.monster_turn["extra"] = mv.stand_squares(gob)
		ok("…up, it has the rest of its flying speed", mv.squares_left(gob) == x[3], mv.squares_left(gob))
		mv.monster_turn.erase("extra")
	ok("\"moves up to half its Speed\": on foot", mv.speed_squares(gob, false, true) == 8 and mv.speed_squares(gob) == 16)

func _flyby() -> void:
	var toks: Array = mv._tokens()
	be("wolf")
	ok("a wolf's turn: Eri's reach is striped", mv.risk_zones(toks, {}).size() == 1, mv.risk_zones(toks, {}).size())
	be("owl")
	ok("an owl's: no stripes", mv.risk_zones(toks, {}).is_empty())
	net.fight.cur = "eri"
	mv._sync_turn()
	ok("…nor asked on a move of its own off its turn", mv._opp_check(gob, Vector2i(11, 10), Vector2i(16, 10), [], true).is_empty())
	be("wolf")
	ok("…a wolf is", not mv._opp_check(gob, Vector2i(11, 10), Vector2i(16, 10), [], true).is_empty())
	net.fight.cur = "g1"
	mv._sync_turn()
	var asked := func() -> bool: return not mv._opp_check(gob, Vector2i(11, 10), Vector2i(16, 10)).is_empty()
	for y in ["2014", "2024"]:
		be("wolf", y)
		ok("%s: a wolf leaving Eri's reach is asked about" % y, asked.call())
		be("owl", y)
		ok("%s: an owl isn't (Flyby)" % y, not asked.call())
		Fight.set_cond(net.fight, "g1", "Prone", true)
		ok("%s: a Prone owl crawls: asked" % y, asked.call())
		Fight.set_cond(net.fight, "g1", "Prone", false)
	be("deer", "2024")
	ok("2024's deer: Agile", not asked.call())

func adv(a: Dictionary) -> Array:
	return DmCard.adv_rules(mv, gob, Monsters.of(gob), a).get("adv", [])

func has_word(l: Array, w: String) -> bool:
	return l.any(func(x): return str(x).contains(w))

func _allies() -> void:
	be("wolf")
	var bite := act("wolf", "2014", "Bite")
	ok("Pack Tactics: a goblin beside Eri", has_word(adv(bite), "Pack Tactics"), adv(bite))
	for c in ["Stunned", "Unconscious", "Incapacitated"]:
		Fight.set_cond(net.fight, "g2", c, true)
		ok("…not a goblin that's %s" % c, not has_word(adv(bite), "Pack Tactics"), adv(bite))
		Fight.set_cond(net.fight, "g2", c, false)
	pal["npc"] = "np1"
	ok("…nor a friendly NPC", not has_word(adv(bite), "Pack Tactics"), adv(bite))
	net.ch.maps[0].npcs[0].mood = "indifferent"
	ok("…nor an indifferent one", not has_word(adv(bite), "Pack Tactics"), adv(bite))
	net.ch.maps[0].npcs[0].mood = "hostile"
	ok("…a hostile one, yes", has_word(adv(bite), "Pack Tactics"), adv(bite))
	# A friendly wolf beside the party: a player is its ally, while they're up.
	pal.erase("npc")
	net.ch.maps[0].npcs[0].mood = "friendly"
	gob.merge({"npc": "np1", "target": "g2"}, true)
	ok("a friendly wolf, Eri beside its goblin: Pack Tactics", has_word(adv(bite), "Pack Tactics"), adv(bite))
	net.sheets["dev1"].state["damage"] = 500
	ok("…not with Eri down", not has_word(adv(bite), "Pack Tactics"), adv(bite))
	net.sheets["dev1"].state.erase("damage")
	gob.erase("npc")
	gob["target"] = "eri"

	# Eri's Spellguard Shield: "spell attacks have disadvantage against you" (2014's blocks say which are).
	var dis := func(k: String, n: String) -> Array:
		be(k)
		return DmCard.adv_rules(mv, gob, Monsters.of(gob), act(k, "2014", n)).get("dis", [])
	net.sheets["dev1"].items.append({"id": "sg", "name": "Spellguard Shield", "equipped": true, "attuned": true, "attunement": true, "quantity": 1})
	ok("a lich's Paralyzing Touch at a Spellguard Shield: disadvantage", has_word(dis.call("lich", "Paralyzing Touch"), "Spellguard Shield"), dis.call("lich", "Paralyzing Touch"))
	ok("…not a wolf's bite", not has_word(dis.call("wolf", "Bite"), "Spellguard Shield"))
	net.sheets["dev1"].items.clear()

func _bloodied() -> void:
	be("giant-boar", "2024")
	var gore := act("giant-boar", "2024", "Gore")
	gob.merge({"hp": 40, "hp_max": 42}, true)
	ok("a giant boar unhurt: no Bloodied Fury", not has_word(adv(gore), "Bloodied"), adv(gore))
	gob["hp"] = 21
	ok("…at half: advantage", has_word(adv(gore), "Bloodied Fury"), adv(gore))
	ok("…not on a ranged attack", not has_word(adv({"name": "Spit", "hit": 5, "desc": "Ranged Attack Roll: +5, range 30/60 ft. Hit: 3 Acid damage."}), "Bloodied"))
	be("berserker", "2024")
	ok("a berserker's Bloodied Frenzy", has_word(adv(act("berserker", "2024", "Greataxe")), "Bloodied Frenzy"))
	var st := be("swarm-of-rats")
	var dice := func() -> String: return str(DmCard.dmg_now(mv, gob, st, act("swarm-of-rats", "2014", "Bites"), {})[0].dice)
	gob.merge({"hp": 13, "hp_max": 24}, true)
	ok("2014's rats: 2d6 while over half", dice.call() == "2d6", dice.call())
	gob["hp"] = 12
	ok("…1d6 at half", dice.call() == "1d6", dice.call())
	gob.merge({"hp": 11, "hp_max": 11}, true)

func _held(by: String) -> void:
	Fight.set_cond(net.fight, "eri", "Grappled", by != "")
	Fight.entry(net.fight, "eri")["src"] = {"Grappled": {"id": by, "gap": 1}} if by != "" else {}

func _grapplers() -> void:
	var st := be("mimic", "2024")
	var bite := act("mimic", "2024", "Bite")
	var dice := func() -> String: return str(DmCard.dmg_now(mv, gob, st, bite, {})[0].dice)
	_held("g1")
	ok("2024's mimic on one it holds: advantage and 2d8", has_word(adv(bite), "holding") and dice.call() == "2d8+3", [adv(bite), dice.call()])
	_held("g2")
	ok("…on one a goblin holds: neither", not has_word(adv(bite), "holding") and dice.call() == "1d8+3", [adv(bite), dice.call()])
	_held("")

func _saves() -> void:
	var st := be("water-elemental")
	var state := DmCard._state(mv, gob)
	state.lines = DmCard._roll(st, act("water-elemental", "2014", "Whelm"), mv, state, gob)
	ok("Whelm: \"Nothing on a save\", and it isn't sent as half", has_word(state.lines.map(func(l): return l[0]), "Nothing on a save") and state.send.half == false, state.lines)
	ok("…its card: Saved: nothing", _card().has("Saved: nothing") and not _card().any(func(l): return l.begins_with("Saved: send")), _card())
	_ask_half(state, false)
	st = be("adult-red-dragon")
	state = DmCard._state(mv, gob)
	state.lines = DmCard._roll(st, act("adult-red-dragon", "2014", "Fire Breath"), mv, state, gob)
	ok("a breath: half", has_word(state.lines.map(func(l): return l[0]), "Half on a save") and state.send.half == true, state.lines)
	ok("…its card: Saved: send half", _card().has("Saved: send %d ›" % (int(state.send.dmg) / 2)), _card())
	_ask_half(state, true)
	await _frames()

# The words on the card's send row.
func _card() -> Array:
	var row: Control = DmCard._send_row(mv, gob, DmCard._state(mv, gob))
	var said := row.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if row != null else []
	if row != null:
		row.free()
	return said

# Asked on the player's phone: what goes with it.
func _ask_half(state: Dictionary, half: bool) -> void:
	net.combat_log = []
	DmCard._ask(mv, gob, state, "dev1")
	var asks: Array = net.combat_log.filter(func(e): return e.get("ask", false) == true)
	ok("…asked on the phone: %s on a success" % ("half" if half else "nothing"), asks.size() == 1 and asks[0].get("half") == half, asks)

func _legendary() -> void:
	var st := be("adult-red-dragon")
	var state := {}
	var words := func() -> String:
		var box: Control = DmCard._legendary(mv, gob, st, state)
		var said := []
		for l in box.find_children("*", "Label", true, false):
			said.append(str(l.text))
		var uses := box.find_children("LegUse*", "", true, false).size()
		box.free()
		return "%d uses · %s" % [uses, " | ".join(said)]
	ok("a dragon on its own turn: no legendary actions", words.call().begins_with("0 uses") and words.call().contains("After another's turn"), words.call())
	net.fight.cur = "eri"
	mv._sync_turn()
	var key := DmCard.counts_key(mv, gob)
	ok("…on Eri's: Use", not words.call().begins_with("0 uses"), words.call())
	Fight.set_cond(net.fight, "g1", "Stunned", true)
	ok("…an open card hears of it", DmCard.counts_key(mv, gob) != key)
	ok("…Stunned: none", words.call().begins_with("0 uses") and words.call().contains("incapacitated"), words.call())
	Fight.set_cond(net.fight, "g1", "Stunned", false)

# The save under a hit, rolled by the app and typed by the DM; typed damage for a save with no half.
func _in_play() -> void:
	var st := be("giant-spider")
	var bite := act("giant-spider", "2014", "Bite")
	var state := DmCard._state(mv, gob)
	var hits := 0
	var said := 0
	var wrong := 0
	for i in 60:
		state.lines = DmCard._roll(st, bite, mv, state, gob)
		var line := has_word(state.lines.map(func(l): return l[0]), "DC 11 CON save")
		if state.get("send", {}).get("miss", true):
			wrong += 1 if line else 0
		else:
			hits += 1
			said += 1 if line else 0
	ok("a spider's hits say their save, its misses don't", hits > 0 and said == hits and wrong == 0, [hits, said, wrong])
	_type(st, bite, state, ["18", "4"])
	ok("…the DM's own dice too", has_word(state.lines.map(func(l): return l[0]), "DC 11 CON save"), state.lines)
	_type(st, bite, state, ["1", "4"])
	ok("…not on their miss", not has_word(state.lines.map(func(l): return l[0]), "DC 11 CON save"), state.lines)
	st = be("adult-red-dragon")
	_type(st, act("adult-red-dragon", "2014", "Wing Attack"), state, ["16"])
	ok("Wing Attack typed: Saved: nothing", _card().has("Saved: nothing"), _card())
	_type(st, act("adult-red-dragon", "2014", "Fire Breath"), state, ["60"])
	ok("a breath typed: Saved: send 30", _card().has("Saved: send 30 ›"), _card())

func _type(st: Dictionary, a: Dictionary, state: Dictionary, nums: Array) -> void:
	var v: Control = DmCard._typed(mv, st, a, state, gob)
	root.add_child(v)
	var boxes := v.find_children("", "LineEdit", true, false)
	for i in nums.size():
		boxes[i].text = nums[i]
	tap(_up(_label("Done ›")))
	v.free()

# Fire on an iron golem: the DM's card says to heal it, the players' History doesn't.
func _golem() -> void:
	be("iron-golem")
	gob.merge({"hp": 100, "hp_max": 210}, true)
	var th := Themes.get_theme("obsidian")
	for x in [["a Fireball it fails its save on", {"save": true, "save_ab": "dex", "dc": 40, "half": true}, 1], ["a Fire Bolt that hits", {"roll": 40}, 15]]:
		net.combat_log = []
		HitCard.player_attack(self, th, {"who": "Eri", "attack": "Fire", "to": "Golem", "to_id": "g1", "dmg": 20, "type": "fire", "spell": true, "magic": true, "ed": "2014", "dev": "dev1"}.merged(x[1]), net, x[2])
		await _frames()
		var box := root.get_node_or_null("HitCards/Box")
		var words := box.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if box != null else []
		ok("%s: the DM's card says to heal it" % x[0], has_word(words, "Fire Absorption: heal it"), words)
		var notes: Array = net.combat_log.map(func(e): return str(e.get("note", "")))
		ok("…History: immune to fire, no more", notes.has("immune to fire") and not has_word(notes, "heal"), notes)
		if box != null:
			for c in box.get_children():
				c.free()
	gob.merge({"hp": 11, "hp_max": 11}, true)
