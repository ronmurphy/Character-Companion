# Nine leads of 2026-12-28 about a fight at the table, both years: which reactions answer damage already taken, how far off
# and in what light (core/reactions.gd, ui/dm_card.gd seen_from); opportunity attacks in the dark (core/opp.gd in_dark);
# NPCs beside a rogue's target, in a paladin's aura and under a paladin's or a barbarian's fear (ui/target_pick.gd ally_by,
# core/save_edge.gd aura_on, core/oath.gd foes); a 2014 Thief's climbing, succubus, veteran and grick.
# With tests/channel_check.gd's table and helpers. Through tests/all.sh (srd_1228_table): its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Reactions := preload("res://core/reactions.gd")
const Opp := preload("res://core/opp.gd")
const Oath := preload("res://core/oath.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Brain := preload("res://core/brain.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const DmCard := preload("res://ui/dm_card.gd")
const DmPower := preload("res://ui/dm_power.gd")
const ALL := 72

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_reacts()
	_blocks()
	_thief(net)
	_sneak(net)
	await _fears(net)
	await _dark_dm(net)
	await _dark_player(net)
	_auras(net)
	_charm(net)
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("srd_1228_table: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- 1, 4: reactions to a hit ----------

const HIT := {"attack": "Scimitar", "from": "Goblin", "from_id": "g", "roll": 15, "ac": 14, "hp_was": 20, "hp": 12, "taken": 8, "dmg": 8, "type": "slashing"}

static func _reactor(year: String) -> Dictionary:
	var sp := func(n: String) -> Dictionary: return {"name": n, "level": 1, "prepared": true, "castingTime": "1 reaction", "description": "", "className": "Sorcerer"}
	return hero("Sorcerer", 5, [], year, {"features": [{"name": "Uncanny Dodge"}, {"name": "Storm's Thunder"}, {"name": "Stone's Endurance"},
		{"name": "Retaliation", "description": "When you take damage from a creature that is within 5 feet of you, you can use your reaction to make a melee attack against it."}],
		"spells": [sp.call("Shield"), sp.call("Hellish Rebuke")], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}]}})

func _reacts() -> void:
	for y in ["2014", "2024"]:
		var c := _reactor(y)
		var by := func(more := {}) -> Array:
			var l: Array = Reactions.for_hit(c, "slashing", HIT.merged(more, true)).map(func(r): return str(r.name))
			l.sort()
			return l
		var all_ := ["Hellish Rebuke", "Retaliation", "Shield", "Stone's Endurance", "Storm's Thunder", "Uncanny Dodge"]
		ok(y + ": still up: all of them", by.call() == all_, by.call())
		ok("…60 ft off, by the DM's map: the same", by.call({"ft": 60, "unseen": false}) == all_, by.call({"ft": 60}))
		ok("…65 ft: no Hellish Rebuke, no Storm's Thunder", by.call({"ft": 65}) == ["Retaliation", "Shield", "Stone's Endurance", "Uncanny Dodge"], by.call({"ft": 65}))
		ok("…one you can't see: no Hellish Rebuke, no Uncanny Dodge", by.call({"unseen": true}) == ["Retaliation", "Shield", "Stone's Endurance", "Storm's Thunder"], by.call({"unseen": true}))
		Play.set_condition(c, "Blinded", true)
		ok("…nor Blinded", by.call() == ["Retaliation", "Shield", "Stone's Endurance", "Storm's Thunder"], by.call())
		Play.set_condition(c, "Blinded", false)
		Play.damage(c, 45)
		ok("…knocked out by this hit: only what comes before its damage", Play.cant_act(c) == "Unconscious" and by.call({"hp_was": 20, "hp": 0}) == ["Shield", "Stone's Endurance", "Uncanny Dodge"], [Play.cant_act(c), by.call({"hp_was": 20, "hp": 0})])
		var dead := _reactor(y)
		Play.damage(dead, 999)
		ok("…nor killed outright", not Reactions.for_hit(dead, "slashing", HIT.merged({"hp": 0}, true)).any(func(r): return r.name in Reactions.AFTER))

