# A cleric's Channel Divinity (core/channel.gd, ui/channel.gd) and 2024's Brutal Strike (core/class_play.gd
# brutal): SRD section 3, the user's four picks of 2026-12-24. The rules, the DM's device's side, and the player's own.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (channel): it needs its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Channel := preload("res://core/channel.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const HealTo := preload("res://core/heal_to.gd")
const History := preload("res://core/play_history.gd")
const ALL_OF_THEM := 154

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_rules()
	_shares()
	await _dm_side()
	await _window_side()
	await _turn_side()
	_brutal_rules()
	await _brutal_dm()
	await _brutal_player()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("channel: %d failed" % failed)
	quit(1 if failed else 0)

static func cleric(lv: int, year := "2024", names := [], used := 0) -> Dictionary:
	return hero("Cleric", lv, [], year, {"features": names.map(func(n): return {"name": n, "kind": "class"}),
		"abilities": {"str": {"base": 10}, "dex": {"base": 10}, "con": {"base": 12}, "wis": {"base": 18}},
		"resources": [{"name": "Channel Divinity", "max": 3, "used": used, "reset": "short"}]})

static func tok(id: String, n: String, art: String, c: int, r: int, more := {}) -> Dictionary:
	return {"id": id, "name": n, "art": art, "ed": "2024", "hp": 20, "hp_max": 20, "c": c, "r": r}.merged(more, true)

func _rules() -> void:
	ok("2024: Turn Undead and Divine Spark, and Preserve Life with the Life domain", Channel.options(cleric(2)) == ["Turn Undead", "Divine Spark"] and Channel.options(cleric(3, "2024", ["Preserve Life"])).size() == 3)
	ok("2014: no Divine Spark; the domain's by its own name", Channel.options(cleric(2, "2014", ["Channel Divinity: Preserve Life"])) == ["Turn Undead", "Preserve Life"])
	var pal := hero("Paladin", 5, [], "2024", {"resources": [{"name": "Channel Divinity", "max": 2, "used": 0, "reset": "short"}]})
	ok("a paladin's Channel Divinity isn't this", Channel.pool(pal).is_empty() and Channel.options(pal).is_empty())
	var two := cleric(3)
	two.resources.push_front({"name": "Channel Divinity (Paladin)", "max": 2, "used": 0, "reset": "short"})
	ok("both: the cleric's own counter", str(Channel.pool(two).name) == "Channel Divinity" and int(Channel.pool(two).max) == 3, Channel.pool(two))
	ok("the DC: 8, proficiency, Wisdom", Channel.dc(cleric(5)) == 15, Channel.dc(cleric(5)))
	ok("Sear Undead: 2024 from level 5, a d8 for each of Wisdom", Channel.sear(cleric(5)) == "4d8" and Channel.sear(cleric(4)) == "" and Channel.sear(cleric(5, "2014")) == "")
	ok("Destroy Undead by level", [4, 5, 8, 11, 14, 17].map(func(l): return Channel.destroys(l)) == [-1.0, 0.5, 1.0, 2.0, 3.0, 4.0])
	ok("Divine Spark's dice", [2, 7, 13, 18].map(func(l): return Channel.spark(cleric(l))) == ["1d8+4", "2d8+4", "3d8+4", "4d8+4"], Channel.spark(cleric(7)))
	var c := cleric(5)
	ok("a use goes, and not past none", Channel.spend(c) != "" and Channel.left(c) == 2 and Channel.spend(cleric(5, "2024", [], 3)) == "")
	# Who the cleric's own phone names.
	var me := {"id": "eri", "name": "Eri", "me": true, "c": 5, "r": 5}
	var toks := [me, tok("s1", "Skeleton 1", "skeleton", 7, 5), tok("s2", "Old Bones", "skeleton", 14, 5), tok("v", "Baron Vane", "vampire-spawn", 6, 6), tok("g", "Goblin", "goblin", 6, 5),
		tok("z", "Zombie", "zombie", 8, 5, {"hp": 0}), tok("h", "Wight", "wight", 9, 5)]
	var l := Channel.undead(toks, me, 5, func(id): return id == "h")
	ok("listed: undead whose name says so, up, not under the fog, with their feet", l.map(func(x): return [x.id, x.ft]) == [["s1", 10], ["s2", 45]], l)
	ok("a vampire called Baron Vane isn't told", not Channel.told(toks[3]) and Channel.told(tok("x", "Vampire", "vampire-spawn", 0, 0)))
	ok("nor one called Dwight, or lichen on a wall: a word for undead counts from its start", not Channel.told(tok("x", "Dwight", "vampire-spawn", 0, 0)) and not Channel.told(tok("x", "Lichen Heap", "zombie", 0, 0)) \
		and Channel.told(tok("x", "Old Lich", "zombie", 0, 0)) and Channel.told(tok("x", "Two Zombies", "ghoul", 0, 0)))
	ok("nor a creature raised under its own name: an Ogre Zombie as \"Ogre\"; its whole name, or a word for undead, tells", not Channel.told(tok("o", "Ogre", "ogre-zombie", 0, 0)) and not Channel.told(tok("o", "Minotaur 2", "minotaur-skeleton", 0, 0)) \
		and Channel.told(tok("o", "Ogre Zombie", "ogre-zombie", 0, 0)) and Channel.told(tok("o", "Shadow 2", "shadow", 0, 0)))
	# The DM's device: one row each, those the phone couldn't name too.
	var r := Channel.turn_message(c, "Eri", ["s1"], ["s2"], 13, [{"t": "Sear"}])
	var recs := Channel.records(r, toks, me, 5)
	ok("the DM's device: the one picked, and the two the players don't know about", recs.map(func(x): return [x.to_id, x.get("unseen", false)]) == [["s1", false], ["v", true], ["h", true]], recs)
	ok("2024: a WIS save, Frightened and Incapacitated, ten rounds, damage ends it, the sear on a fail", recs[0].save_ab == "wis" and recs[0].dc == 15 and recs[0].cond == ["Frightened", "Incapacitated"] and recs[0].cond_left == 10 \
		and recs[0].cond_wake and recs[0].half == false and recs[0].dmg == 13 and recs[0].type == "radiant" and not recs[0].has("destroy"), recs[0])
	r = Channel.turn_message(c, "Eri", ["s1"], ["s2", "v"], 0)
	ok("one left out stays out", Channel.records(r, toks, me, 5).map(func(x): return x.to_id) == ["s1", "h"])
	ok("no token of the cleric's on the map: only those picked", Channel.records(r, toks, {}, 5).map(func(x): return x.to_id) == ["s1"])
	r = Channel.turn_message(cleric(5, "2014"), "Eri", ["s1", "h"], [], 9)
	recs = Channel.records(r, toks, me, 5)
	ok("2014: turned; a skeleton (CR 1/4) is destroyed, a wight (CR 3) not; no sear", recs[0].cond == ["Turned"] and recs[0].get("destroy") == "CR 1/2 or lower" and not recs[2].has("destroy") and recs[0].dmg == 0, recs)
	# Resisting it.
	var lich := Monsters.stats("lich", "2014")
	var adv := func(more: Dictionary) -> int: return int(SaveEdge.of(lich, [], "wis", {"magic": false}.merged(more)).mode)
	ok("Turn Defiance only where a turning says so", not SaveEdge.how_of({"attack": "Fireball"}).has("defied") and not SaveEdge.how_of({"attack": "Fireball", "defied": "Ghast"}).has("defied") \
		and SaveEdge.how_of({"turns": true, "defied": "Ghast"}).defied == "Ghast")
	ok("a 2014 lich has advantage against being turned, not on any other WIS save", adv.call({"turns": true}) == 1 and adv.call({}) == 0)

