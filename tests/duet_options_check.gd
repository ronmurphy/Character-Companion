# The rules mistakes another reviewer read in the code (2026-12-26): the class options and weapons among them. Ray of Frost
# beside the Slow mastery, a 2024 Land druid's free circle spell, the off hand with Shillelagh and Martial Arts, a
# Champion's walk off their turn, a Hunter's options after a rest, Divine Sense and CHA, a Fighter's gear, Divine Smite on
# a thrown weapon, a beast's second kind of damage.
# With tests/class_leftovers_check.gd's helpers. Through tests/all.sh (duet_options): its own settings. -- OUT_DIR
extends "res://tests/class_leftovers_check.gd"

const ItemPlay := preload("res://core/item_play.gd")
const LevelUp := preload("res://core/level_up.gd")
const EVERY := 56

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	await _slowed()
	_off_hand()
	await _beast()
	_sense_and_kit()
	await _thrown_smite()
	await _walks_off_turn()
	_hunter_rules()
	await _hunter_asks()
	_circle_rules()
	await _circle_sheet()
	if ran != EVERY:
		print("FAIL %d checks ran, not %d: one crashed on the way (or EVERY is old)" % [ran, EVERY])
		failed += 1
	print("duet_options: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- 18: what slows a creature ----------

func _slowed() -> void:
	var net = Net.get_net(self)
	table_of(net, hero())
	net.role = "host"
	net._dm = ""
	net.sheets["dev1"] = hero()
	var rec: Dictionary = net.ch.maps[0]
	rec.map = out.path_join("m.png")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(rec.map)
	rec.tokens[0].merge({"owner": "dev1", "me": false}, true)
	net.shared_file = "m.png"
	var me := {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.ch = me
	net.fight.list[0].dev = "dev1"
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var gob: Dictionary = me.maps[0].tokens[1]
	var f: Dictionary = net.fight
	var id := str(gob.id)
	Fight.mast_put(f, id, {"p": "Slow", "by": "eri", "uid": "a"})
	Fight.mast_put(f, id, {"p": "Slow", "by": "eri", "uid": "b"})
	ok("Slow, two hits: 10 ft, never more", mv.slowed_ft(gob) == 10, mv.slowed_ft(gob))
	Fight.mast_put(f, id, {"p": "Slow", "by": "eri", "uid": "c", "till": "start", "spell": "Ray of Frost"})
	ok("Ray of Frost beside it: 20", mv.slowed_ft(gob) == 20, mv.slowed_ft(gob))
	Fight.mast_put(f, id, {"p": "Slow", "by": "eri", "uid": "d", "till": "start", "spell": "Ray of Frost"})
	ok("…a second Ray of Frost adds nothing: the same spell", mv.slowed_ft(gob) == 20, mv.slowed_ft(gob))
	Fight.entry(f, id).erase("mast")
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": "dev1", "to_id": id, "attack": "Frost's Chill", "dmg": 1, "type": "cold", "nofx": true, "mastery": {"p": "Slow"}}, net)
	Fight.mast_put(f, id, {"p": "Slow", "by": "eri", "uid": "a"})
	ok("a goliath's Frost's Chill, sent as a Slow, adds to the mastery's too", mv.slowed_ft(gob) == 20 and Fight.entry(f, id).mast.any(func(m): return Fight.mast_word(m) == "Frost's Chill by Eri"), Fight.entry(f, id))
	if root.has_node("HitCards"):
		root.get_node("HitCards").queue_free()
	await _bye(mv)

# ---------- 22 and 27: the off hand's die ----------

func _off_hand() -> void:
	var club := func(id: String, n := 1) -> Dictionary: return weapon("Club", "1d4", "Bludgeoning", ["Light"], {"category": "simple"}).merged({"id": id, "quantity": n}, true)
	for y in ["2014", "2024"]:
		var c := hero("Druid", 5, [club.call("c1"), club.call("c2")], y, {"abilities": {"str": {"base": 10}, "dex": {"base": 10}, "wis": {"base": 16}}, "spells": [{"name": "Shillelagh", "level": 0, "source": "Druid"}]})
		ItemPlay.add_spell(c, {"name": "Shillelagh", "from": ""})
		var clubs: Array = Rules.compute(c).attacks.filter(func(a): return a.name == "Club")
		ok(y + ": Shillelagh's club in the off hand: its own die", str(clubs[0].offhand) == ("1d8 Bludgeoning" if y == "2014" else "1d10 Bludgeoning"), clubs[0].offhand)
		ok("…the other club: a d4", str(clubs[1].offhand) == "1d4 Bludgeoning", clubs[1].offhand)
		c.items = [club.call("c1", 2)]
		ok("…two in one row: the other hand's is the plain one", str(atk(c, "Club").offhand) == "1d4 Bludgeoning" and str(atk(c, "Club").damage).begins_with("1d8" if y == "2014" else "1d10"), atk(c, "Club"))
		var dag := weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light", "Thrown"], {"category": "simple", "range": {"normal": 20, "long": 60}})
		var monk := hero("Monk", 5, [dag], y, {"abilities": {"str": {"base": 10}, "dex": {"base": 16}}})
		ok("…a monk's dagger: the Martial Arts die, no modifier", str(atk(monk, "Dagger").offhand) == ("1d6 Piercing" if y == "2014" else "1d8 Piercing"), atk(monk, "Dagger"))
		var rogue := hero("Rogue", 5, [dag], y)
		ok("…a rogue's: its own d4", str(atk(rogue, "Dagger").offhand) == "1d4 Piercing", atk(rogue, "Dagger").offhand)

# ---------- 29: a beast's second kind of damage ----------

func _beast() -> void:
	var net = Net.get_net(self)
	var c := hero("Druid", 5, [], "2024", {"state": {"shape": {"key": "giant-spider", "name": "Giant Spider", "rules": "2024"}}})
	var bite := atk(c, "Bite")
	ok("a Giant Spider's Bite: its poison with it", str(bite.damage) == "1d8+3 Piercing" and bite.get("riders") == [{"name": "Bite", "dice": "2d6", "type": "poison"}], bite)
	var wolf := hero("Druid", 5, [], "2024", {"state": {"shape": {"key": "wolf", "name": "Wolf", "rules": "2024"}}})
	ok("…a Wolf's has none", not atk(wolf, "Bite").has("riders"), atk(wolf, "Bite"))
	var sh = await _sheet(net, c)
	var rr: Dictionary = await sh._rider_roll(bite, false)
	ok("…rolled with the hit, and told to the DM as poison", int(rr.add) >= 2 and rr.parts == [{"n": int(rr.add), "type": "poison"}] and str(rr.lines).contains("Bite: 2d6"), rr)
	rr = await sh._rider_roll(bite, true)
	ok("…doubled on a critical hit", str(rr.lines).contains("4d6"), rr)
	await _bye(sh)

# ---------- 26: Divine Sense, a Fighter's gear ----------

func _sense_and_kit() -> void:
	var p := Maker.make({"year": "2014", "class": "Paladin", "level": 3})
	var most := func(c: Dictionary) -> int: return Play.trackers(c).filter(func(t): return t.name == "Divine Sense")[0].max
	var cha := int(Rules.compute(p).abilities.cha.mod)
	ok("2014's Divine Sense: 1 + CHA", most.call(p) == 1 + cha and cha > 0, [most.call(p), cha])
	p.abilities.cha.base = int(p.abilities.cha.base) + 2
	ok("…with CHA 2 higher, one more, on a paladin made before too", most.call(p) == 2 + cha, most.call(p))
	p.abilities.cha.base = 8
	ok("…never less than one", most.call(p) == 1, most.call(p))
	var kits: Array = Maker.classes("2014").Fighter.kits
	var third := func(k: Dictionary) -> bool: return k.items.any(func(it): return it is Array and str(it[0]) == "Handaxe" and int(it[1]) == 2) or "Light Crossbow" in k.items
	ok("each of a 2014 Fighter's three has \"a light crossbow and 20 bolts or two handaxes\"", kits.size() == 3 and kits.all(third), kits.map(third))

# ---------- 28: Divine Smite on a thrown weapon ----------

func _thrown_smite() -> void:
	var net = Net.get_net(self)
	var jav := weapon("Javelin", "1d6", "Piercing", ["Thrown"], {"category": "simple", "range": {"normal": 30, "long": 120}})
	var bow := weapon("Longbow", "1d8", "Piercing", ["Ammunition", "Heavy", "Two-Handed"], {"attack": "ranged", "range": {"normal": 150, "long": 600}})
	for y in ["2014", "2024"]:
		var c := hero("Paladin", 5, [jav, bow], y, {"features": [{"name": "Divine Smite" if y == "2014" else "Paladin's Smite"}], "spellSlots": {"pact": null, "standard": [{"level": 1, "max": 4, "used": 0}]}})
		var sh = await _sheet(net, c)
		var gob: Dictionary = net.my_target()
		gob.c = int(net.host_rec().tokens[0].c) + 4
		var a := atk(c, "Javelin")
		sh._smite_wait = {}
		sh._smite(a, false, true, {"lines": [], "maybe": 0, "add": 0})
		ok("%s: a javelin thrown 20 ft: %s" % [y, "no smite, a melee weapon attack only" if y == "2014" else "Divine Smite waits on the hit"], sh._thrown_far(a) and sh._smite_wait.is_empty() == (y == "2014"), sh._smite_wait)
		sh._smite_wait = {}
		sh._smite(atk(c, "Longbow"), false, true, {"lines": [], "maybe": 0, "add": 0})
		ok("…a bow: none", sh._smite_wait.is_empty())
		if y == "2024":
			ok("…a smite spell's reach: the javelin's, not the bow's", sh._weapon_reach(false) == 120 and sh._weapon_reach() == 600, [sh._weapon_reach(false), sh._weapon_reach()])
			# Cast from the Spells tab after the throw: who it's for reaches that far too.
			var Sub := GDScript.new()
			Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar far := 0\nfunc _aim_first(_w: String, reach: int, _m := -1, _n := false) -> String:\n\tfar = reach\n\treturn \"-\"\n"
			Sub.reload()
			c["spells"] = [Maker.SrdSpells.find("Divine Smite", "2024").duplicate(true).merged({"prepared": true, "source": "Paladin", "ability": "cha"}, true)]
			var s2 = Sub.new().setup(c)
			root.add_child(s2)
			await _frames()
			await s2._cast(0, -1)
			ok("…so one cast from the Spells tab reaches the one it was thrown at", s2.far == 120, s2.far)
			await _bye(s2)
		await _bye(sh)

# ---------- 23: a 2024 Champion's walk off their turn ----------

func _walks_off_turn() -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], "2024", {"features": [{"name": "Remarkable Athlete"}], "speeds": {"walk": 30}})
	var sh = await _sheet(net, c)
	net.my_turn()
	net.reaction_used = false
	net.fight.cur = str(net.my_target().id)
	sent(net)
	sh._send_attack("Longsword", 25, true, 5, "slashing", false, {"rolls": [], "critical": true})
	await create_timer(0.3).timeout
	var a: Dictionary = attacks_in(sent(net))[0]
	ok("an opportunity attack's critical hit: nothing before the DM's word", net.jump_now().is_empty())
	await _verdict(net, a)
	ok("…then half the speed, walked at once", net.jump_now() == {"what": "Remarkable Athlete", "ft": 15, "walk": true} and str(net.alert.text).contains("15 ft"), [net.jump_now(), net.alert])
	c.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	var mv = load("res://ui/map_view.gd").new().setup(c, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = c.maps[0].tokens[0]
	var at := Vector2i(int(tk.c), int(tk.r))
	var away := Vector2i(-1, 0) if int(net.my_target().c) >= at.x else Vector2i(1, 0)
	for g in c.maps[0].tokens.slice(1):
		if g.id != net.my_target().id:
			g.r = 30
	ok("…the walk draws no opportunity attack", mv._opp_check(tk, at, at + away * 3).is_empty())
	mv._drop(tk, at + away * 2)
	ok("…10 ft of it: the reaction isn't spent, 5 ft left", Vector2i(int(tk.c), int(tk.r)) == at + away * 2 and not net.reaction_used and net.off_walk_ft() == 5, [tk, net.off_walk])
	mv._drop(tk, at + away * 5)
	ok("…no farther", Vector2i(int(tk.c), int(tk.r)) == at + away * 2 and net.off_walk_ft() == 5, tk)
	net.fight.round = 3
	ok("…and gone when the turn moves on", net.jump_now().is_empty() and net.free_walk_ft() == 0)
	await _bye(mv)
	await _bye(sh)

# ---------- 25: a 2024 Hunter's options after a rest ----------

func _hunter_rules() -> void:
	var c := _grown("2024", "Ranger", "Hunter", 1, 7, {})
	var l: Array = Maker.hunter_swaps(c)
	ok("a 2024 Hunter of level 7: both can be swapped", l.map(func(x): return [x.name, x.now]) == [["Hunter's Prey", "Colossus Slayer"], ["Defensive Tactics", "Escape the Horde"]], l)
	Maker.hunter_swap(c, l[0], "Horde Breaker")
	ok("…Horde Breaker now, in play, and Colossus Slayer gone", Fight.turn_kit(c, Rules.compute(c)).horde and ClassPlay.colossus(c, {"kind": "weapon"}).is_empty() and c.features.filter(func(f): return f.name == "Horde Breaker").size() == 1)
	var kept := []
	for r in c.levelUps:
		kept += U.ag(r, "features").map(func(f): return f.name)
	ok("…in the level's own record too, for a Refresh", "Horde Breaker" in kept and not "Colossus Slayer" in kept, kept)
	ok("…with its own words", str(c.features.filter(func(f): return f.name == "Horde Breaker")[0].description).begins_with("Once on each of your turns"))
	for i in 5:
		LevelUp.undo(c, 0)
	ok("…and it goes with its level", int(c.classes[0].level) == 2 and not c.features.any(func(f): return f.name in ["Horde Breaker", "Colossus Slayer"]), c.classes)
	ok("2014's Hunter keeps theirs", Maker.hunter_swaps(_grown("2014", "Ranger", "Hunter", 1, 7, {})) == [])
	var ddb := _grown("2024", "Ranger", "Hunter", 1, 7, {})
	ddb.erase("made")
	ok("one from D&D Beyond isn't asked", Maker.hunter_swaps(ddb) == [])

func _hunter_asks() -> void:
	var net = Net.get_net(self)
	var c := _grown("2024", "Ranger", "Hunter", 1, 7, {})
	c.id = "eri"
	var sh = await _sheet(net, c)
	sh._rest_asks(false)
	await _frames(4)
	ok("asked as a short rest ends, today's said", _says("Now: Colossus Slayer. Close this to keep it."))
	_tap("Horde Breaker")
	await _frames(6)
	ok("…a tap swaps it, then the other one is asked", c.features.any(func(f): return f.name == "Horde Breaker") and _says("Now: Escape the Horde. Close this to keep it."))
	_tap("Multiattack Defense")
	await _frames(6)
	ok("…and that's all", c.features.any(func(f): return f.name == "Multiattack Defense") and not c.features.any(func(f): return f.name == "Escape the Horde") and not _says("Close this to keep it."))
	await _bye(sh)

# ---------- 20: a 2024 Land druid's free circle spell ----------

func _circle_rules() -> void:
	var c := Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": 6})
	var at := func(n: String) -> int: return c.spells.map(func(x): return str(x.name)).find(n)
	var bolt: int = at.call("Lightning Bolt")
	ok("a circle spell of level 1 or higher can be free, no other", Play.circle_free(c, c.spells[bolt]) and not Play.circle_free(c, c.spells[at.call("Shocking Grasp")]) and c.spells.filter(func(x): return Play.circle_free(c, x)).size() == 3, _names(c))
	ok("…not before level 6", not Play.circle_free(Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": 5}), c.spells[bolt]))
	var used := func() -> int: return c.spellSlots.standard.reduce(func(a, s): return a + int(s.used), 0)
	ok("cast as usual: a slot", Play.cast(c, bolt, 3) == 3 and used.call() == 1 and Play.circle_free(c, c.spells[bolt]))
	ok("cast free: at its own level, no slot", Play.cast(c, bolt, 0) == 3 and used.call() == 1 and Play.last_spent == {"once": "Circle Spells", "name": "Natural Recovery"}, Play.last_spent)
	ok("…once, whichever spell it was", not Play.can_cast(c, bolt, 0) and not Play.can_cast(c, at.call("Sleep"), 0) and Play.cast(c, at.call("Sleep"), 0) == -1)
	ok("…the slots a short rest brings back are apart", _left(c, "Natural Recovery") == 1)
	ok("…given back when the DM takes the spell back", Play.unspend(c, {"once": "Circle Spells", "name": "Natural Recovery"}) == "Natural Recovery's free cast" and Play.can_cast(c, bolt, 0))
	Play.cast(c, bolt, 0)
	Play.short_rest(c)
	ok("…a short rest doesn't bring it back", not Play.can_cast(c, bolt, 0))
	Play.long_rest(c)
	ok("…a long rest does", Play.can_cast(c, bolt, 0))

func _circle_sheet() -> void:
	var net = Net.get_net(self)
	var c := Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": 7})
	c.id = "eri"
	var sh = await _sheet(net, c)
	var i: int = c.spells.map(func(x): return str(x.name)).find("Freedom of Movement")
	sh.tab = "Spells"
	sh._open_spell(i)
	await _frames()
	ok("the opened spell has Free beside its slots", _name("CircleFree") != null)
	c.spellSlots.standard[-1].used = c.spellSlots.standard[-1].max
	net.my_turn()["spells"] = [{"lv": 1, "slot": true, "ct": "bonus"}]
	sh._higher_slot_ask(i, false)
	await _frames(3)
	ok("its slots spent: Free is asked too", _says("No level 4 slots left. Cast it without one?") and _tap("Free: Natural Recovery"))
	await _frames(6)
	_tap("You")
	await _frames(12)
	ok("…cast with no slot, though one went this turn already, and said", not Play.circle_free(c, c.spells[i]) and net.my_turn().get("spells", []).size() == 2 and not net.my_turn().spells[1].slot and _says("Free cast (Natural Recovery): 0 left"), [net.my_turn(), c.state, _labels(root).map(func(l): return l.text).slice(-25)])
	await _bye(sh)

func _name(n: String) -> Node:
	return root.find_child(n, true, false)