# ---------- 8, 9: stat blocks ----------

func _act(k: String, n: String, y := "2014") -> Dictionary:
	return Monsters.stats(k, y).actions.filter(func(a): return str(a.name).begins_with(n))[0]

func _blocks() -> void:
	var vet := Monsters.stats("veteran", "2014")
	var grick := Monsters.stats("grick", "2014")
	ok("2014's veteran: three attacks, its shortsword the third; the half-dragon's too", Monsters.attacks_per_turn(vet) == 3 and Monsters.attacks_per_turn(Monsters.stats("half-red-dragon-veteran", "2014")) == 3, [Monsters.attacks_per_turn(vet), vet.get("name")])
	ok("2014's grick: its tentacles and its beak", Monsters.attacks_per_turn(grick) == 2, Monsters.attacks_per_turn(grick))
	var turn := func(st: Dictionary) -> Array: return Brain.turn_attacks(st, "melee").map(func(x): return str(x.a.name))
	ok("…played by the app, each its own", turn.call(vet) == ["Longsword", "Longsword", "Shortsword"] and turn.call(grick) == ["Tentacles", "Beak"], [turn.call(vet), turn.call(grick)])
	ok("others as they were: a chuul's two, a shambling mound's two, 2024's clay golem three", [["chuul", "2014"], ["shambling-mound", "2014"], ["clay-golem", "2024"]].map(func(x): return Monsters.attacks_per_turn(Monsters.stats(x[0], x[1]))) == [2, 2, 3])
	var r := MonsterSaves.read(_act("succubus-incubus", "Charm"))
	ok("2014's succubus, Charm: safe for 24 hours once it saves, or is free of it", r.get("safe", false) and r.get("over", false) and r.conds == ["Charmed"], r)
	ok("…a dragon's Frightful Presence too, as it was", MonsterSaves.read(_act("adult-red-dragon", "Frightful")).get("over", false))
	ok("…a mummy's glare: as its words say", MonsterSaves.read(_act("mummy", "Dreadful")).get("over", false) == str(_act("mummy", "Dreadful").desc).contains("effect ends for it"), MonsterSaves.read(_act("mummy", "Dreadful")))

# ---------- 6: a Thief's climbing ----------

func _thief(net) -> void:
	for y in ["2014", "2024"]:
		var c := hero("Rogue", 3, [], y, {"speeds": {"walk": 30}, "features": [{"name": "Second-Story Work"}]})
		table_of(net, c)
		net.fight.cur = "eri"
		net.my_turn()["mode"] = "climb"
		ok("%s: a Thief's Second-Story Work, climbing costs %s" % [y, "no extra feet" if y == "2014" else "none by its speed, not by this"], net.climbs() == (y == "2024") and net.step_cost() == (1 if y == "2014" else 2), [net.climbs(), net.step_cost()])
		net.my_turn()["mode"] = "swim"
		ok("…swimming still does", net.climbs() and not net.climbs("climb") == (y == "2014"))
	var f := hero("Fighter", 3, [], "2014", {"speeds": {"walk": 30}})
	table_of(net, f)
	net.fight.cur = "eri"
	net.my_turn()["mode"] = "climb"
	ok("a fighter's climbing costs one more", net.climbs() and net.step_cost() == 2)

# ---------- 2: Sneak Attack beside an NPC ----------

func _sneak(net) -> void:
	for y in ["2014", "2024"]:
		table_of(net, hero("Rogue", 5, [], y))
		var toks: Array = net.ch.maps[0].tokens
		toks[2].merge({"name": "Guard", "npc": "np1"}, true)  # Grik's place, beside the goblin
		toks[3].c = 20
		var by := func() -> String: return str(TargetPick.ally_by(self, "g1"))
		ok(y + ": an NPC beside the target, going for nobody: its mood stays with the DM, it isn't counted", by.call() == "", by.call())
		toks[2]["target"] = "g1"
		ok("…one the DM aimed at it: an enemy of the target, on your side", by.call() == "Guard", by.call())
		toks[2]["target"] = "eri"
		ok("…aimed at you: no", by.call() == "", by.call())
		toks[2]["target"] = "g1"
		Fight.set_cond(net.fight, "g2", "Stunned", true)
		ok("…Stunned: no", by.call() == "", by.call())
		Fight.set_cond(net.fight, "g2", "Stunned", false)
		toks[2]["hide"] = true
		ok("…one the DM hides isn't given away", by.call() == "", by.call())
		toks[2].erase("hide")
		toks[2].erase("npc")
		ok("…a monster turned on it: %s" % ("another enemy of the target" if y == "2014" else "no ally of yours"), by.call() == ("Guard" if y == "2014" else ""), by.call())