func _shares() -> void:
	ok("how far under half: hit points to it, and how bad", Channel.hurt(5, 40) == [15, 1] and Channel.hurt(20, 40) == [0, 1] and Channel.hurt(21, 40) == [0, 0] and Channel.hurt(3, 40) == [17, 2] and Channel.hurt(0, 41) == [20, 3])
	ok("another device's word is checked", Channel.clean_hurt([5.0, 9]) == [5, 3] and Channel.clean_hurt("x") == [] and Channel.clean_hurt([1]) == [])
	ok("the worst hurt first, each to half", Channel.share(25, [12, 7, 9]) == [12, 7, 6] and Channel.share(25, [3, 4]) == [3, 4])
	ok("evenly: a point at a time, none past half", Channel.even(10, [2, 9, 9]) == [2, 4, 4] and Channel.even(50, [2, 3]) == [2, 3] and Channel.even(5, []) == [])
	var ch := cleric(5, "2024", ["Preserve Life"])
	ch.state = {"damage": 30}
	var tg := func(k: String, id: String, more := {}) -> Dictionary: return {"kind": k, "id": id, "name": id, "ft": 10, "away": false, "tk": {}}.merged(more, true)
	var list := [tg.call("me", "", {"name": "You", "hp": 10, "hp_max": 45, "ft": 0}), tg.call("player", "holt"), tg.call("player", "bee"), tg.call("player", "ann", {"ft": 40}), tg.call("player", "old"), tg.call("player", "kas", {"state": "down"}),
		tg.call("player", "lost", {"state": "dead"}), tg.call("token", "gob", {"tk": tok("gob", "Goblin", "goblin", 0, 0, {"hp": 2})}), tg.call("token", "sana", {"tk": tok("sana", "Sana", "scout", 0, 0, {"npc": "n1", "hp": 4})})]
	var w := Channel.wounded(ch, list, {"holt": [7, 1], "bee": [0, 0], "ann": [9, 1], "kas": [12, 3], "lost": [12, 3]})
	ok("those it can help, the worst hurt first", w.filter(func(x): return x.why == "").map(func(x): return [x.name, x.need, x.say]) == [["kas", 12, "at 0 HP"], ["You", 12, "Bloodied"], ["holt", 7, "Bloodied"], ["sana", 6, "Bloodied"]], w.map(func(x): return [x.name, x.need, x.say, x.why]))
	var why := {}
	for x in w:
		why[x.name] = x.why
	ok("and why not the others", why.bee == "not Bloodied" and why.ann == "40 ft" and why.old == "their app is older" and why.lost == "dead", why)
	ok("an enemy isn't listed: the list would say it's Bloodied", not why.has("gob"))
	ok("2014: nothing for an undead NPC", str(Channel.wounded(cleric(5, "2014"), [tg.call("token", "b", {"tk": tok("b", "Bones", "skeleton", 0, 0, {"npc": "n2", "hp": 2})})], {})[0].why) == "no effect on it")

# ---------- the DM's device ----------

func _dm_table(net, foes: Array) -> Dictionary:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": foes + [eri]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net.combat_log = []
	var f := Fight.new_fight()
	f.round = 1
	f.list.append({"id": "eri", "name": "Eri", "dev": "dev1", "init": 20, "d": 5, "tie": 10, "conds": []})
	f.list.append({"id": "holt", "name": "Holt", "dev": "dev2", "init": 19, "d": 5, "tie": 10, "conds": []})
	for x in foes:
		f.list.append({"id": x.id, "name": x.name, "dev": "", "art": x.art, "init": 5, "d": 5, "tie": 10, "conds": []})
	f.cur = "eri"
	net.fight = f
	return net.ch

func _cards_gone() -> void:
	if root.has_node("HitCards/Box"):
		for c in root.get_node("HitCards/Box").get_children():
			c.free()

func _hits() -> Array:
	var hb: Node = root.get_node("HitCards/Box")
	return hb.get_child(hb.get_child_count() - 1).get_meta("hits")

static func conds(net, id: String) -> Array:
	return (Fight.entry(net.fight, id).get("conds", []) as Array).map(func(c): return str(c.n))