# ---------- 7: Abjure Foes, Intimidating Presence ----------

func _fears(net) -> void:
	for y in ["2014", "2024"]:
		var bar := hero("Barbarian", 14, [], y, {"features": [{"name": "Intimidating Presence"}]})
		var pal := hero("Paladin", 9, [], y, {"features": [{"name": "Abjure Foes"}], "abilities": {"cha": {"base": 16}}, "resources": [{"name": "Channel Divinity", "max": 2, "used": 0, "reset": "short"}]})
		for x in [[bar, load("res://core/channel.gd").ClassPlay.DREAD]] + ([[pal, Oath.ABJURE]] if y == "2024" else []):
			table_of(net, x[0])
			var toks: Array = net.ch.maps[0].tokens
			toks[1].merge({"name": "Captain Vane", "npc": "np1"}, true)
			toks[2].c = 8
			toks[3].c = 25
			toks[1]["c"] = 6
			var picks := func() -> Array:
				var w = load("res://ui/channel.gd").new()
				w._first = x[1]
				w.setup(self, Themes.get_theme("obsidian"), x[0])
				var got := [w._foes.map(func(f): return f.id), w._picks.duplicate()]
				w.free()
				got[0].sort()
				return got
			var got: Array = picks.call()
			ok("%s, %s: an NPC may be chosen, and isn't picked by itself" % [y, x[1]], got[0] == ["g1", "g2", "g3"] and got[1] == ["g2"], got)
			toks[1]["target"] = "eri"
			got = picks.call()
			ok("…one going for the party is, as any foe", "g1" in got[1], got)
	await _frames()

# ---------- 3, 4: in the dark, the DM's device ----------

func _dm_map(net, foes: Array, light := "dark"):
	_dm_table(net, foes)
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	net.away["dev1"] = {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}
	net.ch.maps[0]["light"] = light
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames(8)
	return mv

# The hits sent to the one peer's phone since it was put there.
func _hits_to(net) -> Array:
	var b := PackedByteArray()
	for part in net.peers[99].out:
		b.append_array(part)
	net.peers = {}
	return Array(b.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "relayed" and str(m.m.get("t", "")) == "hit").map(func(m): return m.m.h)