func _dm_side() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var foes := [tok("s1", "Skeleton 1", "skeleton", 12, 10), tok("v", "Baron Vane", "vampire-spawn", 11, 11, {"hp": 60, "hp_max": 60}), tok("far", "Zombie 9", "zombie", 30, 10)]
	_dm_table(net, foes)
	net.sheets["dev1"] = cleric(5)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var turn := func(c: Dictionary, sear := 0, dc := 40) -> Array:
		_cards_gone()
		var r := Channel.turn_message(c, "Eri", ["s1"], [], sear)
		r.turning.dc = dc
		r["dev"] = "dev1"
		HitCard.player_attack(self, th, r, net)
		return _hits()
	var opt := func(s: Dictionary, k: int): HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), k)
	# DC 30 (clamped from 40): both fail, whatever the die.
	var hs: Array = turn.call(cleric(5), 9)
	ok("a row for each undead within 30 ft, the hidden one too, not the one far off", hs.map(func(s): return s.id) == ["s1", "v"], hs.map(func(s): return s.id))
	var s: Dictionary = hs[0]
	ok("a failed save: Frightened and Incapacitated for ten rounds", conds(net, "s1") == ["Frightened", "Incapacitated"] and int(Fight.entry(net.fight, "s1").conds[0].left) == 10, Fight.entry(net.fight, "s1"))
	ok("Sear Undead's radiant with it, and it doesn't end the turning", int(foes[0].hp) == 11 and conds(net, "s1").size() == 2, foes[0])
	var shown := func(e: Dictionary) -> bool: return not History.for_player(e).is_empty()
	ok("the players' History has the skeleton's, not the Baron's", shown.call(net.log_entry(str(s.log_id))) and net.log_entry(str(hs[1].log_id)).get("dm_only", false) == true, net.log_entry(str(hs[1].log_id)))
	var told: Array = net.combat_log.filter(func(e): return str(e).contains("Baron") and e.get("dm_only", false) != true)
	ok("…in none of its lines", told.is_empty(), told)
	ok("the DM's card says the players don't know", _label_with("The players don't know") != null)
	ok("…and in a word what became of them", _label("2 turned · 18 radiant in all") != null and _label("Turned") != null)
	opt.call(s, 1)
	ok("the DM's call, it saved: all of it back", conds(net, "s1").is_empty() and int(foes[0].hp) == 20, [conds(net, "s1"), foes[0].hp])
	opt.call(s, 0)
	ok("…and it fails after all", conds(net, "s1").size() == 2 and int(foes[0].hp) == 11)
	net.hurt_token("s1", 2, "Mace", "bludgeoning", "h1")
	ok("any damage ends it", conds(net, "s1").is_empty(), conds(net, "s1"))
	net.hurt_token("s1", -2, "Undo", "", "h1")
	ok("that hit undone: turned again", conds(net, "s1").size() == 2, conds(net, "s1"))
	net._fight_apply("dev2", {"op": "spell_end", "spell": "Turn Undead"})
	ok("another player can't end it", conds(net, "s1").size() == 2)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Turn Undead"})
	ok("the cleric Incapacitated: over for all of them", conds(net, "s1").is_empty() and conds(net, "v").is_empty(), [conds(net, "s1"), conds(net, "v")])
	# What the players weren't told stays the DM's, whatever ends it.
	var public := func() -> Array: return net.combat_log.filter(func(l): return str(l).contains("Baron") and l.get("dm_only", false) != true).map(func(l): return str(l.get("text", l)))
	ok("the Baron's end of it isn't in their History", public.call().is_empty() and net.combat_log.any(func(l): return str(l.get("text", "")) == "Baron Vane: Frightened off (Turn Undead ended)."), public.call())
	turn.call(cleric(5), 0)
	net.hurt_token("v", 2, "Mace", "bludgeoning", "hv")
	ok("…nor when damage ends it", conds(net, "v").is_empty() and public.call().is_empty(), public.call())
	net.hurt_token("v", -2, "Undo", "", "hv")
	ok("…nor turned again by that hit's Undo", conds(net, "v").size() == 2 and Fight.entry(net.fight, "v").conds.all(func(c): return c.get("sec", false)) and public.call().is_empty(), [Fight.entry(net.fight, "v"), public.call()])
	for c in Fight.entry(net.fight, "v").conds:
		c.left = 1
	net.fight.cur = "v"
	net.fight_op({"op": "next"})
	ok("…nor when its rounds are over", conds(net, "v").is_empty() and public.call().is_empty() and net.combat_log.any(func(l): return str(l.get("text", "")) == "Baron Vane: Frightened wore off."), public.call())
	net.fight.cur = "eri"
	net.fight_op({"op": "cond", "id": "v", "n": "Prone", "on": true, "left": -1})
	ok("(a condition everyone saw is said as ever)", public.call() == ["Baron Vane: Prone on."], public.call())
	# Only the fog hid the skeleton: its name says what it is, so its chip shows once it's seen; the Baron's never.
	var flags := func(id: String) -> Array: return (Fight.entry(net.fight, id).get("conds", []) as Array).map(func(c): return [str(c.n), c.get("sec", false), c.get("seen", false)])
	var fogged := func():
		_cards_gone()
		for id in ["s1", "v"]:
			Fight.entry(net.fight, id)["conds"] = []
		foes[0].hp = 20
		var r := Channel.turn_message(cleric(5), "Eri", [], [])
		r.turning.dc = 40
		r["dev"] = "dev1"
		HitCard.player_attack(self, th, r, net)
	var all_seen := [["Frightened", true, true], ["Incapacitated", true, true]]
	fogged.call()
	ok("a Skeleton the fog hid from the cleric: the players may see its chip, not the Baron's", flags.call("s1") == all_seen and flags.call("v") == [["Frightened", true, false], ["Incapacitated", true, false]], [flags.call("s1"), flags.call("v")])
	net.hurt_token("s1", 2, "Mace", "bludgeoning", "hs")
	net.hurt_token("s1", -2, "Undo", "", "hs")
	ok("…and after a hit undone", flags.call("s1") == all_seen, flags.call("s1"))
	for op in ["spell_end", "spell_again"]:
		net._fight_apply("dev1", {"op": op, "spell": "Turn Undead"})
	ok("…and when the turning goes on after all", flags.call("s1") == all_seen, flags.call("s1"))
	Fight.entry(net.fight, "v")["conds"] = [{"n": "Frightened", "left": 3}]
	net.combat_log = []
	net.fight_op({"op": "cond", "id": "v", "n": "Frightened", "on": true, "left": 10, "secret": true})
	ok("a Frightened everyone had seen keeps its chip; its line is the DM's", flags.call("v") == [["Frightened", true, true]] and public.call().is_empty() and net.combat_log.size() == 1, [flags.call("v"), public.call()])
	net.fight_op({"op": "cond", "id": "v", "n": "Frightened", "on": true, "left": 10, "secret": true})
	ok("…a second time too", flags.call("v") == [["Frightened", true, true]], flags.call("v"))
	foes[0].hp = 11
	Fight.entry(net.fight, "v")["conds"] = []
	net.combat_log = net.combat_log.filter(func(l): return not str(l).contains("Baron"))
	for i in 20:  # (a natural 1 with its −1 still fails DC 1)
		foes[0].hp = 11
		net.fight_op({"op": "spell_end", "spell": "Turn Undead", "dev": "dev1"})
		Fight.entry(net.fight, "s1")["conds"] = []
		hs = turn.call(cleric(5), 9, 1)
		if int(hs[0].pick) == 1:
			break
	ok("a save made: nothing, no sear either", conds(net, "s1").is_empty() and int(foes[0].hp) == 11, [conds(net, "s1"), foes[0].hp])
	# 2014.
	foes[0].hp = 20
	foes[0].ed = "2014"
	foes[1].ed = "2014"
	foes[1].hp = 60
	hs = turn.call(cleric(5, "2014"))
	ok("2014: the skeleton is destroyed, the vampire spawn is turned", int(foes[0].hp) == 0 and conds(net, "v") == ["Turned"] and int(foes[1].hp) == 60, [foes[0].hp, conds(net, "v")])
	ok("…said so on the card", _label("Destroyed") != null)
	opt.call(hs[0], 1)
	ok("…and back when the DM says it saved", int(foes[0].hp) == 20)
	foes[0].merge({"art": "ogre-zombie", "name": "Old Tom", "hp": 20}, true)  # nobody's been told what it is
	_cards_gone()
	var rt := Channel.turn_message(cleric(17, "2014"), "Eri", [], [])
	rt.turning.dc = 40
	rt["dev"] = "dev1"
	HitCard.player_attack(self, th, rt, net)
	ok("one the players don't know, destroyed: that it falls is the DM's to say", int(foes[0].hp) == 0 and not net.combat_log.filter(func(l): return str(l.get("k", "")) == "down" and str(l.get("who", "")) == "Old Tom").is_empty() \
		and net.combat_log.filter(func(l): return str(l).contains("Old Tom")).all(func(l): return l.get("dm_only", false) == true), net.combat_log.filter(func(l): return str(l).contains("Old Tom")))
	# 2014's ghast: the ghouls near it have its Turn Defiance.
	foes[0].merge({"art": "ghoul", "name": "Ghoul", "hp": 20}, true)
	foes[1].merge({"art": "ghast", "name": "Ghast", "hp": 36, "hp_max": 36}, true)
	var near: Dictionary = SaveEdge.at(net, foes[0], "wis", {"turns": true, "year": "2014"})
	var other: Dictionary = SaveEdge.at(net, foes[0], "wis", {"year": "2014"})
	foes[1].c = 30
	ok("a 2014 ghoul within 30 ft of a ghast: advantage against being turned, no other save; not farther off", int(near.mode) == 1 and str(near.adv) == str(["Ghast's Turn Defiance"]) and int(other.mode) == 0 and int(SaveEdge.at(net, foes[0], "wis", {"turns": true, "year": "2014"}).mode) == 0, [near, other])
	# Destroyed first, it still helped the ghoul: they save at the same time.
	foes[0].merge({"art": "ghast", "name": "Ghast", "hp": 36, "hp_max": 36}, true)
	foes[1].merge({"c": 11, "art": "ghoul", "name": "Ghoul", "hp": 22, "hp_max": 22}, true)
	_cards_gone()
	rt = Channel.turn_message(cleric(17, "2014"), "Eri", ["s1", "v"], [])
	rt.turning.dc = 40
	rt["dev"] = "dev1"
	HitCard.player_attack(self, th, rt, net)
	hs = _hits()
	ok("…a ghast destroyed by the same turning still helps the ghoul", int(foes[0].hp) == 0 and str(hs[1].to) == "Ghoul" and str(hs[1].how).contains("Ghast's Turn Defiance"), [foes[0].hp, hs.map(func(s): return s.how)])
	foes[0].hp_max = 20
	foes[1].merge({"art": "vampire-spawn", "name": "Baron Vane", "hp": 60, "hp_max": 60}, true)
	foes[0].merge({"art": "zombie", "name": "Skeleton 1"}, true)
	var up := 0
	for i in 12:
		foes[0].hp = 2  # (its Constitution save would be DC 7)
		turn.call(cleric(5, "2014"))
		up += 1 if int(foes[0].hp) > 0 else 0
	ok("a zombie has no Undead Fortitude against it", up == 0, up)
	# Divine Spark on a foe.
	_cards_gone()
	foes[0].hp = 20
	var sp := Channel.spark_message(cleric(7), "Eri", {"id": "s1", "name": "Zombie"}, 9, "necrotic", [])
	sp["dev"] = "dev1"
	HitCard.player_attack(self, th, sp, net)
	s = _hits()[0]
	ok("Divine Spark: a CON save, half on a success", int(s.options[0].k) == 9 and int(s.options[1].k) == 4 and str(s.how).contains("CON save"), [s.options, s.how])
	mv.queue_free()
	_cards_gone()
	await _frames()

# ---------- the window ----------

func _name(n: String) -> Control:
	return root.find_child(n, true, false)

func _open(ch: Dictionary) -> Array:
	var got := []
	var run := func(): got.append(await load("res://ui/channel.gd").ask(self, Themes.get_theme("obsidian"), ch))
	run.call()
	return got

# On a phone held sideways the window's own buttons are in sight, whatever the list is scrolled to.
func _sideways(card: Control, btn: Control) -> bool:
	var up: Node = btn.get_parent() if btn != null else null
	while up != null and up != card:
		if up is ScrollContainer:
			return false
		up = up.get_parent()
	return up == card and card != null and card.get_global_rect().encloses(btn.get_global_rect()) and root.get_visible_rect().encloses(card.get_global_rect())

func _window_side() -> void:
	var net = Net.get_net(self)
	var me := cleric(7, "2024", ["Preserve Life"])
	me.state = {"damage": 30}
	table_of(net, me)
	var toks: Array = me.maps[0].tokens
	toks[1].merge({"name": "Skeleton", "art": "skeleton"}, true)
	toks[2].merge({"name": "Baron Vane", "art": "vampire-spawn"}, true)
	toks[3].merge({"name": "Zombie", "art": "zombie", "c": 8}, true)
	toks.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 4, "r": 5})
	net._guest_players = [{"id": net.device_id(), "name": "Eri"}, {"id": "dev2", "name": "Holt", "hurt": [7, 1]}, {"id": "dmdev", "name": "DM", "dm": true}]
	var got := _open(me)
	await _frames()
	ok("Turn Undead first: the two known undead, not the Baron", _name("Undead_g1") != null and _name("Undead_g3") != null and _name("Undead_g2") == null and _label("Turn 2 undead") != null)
	ok("…and nothing on the window names him", _label_with("Baron") == null)
	var was := [root.size, root.content_scale_size]
	root.size = Vector2i(915, 412)
	root.content_scale_size = Vector2i(915, 412)
	for d in ["Do_DivineSpark", "Do_PreserveLife", "Do_TurnUndead"]:
		tap(_name(d))
		await _frames()
		ok("a phone held sideways: %s keeps its buttons in sight" % d, _sideways(_name("Card"), _name("Go")) and _sideways(_name("Card"), _name("Cancel")), [_name("Card").get_global_rect(), _name("Go").get_global_rect()])
	ok("…and only one pair of them", root.find_children("Go", "", true, false).size() == 1)
	root.size = was[0]
	root.content_scale_size = was[1]
	await _frames()
	tap(_name("Undead_g3"))
	await _frames()
	ok("a tap leaves one out", _label("Turn 1 undead") != null)
	tap(_name("Go"))
	await _frames()
	ok("what it answers", got.size() == 1 and got[0]["do"] == "Turn Undead" and got[0].ids == ["g1"] and got[0].out == ["g3"], got)
	got = _open(me)
	await _frames()
	tap(_name("Do_DivineSpark"))
	await _frames()
	var W: Node = root.get_node("ChannelDivinity")
	var at: int = W._targets.map(func(x): return str(x.id)).find("g1")
	var ft0: int = W._targets[at].ft
	W._targets[at].ft = 100
	ok("…when that's within 30 ft: else the first who is", str(net.my_target().get("id", "")) == "g1" and W._first_spark() != at and int(W._targets[W._first_spark()].ft) <= 30, [at, W._first_spark()])
	W._fill()
	tap(_name("Go"))
	await _frames()
	ok("one 100 ft away can't be sent", got.is_empty() and _label_with("is 100 ft away") != null)
	W._targets[at].ft = ft0
	W._fill()
	await _frames()
	ok("Divine Spark starts on who you aim at: a foe lights Radiant", _label("Radiant 2d8 + 4") != null and got.is_empty() and _name("As_heal") != null)
	var win: Node = root.get_node("ChannelDivinity")
	ok("…Radiant", win._as == "radiant" and str(win._tg().id) == "g1", [win._as, win._tg()])
	tap(_name("Who_0"))
	await _frames()
	ok("an ally lights Heal, and harming them isn't offered", win._as == "heal" and str(win._tg().name) == "Holt" and _name("As_radiant") == null, [win._as, win._tg()])
	tap(_name("Go"))
	await _frames()
	ok("…that's what it answers", got.size() == 1 and got[0]["as"] == "heal" and str(got[0].to.name) == "Holt", got)
	got = _open(me)
	await _frames()
	tap(_name("Do_PreserveLife"))
	await _frames()
	win = root.get_node("ChannelDivinity")
	var half: int = int(Rules.compute(me).hitPoints.max) / 2 - int(Rules.compute(me).hitPoints.current)
	ok("Preserve Life opens shared out: you to half, Holt to half", win._give == [half, 7] or win._give == [7, half], [win._give, half])
	ok("…without a number that tells their hit points", _label_with("most") == null and _label("Bloodied") != null)
	var hi: int = win._rows().find(win._rows().filter(func(x): return x.name == "Holt")[0])
	tap(_up(_name("More_%d" % hi)))
	await _frames()
	ok("+ stops at half", int(win._give[hi]) == 7, win._give)
	tap(_up(_name("Less_%d" % hi)))
	await _frames()
	ok("− takes one off", int(win._give[hi]) == 6, win._give)
	tap(_name("Go"))
	await _frames()
	ok("…who gets what", got.size() == 1 and (got[0].give as Array).size() == 2 and int(got[0].give[hi][1]) == 6, got)