func _dark_dm(net) -> void:
	var mv = await _dm_map(net, [tok("g", "Goblin", "goblin", 11, 10), tok("b", "Bandit", "bandit", 9, 10)])
	var rec: Dictionary = mv.current()
	var at := func(id: String) -> Dictionary: return mv._tokens()[mv._token_index(id)]
	# A monster walks off: only a player who sees it is asked.
	net.fight.cur = "g"
	var asked := func() -> Array:
		var got: Dictionary = mv._opp_check(at.call("g"), Vector2i(11, 10), Vector2i(14, 10))
		return got.get("foes", []).map(func(f): return str(f.foe.id))
	ok("a goblin leaves a human's reach in the dark: she isn't asked", asked.call() == [], asked.call())
	at.call("eri")["light"] = "torch"
	ok("…her torch lit: she is", asked.call() == ["eri"], asked.call())
	at.call("eri").erase("light")
	rec["light"] = "day"
	ok("…or by day", asked.call() == ["eri"], asked.call())
	rec["light"] = "dark"
	net.house = {"dark": "off"}
	ok("…or with the DM's switch off", asked.call() == ["eri"], asked.call())
	net.house = {}
	# A player walks off: the DM's device is asked, and answers for a monster that doesn't see them.
	net.fight.cur = "eri"
	var card := func(foe: String, more := {}) -> bool:
		net._combat_in("dev1", {"t": "opp_ask", "q": {"id": "o" + foe, "mover": "Eri", "mover_id": "eri", "foe": foe, "foe_id": foe}.merged(more)})
		var c = root.get_node_or_null("OppCard")
		var up: bool = c != null
		if up:
			c._answer(false)
			c.free()
		return up
	ok("Eri leaves in the dark: the goblin sees her, the DM is asked", card.call("g"))
	ok("…the bandit doesn't: no question, it lets her go", not card.call("b"))
	at.call("eri")["light"] = "torch"
	ok("…her torch lit: it does", card.call("b"))
	at.call("eri").erase("light")
	at.call("b")["light"] = "torch"
	at.call("eri").c = 30
	ok("…gone on into the dark since, from a lit square: by the square she left", card.call("b", {"at": [10, 10]}) and not card.call("b"))
	at.call("eri").c = 10
	at.call("b").erase("light")
	# A hit from the dark, and how far it came.
	var from := func(id: String) -> Dictionary: return DmCard.seen_from(mv, at.call(id), "eri")
	ok("a goblin beside a human in the dark: unseen, 5 ft", from.call("g") == {"unseen": true, "ft": 5}, from.call("g"))
	net.sheets["dev1"].modifiers = net.sheets["dev1"].modifiers + [{"type": "set-base", "subType": "darkvision", "value": 60}]
	ok("…she has darkvision: seen", from.call("g") == {"unseen": false, "ft": 5}, [from.call("g"), Rules.compute(net.sheets["dev1"]).senses])
	at.call("g").c = 24
	ok("…70 ft off: not", from.call("g") == {"unseen": true, "ft": 70}, from.call("g"))
	var line := {"send": {"to": "Eri", "to_dev": "dev1", "to_id": "eri", "attack": "Shortbow", "dmg": 5, "type": "piercing", "roll": 15, "ac": 14, "kind": "ranged"}}
	net.peers = {99: {"state": "in", "device": "dev1", "name": "Eri", "char": "", "out": []}}
	DmCard.send_parked(mv, at.call("g"), line)
	var shot := _hits_to(net)
	ok("…her phone is told both with the hit", shot.size() == 1 and int(shot[0].get("ft", 0)) == 70 and shot[0].get("unseen") == true, shot)
	rec["light"] = "day"
	ok("…by day: seen, 70 ft", from.call("g") == {"unseen": false, "ft": 70}, from.call("g"))
	Fight.set_cond(net.fight, "g", "Invisible", true)
	ok("Invisible: unseen, as before", from.call("g").unseen)
	Fight.set_cond(net.fight, "g", "Invisible", false)
	net.peers = {99: {"state": "in", "device": "dev1", "name": "Eri", "char": "", "out": []}}
	net.call_save(["dev1"], {"from": "Goblin", "from_id": "g", "what": "Fire", "ab": "dex", "dc": 12, "dmg": 9, "type": "fire", "from_card": true}.merged(from.call("g")))
	var hits := _hits_to(net)
	ok("a save against its damage knows how far it is too", hits.size() == 1 and int(hits[0].get("ft", 0)) == 70 and hits[0].get("unseen") == false, hits)
	mv.queue_free()
	net.away.erase("dev1")
	await _frames()

# ---------- 3: in the dark, the player's own screen ----------

func _dark_player(net) -> void:
	table_of(net, hero("Fighter", 5, [], "2014", {"speeds": {"walk": 30}}))
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	net.ch.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	net.map_in = true
	net.fight.cur = "eri"
	net.my_turn()
	var toks: Array = net.ch.maps[0].tokens
	toks[1].art = "bandit"  # no darkvision; Grik has it
	toks[0]["light"] = "candle"
	var able := func() -> Array: return Opp.able(net, net.ch.maps[0], toks[0], {"mine": true}).map(func(k): return str(toks[k].id))
	var day: Array = able.call()
	net.ch.maps[0]["light"] = "dark"
	toks[0].erase("light")
	ok("a player's stripes in the dark stay round both, whatever each sees", day == ["g1", "g2", "g3"] and able.call() == day, [day, able.call()])
	var got := Opp.leaving(net, net.ch.maps[0], toks[0], Vector2i(5, 5), Vector2i(3, 5), {"mine": true})
	ok("…and the walk stops for both: the DM's device answers", got.stop.foes.map(func(f): return [str(f.foe.id), f.at]) == [["g1", Vector2i(5, 5)], ["g2", Vector2i(5, 5)]], got)
	net.map_in = false
	await _frames()