# ---------- the turn's bar ----------

func _turn_side() -> void:
	var net = Net.get_net(self)
	net.lock_off = false
	net.turn = {}
	var me: Dictionary = net.ch
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	await _frames()
	ui._action_list()
	await _frames()
	ok("in the Action list, with what's left", _label("Channel Divinity · 3 ›") != null)
	sent(net)
	ui.channel()
	await _frames()
	tap(_name("Go"))
	await _frames(20)
	var a := attacks_in(sent(net))
	ok("Turn Undead goes to the DM's device in one message, its Sear Undead rolled", a.size() == 1 and a[0].turning.ids == ["g1", "g3"] and int(a[0].turning.sear) >= 4 and int(a[0].turning.dc) == 15, a)
	ok("a use and the action are spent", Channel.left(me) == 2 and net.my_turn().action == true and "Turn Undead" in net.my_turn().did, [Channel.left(me), net.my_turn()])
	ok("the fight it's for is kept, for when the cleric can't act", str(me.state.get("turning", "")) == str(net.fight.id))
	net._turning_watch()
	ok("up: it stays", me.state.has("turning") and not str(sent(net)).contains("spell_end"))
	var here: Dictionary = net.fight
	net.held = [here]
	net.fight = here.duplicate(true).merged({"id": "other"}, true)
	net._turning_watch()
	ok("the party's split and the DM is with the others: kept", me.state.has("turning"))
	net.held = []
	net.fight = {}
	net._turning_watch()
	ok("the app closed and opened again, back at the table before its fight comes: kept", net.role == "guest" and me.state.has("turning"))
	net.fight = here.duplicate(true).merged({"id": "other"}, true)
	var kept_turning = me.state.turning
	net._turning_watch()
	ok("…another fight altogether: over", not me.state.has("turning"))
	me.state["turning"] = kept_turning
	net.fight = here
	sent(net)
	# On a player's turn order, no chip for what the DM alone knows.
	for only in [true, false]:
		net._log_merge({"id": "dmo%s" % only, "k": "fight", "text": "Trail %s" % only, "dm_only": only, "at": Time.get_unix_time_from_system()})
	var crumbs := str(load("res://core/trail.gd")._crumbs)
	ok("the DM's own lines aren't written to a player's log", crumbs.contains("Trail false") and not crumbs.contains("Trail true"), crumbs)
	net.combat_log = net.combat_log.filter(func(l): return not str(l.get("id", "")).begins_with("dmo"))
	var both := {"conds": [{"n": "Turned", "left": 10, "sec": true}, {"n": "Prone", "left": -1}]}
	var fog := {"conds": [{"n": "Turned", "left": 10, "sec": true, "seen": true}]}
	ok("…but one the fog alone hid has it", ui._marks(fog).map(func(x): return x.n) == ["Turned"], ui._marks(fog))
	var on_it := func(cs: Array) -> Array:
		Fight.entry(net.fight, "g1")["conds"] = cs
		ui._detail("g1")
		await _frames()
		var l := ["Turned", "Prone", "No conditions."].filter(func(n): return is_instance_valid(ui._pop) and ui._pop.find_children("*", "Label", true, false).any(func(x): return x.text.contains(n)))
		ui._close_pop()
		await _frames()
		return l
	var d1: Array = await on_it.call(both.conds)
	var d2: Array = await on_it.call(fog.conds)
	var d3: Array = await on_it.call([{"n": "Turned", "left": 10, "sec": true}])
	Fight.entry(net.fight, "g1")["conds"] = []
	ok("…the same on its own window, which says none when that's all it has", d1 == ["Prone"] and d2 == ["Turned"] and d3 == ["No conditions."], [d1, d2, d3])
	# Under the fog or in the dark, with no map open (a phone held upright): a "?" that gives nothing away.
	var dark: Dictionary = net.host_rec()
	dark["light"] = "dark"  # (the one beside the cleric is seen all the same)
	Fight.entry(net.fight, "g3")["conds"] = fog.conds
	var q: Array = ui._seen_list(net.fight).filter(func(x): return str(x.id) == "g3")
	ui._detail("g3")
	await _frames()
	var said_q: Array = _labels(ui._pop).map(func(x): return str(x.text)) if is_instance_valid(ui._pop) else []
	ui._close_pop()
	ok("one the dark hides: a '?' with no Turned on it, on its window too", q.size() == 1 and q[0].name == "?" and ui._marks(q[0]) == [] and "?" in said_q and "No conditions." in said_q, [q, said_q])
	var pick = load("res://ui/target_pick.gd")
	var hides: Callable = pick.hides_of({"map": null, "net": net})
	ok("…nor is it in the pickers' lists", hides.is_valid() and hides.call("g3") and not hides.call("eri"))
	dark.erase("light")
	hides = pick.hides_of({"map": null, "net": net})
	ok("…by day it is", not (hides.is_valid() and hides.call("g3")))
	Fight.entry(net.fight, "g3")["conds"] = []
	var names := func(n: String) -> bool: return Channel.told({"name": n})
	ok("a lich by any of its names, not lichen", ["Lich", "Lich2", "Lich 2", "Dracolich", "the Demilich", "Liches"].all(names) and not ["Lichen", "Dwight", "Goblin"].any(names))
	ok("no chip on the players' turn order for one the DM alone knows of", not net.is_dm() and ui._marks(both).map(func(x): return x.n) == ["Prone"], ui._marks(both))
	Play.set_condition(me, "Stunned", true)
	net._turning_watch()
	var ops := sent(net)
	ok("Stunned: it ends for all of them", ops.any(func(m): return m.get("t") == "fight_op" and m.op.op == "spell_end" and m.op.spell == "Turn Undead") and not me.state.has("turning"), ops)
	Play.set_condition(me, "Stunned", false)
	ui._bonus_undo("act_undo")
	ok("Not used after all: the use is back", Channel.left(me) == 3)
	net.turn = {}
	ui.channel()
	await _frames()
	tap(_name("Do_PreserveLife"))
	await _frames()
	var hp0 := int(Rules.compute(me).hitPoints.current)
	tap(_name("Go"))
	await _frames(20)
	var l := sent(net)
	ok("Preserve Life: yours at once, Holt's sent with its limit", int(Rules.compute(me).hitPoints.current) == int(Rules.compute(me).hitPoints.max) / 2 and hp0 < int(Rules.compute(me).hitPoints.current) \
		and l.any(func(m): return str(m).contains("to_half") and str(m).contains("Preserve Life")), l)
	# On Holt's device: never above half, whatever's happened since.
	me.state["damage"] = int(Rules.compute(me).hitPoints.max) / 2 + 3
	var hp1 := int(Rules.compute(me).hitPoints.current)
	var top := int(Rules.compute(me).hitPoints.max) / 2
	net._heal_in({"id": "p1", "from": "Cleo", "what": "Preserve Life", "n": 20, "to_half": true})
	ok("a heal that came with it stops at half", int(Rules.compute(me).hitPoints.current) == top and hp1 < top, [hp1, Rules.compute(me).hitPoints])
	net._heal_in({"id": "p2", "from": "Cleo", "what": "Preserve Life", "n": 5, "to_half": true})
	ok("…and does nothing at half", int(Rules.compute(me).hitPoints.current) == top)
	# 2024's Supreme Healing: a Channel Divinity's healing isn't rolled.
	var old := cleric(17, "2024", ["Supreme Healing"])
	ok("Supreme Healing: Divine Spark's healing is the most its dice can give", Channel.supreme(old) and not Channel.supreme(cleric(16)) and int(load("res://core/heal_to.gd").highest(Channel.spark(old))[1]) == 28, Channel.spark(old))
	ok("the table hears how far under half you are, no more", net._me_now().hurt == [0, 1], net._me_now().hurt)
	ui.queue_free()
	_cards_gone()
	await _frames()

# ---------- Brutal Strike ----------

static func barb(lv: int, year := "2024", names := ["Rage", "Reckless Attack", "Brutal Strike"]) -> Dictionary:
	return hero("Barbarian", lv, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"]), weapon("Dart", "1d4", "Piercing", ["Finesse", "Thrown"], {"attack": "ranged"})], year,
		{"features": names.map(func(n): return {"name": n, "kind": "class"})})

func _brutal_rules() -> void:
	ok("from level 9, 2024 only", ClassPlay.brutal(barb(8)).is_empty() and ClassPlay.brutal(barb(9, "2014")).is_empty() and ClassPlay.brutal(barb(9)) == {"dice": "1d10", "picks": 1, "effects": ["Forceful Blow", "Hamstring Blow"]}, ClassPlay.brutal(barb(9)))
	ok("13: four to pick from; 17: 2d10 and two of them", ClassPlay.brutal(barb(13)).effects.size() == 4 and ClassPlay.brutal(barb(13)).dice == "1d10" and ClassPlay.brutal(barb(17)).dice == "2d10" and ClassPlay.brutal(barb(17)).picks == 2)
	var b := barb(9)
	ok("offered only while Reckless, on your turn, once", ClassPlay.brutal_now(b, {"key": "x"}) == "")
	Effects.set_on(b, "Reckless Attack", true)
	ok("…Reckless", ClassPlay.brutal_now(b, {"key": "x"}) == "ready" and ClassPlay.brutal_now(b, {"brutal": "on"}) == "on" and ClassPlay.brutal_now(b, {"brutal": "used"}) == "" and ClassPlay.brutal_now(b, {}) == "")
	var r := Play.roll_d20(b, "attack", "str", "", {"no_adv": "Brutal Strike"})
	ok("its roll gives up Reckless's advantage", r.dice.size() == 1 and r.mode == "" and r.brutal, r)
	ok("…any other keeps it", Play.roll_d20(b, "attack", "str").mode == "adv")
	r = Play.roll_d20(b, "attack", "str", "", {"no_adv": "Brutal Strike", "dis": ["Poisoned"]})
	ok("with disadvantage it isn't one, and rolls as usual", not r.brutal and r.mode == "" and str(r.line).contains("cancel"), r)
	# What stays on the creature.
	var f := fight3()
	Fight.mast_put(f, "g1", {"p": "Hamstring", "by": "eri", "uid": "a"})
	Fight.mast_put(f, "g1", {"p": "Hamstring", "by": "holt", "uid": "b"})
	ok("one Hamstring Blow at a time, the latest", Fight.mast_by(Fight.entry(f, "g1"), "Hamstring") == ["Holt"])
	Fight.mast_put(f, "g1", {"p": "Stagger", "by": "eri", "uid": "c"})
	Fight.mast_put(f, "g1", {"p": "Sunder", "by": "eri", "uid": "d"})
	for i in 4:
		Fight.next(f)
	ok("they end as the barbarian's next turn starts", str(f.cur) == "eri" and Fight.mast_by(Fight.entry(f, "g1"), "Stagger").is_empty() and Fight.mast_by(Fight.entry(f, "g1"), "Sunder").is_empty(), Fight.entry(f, "g1"))

	var Icons = load("res://ui/icons.gd")
	var tui = load("res://ui/turn_ui.gd").new()
	tui.net = Net.get_net(self)
	for x in [["Turned", {"conds": [{"n": "Turned"}]}], ["Hamstring", {"mast": [{"p": "Hamstring", "by": "eri", "name": "Eri"}]}], ["Stagger", {"mast": [{"p": "Stagger", "by": "eri", "name": "Eri"}]}], ["Sunder", {"mast": [{"p": "Sunder", "by": "eri", "name": "Eri"}]}]]:
		var mk: Array = tui._marks({"id": "g1", "name": "Goblin"}.merged(x[1]))
		ok("%s has a mark of its own on the turn order" % x[0], mk.size() == 1 and Icons.ICONS.has(mk[0].key) and mk[0].key != "effect", mk)
	tui.free()