# ---------- 5: a paladin's auras and a friendly NPC ----------

func _auras(net) -> void:
	_dm_table(net, [tok("n", "Guide", "guard", 11, 10, {"npc": "np1"})])
	var rec: Dictionary = net.ch.maps[0]
	var mood := func(m: String) -> void: rec["npcs"] = [{"id": "np1", "name": "Guide", "key": "guard", "mood": m}]
	mood.call("friendly")
	var eri: Dictionary = rec.tokens[-1]
	eri["aura"] = [3, 10, ["Frightened"]]
	var npc: Dictionary = net.table_token("n")
	var st := Monsters.of(npc)
	var b := Monsters.save_bonus(st, "wis")
	var e := SaveEdge.at(net, npc, "wis")
	var r := SaveEdge.roll(e, st, "wis", 12, 10)
	ok("a friendly NPC beside a paladin: + 3 on its save, and said", int(r.tot) == 10 + b + 3 and str(r.sum) == "d20 (10) %s %d + 3 aura = %d" % ["+" if b >= 0 else "−", absi(b), 13 + b], r)
	e["bane"] = true
	e["d4"] = 2
	r = SaveEdge.roll(e, st, "wis", 12, 10)
	ok("…with Bane on it too: each by itself", int(r.tot) == 11 + b and str(r.sum).contains("+ 3 aura − 2 Bane") and SaveEdge.off(e) == "2 off for Bane", [r, SaveEdge.off(e)])
	ok("…its concentration as well", SaveEdge.bane_d4(net, "n") == -3 and str(Monsters.conc_save(st, 10, 10, "2024", -3).dice).contains("+ 3 aura"), [SaveEdge.bane_d4(net, "n"), Monsters.conc_save(st, 10, 10, "2024", -3)])
	ok("…Aura of Courage: it can't be Frightened", "Frightened" in HitCard._immune_to(Monsters.now(net, npc)), Monsters.now(net, npc).get("cond_immune"))
	npc.c = 13
	ok("…15 ft away: none of it", SaveEdge.aura_on(net, npc) == 0 and not "Frightened" in HitCard._immune_to(Monsters.now(net, npc)))
	npc.c = 11
	for m in ["indifferent", "hostile"]:
		mood.call(m)
		ok("…%s: none" % m, SaveEdge.aura_on(net, npc) == 0 and not "Frightened" in HitCard._immune_to(Monsters.now(net, npc)))

# ---------- 8: from the history ----------

func _charm(net) -> void:
	var suc := tok("s", "Lilith", "succubus-incubus", 11, 10, {"ed": "2014"})
	_dm_table(net, [suc])
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	var send := {"attack": "Charm", "rec": MonsterSaves.read(_act("succubus-incubus", "Charm"))}
	var e := {"k": "hit", "to_dev": "dev1", "from_id": "s", "attack": "Charm", "at": Time.get_unix_time_from_system(), "saved": true}
	var safe := func(how: Dictionary) -> bool:
		net.combat_log = [e.merged(how, true)]
		return DmPower.safe_from(net, suc, send, "dev1")
	ok("a succubus's Charm, saved: safe from it", safe.call({}))
	ok("…another one's: not", not safe.call({"from_id": "s2"}))
	Play.set_condition(net.sheets["dev1"], "Charmed", true)
	ok("…failed, and still Charmed: not", not safe.call({"saved": false}))
	Play.set_condition(net.sheets["dev1"], "Charmed", false)
	ok("…free of it: safe", safe.call({"saved": false}))