func _brutal_dm() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	var big := tok("og", "Hill Giant", "hill-giant", 11, 10, {"hp": 90, "hp_max": 90, "ac": 13})
	_dm_table(net, [big])
	net.sheets["dev1"] = barb(13)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var e := func() -> Dictionary: return Fight.entry(net.fight, "og")
	var hit := func(p: String, more := {}) -> Dictionary:
		_cards_gone()
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "og", "attack": "Brutal Strike", "dmg": 0, "type": "", "nofx": true, "mastery": {"p": p}}.merged(more, true), net)
		return _hits()[0]
	var undo := func(s: Dictionary): HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 1)
	var s: Dictionary = hit.call("Forceful")
	ok("Forceful Blow: 15 ft back, a Huge one too", int(big.c) == 14 and str(s.mast_line).contains("15 ft back"), [big.c, s.mast_line])
	undo.call(s)
	ok("…Undo puts it back", int(big.c) == 11, big.c)
	s = hit.call("Hamstring")
	ok("Hamstring Blow: 15 ft less speed", mv.slowed_ft(big) == 15 and Fight.mast_word(e.call().mast[0]) == "Hamstrung by Eri", [mv.slowed_ft(big), e.call()])
	Fight.mast_put(net.fight, "og", {"p": "Slow", "by": "holt", "uid": "sl"})
	ok("…and a Slow on top: 25", mv.slowed_ft(big) == 25)
	undo.call(s)
	ok("…Undo takes it off", Fight.mast_by(e.call(), "Hamstring").is_empty())
	hit.call("Stagger")
	var edge := SaveEdge.at(net, big, "wis", {})
	ok("Staggering Blow: disadvantage on its next save", int(edge.mode) == -1 and edge.dis == ["Eri's Staggering Blow"], edge)
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "og", "attack": "Web", "dmg": 0, "type": "", "save": true, "save_ab": "dex", "dc": 12, "cond": ["Restrained"], "nofx": true}, net)
	ok("…that one only; no opportunity attacks goes on", Fight.mast_by(e.call(), "Stagger") == ["Eri"] and Fight.staggered(e.call()).is_empty() and int(SaveEdge.at(net, big, "wis", {}).mode) == 0, e.call())
	ok("…and the DM's card says so", Fight.mast_why(e.call().mast.filter(func(m): return m.p == "Stagger")[0]).begins_with("No opportunity attacks until Eri's turn"))
	# Every kind of save it can be: Topple's, a Grapple's, Hellish Rebuke's.
	Fight.entry(net.fight, "og").erase("mast")
	var again := func():
		Fight.entry(net.fight, "og").erase("mast")
		Fight.mast_put(net.fight, "og", {"p": "Stagger", "by": "eri", "name": "Eri", "uid": "st"})
	again.call()
	s = hit.call("Topple", {"mastery": {"p": "Topple", "mod": 3, "dc": 15}, "dmg": 5, "type": "bludgeoning", "attack": "Maul", "roll": 30})
	ok("Topple's CON save: two dice, the lower, and it's used up", str(s.mast_line).contains("disadvantage: Eri's Staggering Blow") and str(s.rolls).contains("d20 (%d, %d)" % [s.mast.d, s.mast.d2]) and str(s.mast_line).contains("CON save %d " % (mini(s.mast.d, s.mast.d2) + Monsters.save_bonus(Monsters.of(big), "con"))) \
		and Fight.staggered(e.call()).is_empty(), [s.mast_line, s.rolls, e.call()])
	Fight.set_cond(net.fight, "og", "Prone", false)
	again.call()
	for ln in [["gr24", "2024", true], ["gr14", "2014", false]]:
		again.call()
		net.log_put({"id": ln[0], "k": "grapple", "who": "Holt", "to": "Hill Giant", "to_id": "og", "what": "Grapple", "rules": ln[1], "dc": 13, "roll": 12, "size": 1, "dev": "dev2", "at": Time.get_unix_time_from_system()})
		HitCard.grapple_roll(net, {"id": ln[0]})
		var g: Dictionary = net.log_entry(ln[0])
		ok("a %s Grapple: %s" % [ln[1], "its save has it too, and uses it up" if ln[2] else "a check, not a save: still to come"], str(g.them.get("why", "")).contains("Staggering Blow") == ln[2] and Fight.staggered(e.call()).is_empty() == ln[2], [g, e.call()])
	again.call()
	HitCard.react(self, th, {"id": "rb", "who": "Holt", "name": "Hellish Rebuke", "effect": "rebuke", "dmg": 11, "type": "fire", "dc": 13, "save": "Dexterity", "target": "Hill Giant", "target_id": "og", "lines": []}, net, 15, 4)
	ok("Hellish Rebuke's save uses it up", _label_with("Staggering Blow") != null and Fight.staggered(e.call()).is_empty(), e.call())
	Fight.entry(net.fight, "og").erase("mast")
	Fight.entry(net.fight, "og")["conds"] = []
	big.hp = 90
	hit.call("Sunder")
	var swing := func(dev: String, id: String) -> Dictionary:
		_cards_gone()
		HitCard.player_attack(self, th, {"who": id, "dev": dev, "from_id": id, "to_id": "og", "attack": "Mace", "dmg": 5, "type": "bludgeoning", "roll": 9, "nofx": true}, net)
		return _hits()[0]
	s = swing.call("dev1", "eri")
	ok("Sundering Blow: not for the barbarian's own attack", int(s.pick) == 1 and Fight.mast_by(e.call(), "Sunder") == ["Eri"], [s.how, e.call()])
	s = swing.call("dev2", "holt")
	ok("…an ally's 9 is a 14: it hits AC 13", int(s.pick) == 0 and str(s.how).contains("14 vs AC 13") and str(s.how).contains("+5 from Eri's Sundering Blow"), s.how)
	ok("…once", Fight.mast_by(e.call(), "Sunder").is_empty() and int(swing.call("dev2", "holt").pick) == 1)
	# The saves rolled as one plain d20: Undead Fortitude's, and the DM card's Save chips.
	again.call()
	big.merge({"art": "zombie", "name": "Zombie", "hp": 5}, true)
	_cards_gone()
	HitCard.player_attack(self, th, {"who": "Holt", "dev": "dev2", "to_id": "og", "attack": "Mace", "dmg": 9, "type": "bludgeoning", "roll": 30, "nofx": true}, net)
	s = _hits()[0]
	ok("Undead Fortitude's save has Staggering Blow's disadvantage, and uses it up", str(s.fort_line).contains("disadvantage: Eri's Staggering Blow") and Fight.staggered(e.call()).is_empty(), [s.fort_line, e.call()])
	again.call()
	big.hp = 5
	net.combat_log = []
	net.hurt_token("og", 9, "Fire", "fire")
	ok("…damage the DM gives it too", str(net.combat_log).contains("disadvantage: Eri") and str(net.combat_log).contains("Staggering Blow") and Fight.staggered(e.call()).is_empty(), net.combat_log)
	again.call()
	var card := {}
	var DmCard = load("res://ui/dm_card.gd")
	DmCard._check_roll(mv, big, card, "WIS check", 0)
	var after_check: bool = not Fight.staggered(e.call()).is_empty()
	DmCard._check_roll(mv, big, card, "WIS save", 0)
	ok("…and a Save chip on the DM's card, not a check", after_check and Fight.staggered(e.call()).is_empty() and str(card.lines[-1][0]) == "Disadvantage: Eri's Staggering Blow", [after_check, card.get("lines")])
	var low := 0
	for i in 200:
		again.call()
		low += int(SaveEdge.staggered_d20(net, "og", 20)[0])
	Fight.entry(net.fight, "og").erase("mast")
	ok("…the lower of two dice; without it the die as rolled", low < 3200 and SaveEdge.staggered_d20(net, "og", 20) == [20, ""], low)
	big.merge({"art": "hill-giant", "name": "Hill Giant", "hp": 90}, true)
	# The DM as a guest at someone's table: used here before the host's copy of the fight comes back.
	Fight.mast_put(net.fight, "og", {"p": "Sunder", "by": "eri", "name": "Eri", "uid": "su"})
	Fight.mast_put(net.fight, "og", {"p": "Stagger", "by": "eri", "name": "Eri", "uid": "st"})
	net.role = "guest"
	net.fight["dm"] = net.device_id()
	var three := [swing.call("dev2", "holt"), swing.call("dev2", "holt"), swing.call("dev2", "holt")].map(func(x): return str(x.how).contains("Sundering Blow"))
	ok("a guest DM: Scorching Ray's first ray only", three == [true, false, false], three)
	SaveEdge.stagger_used(net, "og", SaveEdge.at(net, big, "wis", {}))
	ok("…and the first of two saves", Fight.staggered(e.call()).is_empty() and Fight.mast_by(e.call(), "Stagger").size() == 1, e.call())
	net.role = "host"
	mv.queue_free()
	_cards_gone()
	await _frames()

func _brutal_player() -> void:
	var net = Net.get_net(self)
	var me := barb(9)
	Effects.set_on(me, "Reckless Attack", true)
	table_of(net, me)
	net.fight.list = net.fight.list.filter(func(x): return x.id in ["eri", "g1"])
	net.lock_off = true
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames(10)
	var tu: Dictionary = net.my_turn()
	Effects.set_on(me, "Reckless Attack", true)  # (a new turn asks again)
	tu.erase("reckless_ask")
	ui._dirty = true
	await _frames(10)
	ok("the turn's bar has the button", _name("BrutalChip") != null and _label("Brutal Strike") != null)
	tap(_name("BrutalChip"))
	await _frames(6)
	ok("a tap: the next attack is it", str(tu.get("brutal", "")) == "on" and _label("Brutal Strike: next attack ✓") != null, tu)
	tap(_name("BrutalChip"))
	await _frames(6)
	ok("another takes it back", str(tu.get("brutal", "")) == "")
	tu["brutal"] = "on"
	var a := atk(me, "Greataxe")
	var got := []
	for i in 30:  # (a natural 1 sends nothing)
		seed(70 + i)
		tu["brutal"] = "on"
		sent(net)
		await sh.rail_attack(a)
		got = attacks_in(sent(net))
		if got.size():
			break
	ok("the attack: no advantage, 1d10 more of its own type", got.size() == 1 and str(got[0].rolls).contains("Brutal Strike: 1d10") and not str(got[0].rolls).contains("keeps") and str(got[0].type) == "slashing" and not got[0].has("parts"), got)
	ok("used: the button's gone, and the effect waits for the DM's word", str(tu.brutal) == "used" and ClassPlay.brutal_now(me, tu) == "" and not sh._brutal_wait.is_empty(), [tu, sh._brutal_wait])
	var said := func(id: String, miss := false):
		net._log_merge({"id": id, "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": miss, "down": false, "undone": false, "taken": 0 if miss else 6})
		net.combat_changed.emit()
	said.call("b1")
	await _frames(12)
	ok("it hit: which effect?", _label("Forceful Blow · Push it 15 ft") != null and _label("Hamstring Blow · 15 ft less speed") != null and _label_with("Sundering") == null)
	tap(_up(_label("Forceful Blow · Push it 15 ft")))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("…sent to the DM's device", got.size() == 1 and str(got[0].attack) == "Brutal Strike" and got[0].mastery.p == "Forceful" and int(got[0].dmg) == 0 and str(got[0].to_id) == "g1", got)
	var ml: Array = ui.move_left(tu, {"walk": 40}, me)
	ok("half your speed more, with no opportunity attacks", int(tu.free_ft) == 15 and int(ml[1]) == 55 and net.free_walk(), [tu, ml])
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var mine: Dictionary = net.table_token("eri")
	var asked := func() -> bool: return mv._opp_check(mine, Vector2i(5, 5), Vector2i(1, 5)).get("foes", []).any(func(x): return str(x.foe.id) == "g1")
	ok("…leaving the goblin's reach asks nothing", not asked.call())
	tu.moved = 15
	ok("…until you've walked it", not net.free_walk() and asked.call())
	# One long drag: only what it leaves in the free 15 ft isn't asked.
	tu.moved = 0
	var gob: Dictionary = net.table_token("g1")
	var stood := [gob.c, gob.r]
	gob.merge({"c": 2, "r": 6}, true)
	var far: Dictionary = mv._opp_check(mine, Vector2i(5, 5), Vector2i(0, 5))
	ok("…a goblin it leaves after the free feet is asked, in the same drag", net.free_walk_ft() == 15 and far.get("foes", []).size() == 1 and int(far.get("s", 0)) == 5, far)
	gob.merge({"c": stood[0], "r": stood[1]}, true)
	tu.moved = 15
	for x in [["Turned", true], ["Incapacitated", true], ["Prone", false]]:
		Fight.entry(net.fight, "g1")["conds"] = [{"n": x[0]}]
		ok("one that's %s: %s opportunity attack" % [x[0], "no" if x[1] else "still an"], asked.call() != x[1])
	Fight.entry(net.fight, "g1")["conds"] = []
	Fight.mast_put(net.fight, "g1", {"p": "Stagger", "by": "eri", "uid": "st"})
	ok("a Staggered one: none", not asked.call())
	Fight.entry(net.fight, "g1").erase("mast")
	mv.queue_free()
	tu.brutal = "on"
	tu.erase("free_ft")
	sh._brutal_wait = [{"name": "Greataxe", "ms": Time.get_ticks_msec(), "seen": sh._smite_seen(net), "tg": net.my_target()}]
	said.call("b2", true)
	await _frames(12)
	ok("a miss: nothing asked", sh._brutal_wait.is_empty() and _label("Forceful Blow · Push it 15 ft") == null)
	# With disadvantage it waits.
	tu.brutal = "on"
	Play.set_condition(me, "Poisoned", true)
	await sh._hit_roll(5, "Greataxe", a)
	ok("a roll with disadvantage isn't it: it waits", str(tu.brutal) == "on")
	Play.set_condition(me, "Poisoned", false)
	Effects.set_on(me, "Reckless Attack", false)
	ui._dirty = true
	await _frames(8)
	ok("Reckless off: no button", _name("BrutalChip") == null)
	ui.queue_free()
	sh.queue_free()
	net.lock_off = false
	await _frames()
