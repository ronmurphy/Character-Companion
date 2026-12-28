# A paladin's Channel Divinity (core/oath.gd, core/channel.gd menu, ui/channel.gd, ui/sense_card.gd; the user's pick
# A, 2026-12-25): what each year's paladin has and what of the turn it takes, Sacred Weapon on the sheet and when it
# ends, the window, the turn's bar and its undo, Abjure Foes and Turn the Unholy on the DM's device, and Divine Sense's
# question and answer. With tests/channel_check.gd's table and helpers. Through tests/all.sh (oath): it needs its own
# settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Oath := preload("res://core/oath.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Reminders := preload("res://core/reminders.gd")
const Walls := preload("res://core/walls.gd")
const Bonus := preload("res://core/bonus.gd")
const SenseCard := preload("res://ui/sense_card.gd")
const ALL := 93

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_what()
	_lit()
	_sensing()
	await _the_dm()
	await _the_window()
	await _the_turn()
	await _the_sheet()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("oath: %d failed" % failed)
	quit(1 if failed else 0)

static func pal(lv := 5, year := "2024", names := ["Sacred Weapon"], more := {}) -> Dictionary:
	var y24 := year == "2024"
	return hero("Paladin", lv, [weapon("Longsword", "1d8", "Slashing"), weapon("Mace", "1d6", "Bludgeoning"), weapon("Longbow", "1d8", "Piercing", ["Two-Handed"], {"attack": "ranged"})], year,
		{"features": names.map(func(n): return {"name": n, "kind": "class"}),
		"abilities": {"str": {"base": 16}, "dex": {"base": 10}, "con": {"base": 12}, "wis": {"base": 10}, "cha": {"base": 16}},
		"resources": [{"name": "Channel Divinity", "max": 2 if y24 else 1, "used": 0, "reset": "short"}] + ([] if y24 else [{"name": "Divine Sense", "max": 4, "used": 0, "reset": "long"}])}.merged(more, true))

const DEVOTION := ["Divine Sense", "Channel Divinity: Sacred Weapon", "Channel Divinity: Turn the Unholy"]

# ---------- what they have ----------

func _what() -> void:
	ok("2024, level 3: Divine Sense, and Sacred Weapon with Devotion's", Channel.menu(pal(3)) == ["Sacred Weapon", "Divine Sense"] and Channel.menu(pal(3, "2024", [])) == ["Divine Sense"], Channel.menu(pal(3)))
	ok("…Abjure Foes from level 9; nothing before level 3", Channel.menu(pal(9)) == ["Sacred Weapon", "Abjure Foes", "Divine Sense"] and Channel.menu(pal(8)).size() == 2 and Channel.menu(pal(2)).is_empty())
	var old := pal(5, "2014", DEVOTION)
	ok("2014: Sacred Weapon and Turn the Unholy; Divine Sense has its own counter", Channel.menu(old) == ["Sacred Weapon", "Turn the Unholy"] and str(Channel.pool_of(old, "Divine Sense").name) == "Divine Sense" and Channel.left_of(old, "Divine Sense") == 4, Channel.menu(old))
	ok("…that one from level 1", not Oath.pool(pal(1, "2014", DEVOTION), Oath.SENSE).is_empty() and Oath.options(pal(1, "2014", DEVOTION)).is_empty())
	ok("a cleric has none of it, a paladin no Turn Undead", Oath.options(cleric(9)).is_empty() and Channel.options(pal(9)).is_empty())
	ok("what of the turn: 2024", ["Sacred Weapon", "Abjure Foes", "Divine Sense"].map(func(o): return Channel.turn_of(pal(9), o)) == ["attack", "action", "bonus"])
	ok("…2014, all actions", ["Sacred Weapon", "Turn the Unholy", "Divine Sense"].map(func(o): return Channel.turn_of(old, o)) == ["action", "action", "action"])
	ok("the DC: 8, proficiency, Charisma; at least 1 for the bonus", Oath.dc(pal(5)) == 14 and Oath.cha(pal(5)) == 3 and Oath.cha(pal(5, "2024", [], {"abilities": {"cha": {"base": 8}}})) == 1, Oath.dc(pal(5)))
	# Both classes, a counter each.
	var both := pal(5)
	both.classes = [{"name": "Paladin", "level": 5, "hitDie": 10}, {"name": "Cleric", "level": 2, "hitDie": 8}]
	both.resources = [{"name": "Channel Divinity", "max": 2, "used": 1, "reset": "short"}, {"name": "Channel Divinity (Paladin)", "max": 2, "used": 0, "reset": "short"}]
	ok("a cleric and paladin: all of it in one list, each from its own counter", Channel.menu(both) == ["Turn Undead", "Divine Spark", "Sacred Weapon", "Divine Sense"] and Channel.left_of(both, "Turn Undead") == 1 and Channel.left_of(both, "Sacred Weapon") == 2 and Channel.left_all(both) == 3, [Channel.menu(both), Channel.left_all(both)])
	var ks := [Channel.pool_of(both, "Turn Undead").key, Channel.pool_of(both, "Divine Sense").key]
	ok("…each counter's button opens at its own", Channel.opens(both, str(ks[0])) == "Turn Undead" and Channel.opens(both, str(ks[1])) == "Sacred Weapon" and Channel.opens(both, "") == "" and Channel.opens(both, "res:9") == "", ks)
	ok("…a use goes from the right one", Channel.spend(both, "Sacred Weapon") == str(ks[1]) and int(both.resources[0].used) == 1 and Channel.left_of(both, "Sacred Weapon") == 1, both.resources)
	ok("2014: Divine Sense's counter opens at it", Channel.opens(old, str(Channel.pool_of(old, "Divine Sense").key)) == "Divine Sense")
	var bl := func(ch: Dictionary) -> Array: return Bonus.options(ch, Rules.compute(ch)).filter(func(e): return str(e.name) == "Divine Sense")
	ok("a bonus action in 2024 only", bl.call(pal(5)).size() == 1 and bl.call(pal(5))[0].kind == "sense" and bl.call(old).is_empty(), bl.call(pal(5)))

# ---------- Sacred Weapon ----------

func _lit() -> void:
	var p := pal(5)
	ok("2024: a melee weapon; 2014: any", Oath.weapons(p).map(func(w): return w.name) == ["Longsword", "Mace"] and Oath.weapons(pal(5, "2014")).size() == 3, Oath.weapons(p))
	var was := int(atk(p, "Longsword").toHit)
	var mace := int(atk(p, "Mace").toHit)
	var key := Oath.light(p, "w-longsword")
	ok("Charisma on its attack rolls, not the other's", key != "" and int(atk(p, "Longsword").toHit) == was + 3 and int(atk(p, "Mace").toHit) == mace and str(atk(p, "Longsword").sacred) == key and not atk(p, "Mace").has("sacred"), atk(p, "Longsword"))
	ok("…not on its damage", str(atk(p, "Longsword").damage) == str(atk(pal(5), "Longsword").damage), atk(p, "Longsword").damage)
	ok("2024: not magical by it", atk(p, "Longsword").stuff == "plain", atk(p, "Longsword"))
	ok("its words", ItemPlay.text_of(p, ItemPlay.lit(p, {"id": "w-longsword"})).begins_with("Your Longsword: +3 on its attack rolls") and ItemPlay.text_of(p, ItemPlay.lit(p, {"id": "w-longsword"})).contains("radiant"))
	ok("the Light button has it", Walls.gear_lights(p).any(func(l): return l.name == "Sacred Weapon (Longsword)") and not Walls.gear_lights(pal(5)).any(func(l): return str(l.name).contains("Sacred")))
	Oath.light(p, "w-mace")
	ok("another lit: the first goes out", ItemPlay.lit(p, {"id": "w-longsword"}).is_empty() and int(atk(p, "Mace").toHit) == mace + 3 and int(atk(p, "Longsword").toHit) == was)
	Play.set_condition(p, "Unconscious", true)
	ok("2024: unconscious, it's still lit", not ItemPlay.lit(p, {"id": "w-mace"}).is_empty())
	p.items = p.items.filter(func(i): return str(i.id) != "w-mace")
	ItemPlay.prune(p, "")
	ok("not carried any more: over", ItemPlay.records(p).is_empty(), ItemPlay.records(p))
	var weak := pal(5, "2024", ["Sacred Weapon"], {"abilities": {"str": {"base": 16}, "cha": {"base": 8}}})
	was = int(atk(weak, "Longsword").toHit)
	Oath.light(weak, "w-longsword")
	ok("a Charisma of 8: still +1", int(atk(weak, "Longsword").toHit) == was + 1)
	# 2014.
	var o := pal(5, "2014", DEVOTION)
	ok("2014: not magical until it's lit", atk(o, "Longsword").stuff == "plain")
	Oath.light(o, "w-longsword", "f1", 2)
	ok("…magical while it is, for ten rounds", atk(o, "Longsword").stuff == "magic" and int(ItemPlay.records(o)[0].rounds) == 10 and ItemPlay.time_line(o, ItemPlay.records(o)[0], "f1", 5) == "7 rounds left", ItemPlay.time_line(o, ItemPlay.records(o)[0], "f1", 5))
	Oath.light(o, "w-mace", "f1", 2)
	ok("…a second one doesn't put it out", ItemPlay.records(o).size() == 2)
	ItemPlay.prune(o, "f1", 11)
	ok("…lit through round 11", ItemPlay.records(o).size() == 2)
	ItemPlay.prune(o, "f1", 13)
	ok("…and out after its ten rounds", ItemPlay.records(o).is_empty(), ItemPlay.records(o))
	Oath.light(o, "w-longsword", "f1", 2)
	Play.set_condition(o, "Stunned", true)
	ok("2014: Stunned doesn't end it", ItemPlay.records(o).size() == 1)
	Play.set_condition(o, "Stunned", false)
	Play.damage(o, int(Rules.compute(o).hitPoints.current))
	ok("…at 0 hit points it's out", int(Rules.compute(o).hitPoints.current) == 0 and ItemPlay.records(o).is_empty())
	Play.never_down(o)
	ok("…that drop undone (\"never down\"): lit again", ItemPlay.records(o).size() == 1, o.state)
	# 2024's Divine Sense.
	p = pal(5)
	key = Oath.sense(p)
	ok("2024's Divine Sense lasts; 2014's isn't kept", key != "" and ItemPlay.records(p).size() == 1 and Oath.sense(o) == "")
	Play.set_condition(p, "Poisoned", true)
	ok("Poisoned: it goes on", ItemPlay.records(p).size() == 1)
	Play.set_condition(p, "Stunned", true)
	ok("Stunned (Incapacitated): over", ItemPlay.records(p).is_empty())

# ---------- Divine Sense ----------

func _sensing() -> void:
	var me := {"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}
	var toks := [me, tok("i", "Quiet Man", "imp", 10, 4), tok("u", "Unicorn", "unicorn", 11, 10), tok("s", "Bones", "skeleton", 16, 16), tok("g", "Goblin", "goblin", 9, 10), tok("far", "Zombie", "zombie", 30, 10), tok("dead", "Zombie 2", "zombie", 10, 11, {"hp": 0})]
	var f := Oath.sensed(toks, me, 5)
	ok("the three kinds within 60 ft, nearest first, whatever they're called; no goblin, none dead", f.map(func(x): return [x.id, x.kind, x.ft, x.way]) == [["u", "celestial", 5, "east"], ["i", "fiend", 30, "north"], ["s", "undead", 30, "south-east"]], f)
	ok("a paladin with no token on the map: nothing", Oath.sensed(toks, {}, 5).is_empty())
	var t := Oath.told(f, {"i": true})
	ok("told: one they can't see has no name", t == "Divine Sense, within 60 ft:\nUnicorn: celestial, beside you\nA fiend you can't see, 30 ft north\nBones: undead, 30 ft south-east", t)
	ok("…and none at all", Oath.told([]) == "Divine Sense: no celestial, fiend or undead within 60 ft.")
	ok("the question, each year's, and what isn't one", Oath.asked(Oath.question(pal(5))) and Oath.asked(Oath.question(pal(5, "2014"))) and Oath.question(pal(5, "2014")).contains(Oath.COVER) and not Oath.question(pal(5)).contains(Oath.COVER) and not Oath.asked("Is there a fiend here?"))
	var foes := Oath.foes(toks + [tok("npc", "Guide", "guard", 10, 9, {"npc": "ally"})], me, 5, func(id): return id == "g")
	# ("A number of creatures … that you can see", SRD 5.2 p. 55: an NPC too. This said "no friend" until 2026-12-28.)
	ok("Abjure Foes: any creature they see, an NPC marked as one, none hidden", foes.filter(func(x): return not x.npc).map(func(x): return x.id) == ["u", "i", "s", "far"] and foes.filter(func(x): return x.npc).map(func(x): return x.id) == ["npc"], foes)

# ---------- the DM's device ----------

func _the_dm() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var foes := [tok("i", "Imp", "imp", 11, 10), tok("v", "Baron Vane", "vampire-spawn", 11, 11, {"hp": 60, "hp_max": 60}), tok("g", "Goblin", "goblin", 9, 10), tok("s", "Skeleton", "skeleton", 10, 12)]
	_dm_table(net, foes)
	net.sheets["dev1"] = pal(9)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	# Abjure Foes.
	var abjure := func(id: String, dc: int) -> Dictionary:
		var m := Oath.abjure_message(pal(9), "Eri", {"id": id, "name": "Goblin"})
		m.dc = dc
		m["dev"] = "dev1"
		HitCard.player_attack(self, th, m, net)
		return _hits()[-1]
	var s: Dictionary = abjure.call("g", 40)
	var c: Dictionary = Fight._cond_of(Fight.entry(net.fight, "g"), "Frightened")
	ok("Abjure Foes: a failed save, Frightened for a minute, and one of three on its turn", conds(net, "g") == ["Frightened"] and int(c.left) == 10 and c.get("only", false) == true and str(s.how).contains("WIS save"), [c, s])
	abjure.call("s", 40)
	await _frames()
	ok("…the card says how many", _label_with("2 frightened") != null)
	net.fight_op({"op": "cond", "id": "s", "n": "Frightened", "on": false})
	net.fight.cur = "g"
	var said: Array = Reminders.of(net, Fight.entry(net.fight, "g"))
	ok("…its turn says so", said.size() == 1 and str(said[0].short).contains("move, or an action, or a bonus action") and str(said[0].long).contains("Damage ends it"), said)
	net.hurt_token("g", 2, "Mace", "bludgeoning", "h1")
	ok("damage ends it", conds(net, "g").is_empty())
	net.hurt_token("g", -2, "Undo", "", "h1")
	ok("…that hit undone: on again, as it was", conds(net, "g") == ["Frightened"] and Fight._cond_of(Fight.entry(net.fight, "g"), "Frightened").get("only", false) == true, Fight.entry(net.fight, "g"))
	net.fight_op({"op": "cond", "id": "g", "n": "Frightened", "on": false})
	net.fight_op({"op": "cond", "id": "g", "n": "Frightened", "on": true, "left": 3})
	ok("Frightened by something else: nothing of it", Fight._cond_of(Fight.entry(net.fight, "g"), "Frightened").get("only", false) == false, Fight.entry(net.fight, "g"))
	net.fight_op({"op": "cond", "id": "g", "n": "Frightened", "on": false})
	for i in 20:  # (both have −1: a rolled 1 fails even DC 1)
		_cards_gone()
		abjure.call("g", 1)
		abjure.call("s", 1)
		if conds(net, "g").is_empty() and conds(net, "s").is_empty():
			break
		for id in ["g", "s"]:
			net.fight_op({"op": "cond", "id": id, "n": "Frightened", "on": false})
	await _frames()
	ok("a save made: not frightened", conds(net, "g").is_empty() and _label_with("None frightened") != null)
	# Turn the Unholy.
	_cards_gone()
	net.fight.cur = "eri"
	var o := pal(17, "2014", DEVOTION)
	var m := Channel.unholy_message(o, "Eri", ["i"], ["s"])
	ok("Turn the Unholy: the paladin's own DC", int(m.turning.dc) == Oath.dc(o) and m.attack == "Turn the Unholy", m)
	m.turning.dc = 40
	m["dev"] = "dev1"
	HitCard.player_attack(self, th, m, net)
	var hs := _hits()
	ok("…fiends and undead, the hidden one too, not the one left out or the goblin", hs.map(func(x): return x.id) == ["i", "v"], hs.map(func(x): return x.id))
	ok("…turned, and none destroyed even at level 17", conds(net, "i") == ["Turned"] and int(foes[0].hp) == 20, [conds(net, "i"), foes[0].hp])
	await _frames()
	ok("…the card in a word", _label("2 turned") != null)
	for id in ["i", "v"]:
		Fight.entry(net.fight, id)["conds"] = []
	_cards_gone()
	# Divine Sense's note.
	var ask := func(text: String, id := "n1"):
		net._note_in({"id": id, "from_dev": "dev1", "from": "Eri", "to": "dm", "to_name": "the DM", "text": text, "fam": "raven", "at": 0.0, "dm": false}, false)
		await _frames()
	net.notes = []
	await ask.call(Oath.question(pal(9)))
	ok("the note becomes a card with the answer", _name("SenseCard") != null and _name("Sensed_i") != null and _name("Sensed_v") != null and _name("Sensed_s") != null and _name("Sensed_g") == null and net.notes.size() == 1 and net.notes[0].read == true)
	ok("…with what each is", _label_with("Baron Vane · undead · 5 ft") != null)
	tap(_name("Sensed_v"))
	await _frames()
	tap(_name("Tell"))
	await _frames()
	var sent_n: Dictionary = net.notes[-1]
	ok("a tap leaves the Baron out, and Tell sends it to that player only", str(sent_n.to) == "dev1" and str(sent_n.text).begins_with("Divine Sense, within 60 ft:\nImp: fiend, beside you") and not str(sent_n.text).contains("Baron") and str(sent_n.text).contains("Skeleton: undead"), sent_n)
	ok("…and the card goes", _name("SenseCard") == null)
	# A horde: the list scrolls, and a tap keeps it where it was.
	for i in 14:
		net.ch.maps[0].tokens.append(tok("h%d" % i, "Skeleton %d" % (i + 2), "skeleton", 6 + i % 8, 5 + i / 8))
	await ask.call(Oath.question(pal(9)), "n0")
	await _frames()
	var sc: ScrollContainer = _name("Found")
	sc.scroll_vertical = 60
	await _frames()
	var down: int = sc.scroll_vertical
	tap(_name("Sensed_h13"))
	await _frames()
	ok("a horde's list scrolls, and stays there after a tap", down > 0 and _name("Found") != sc and _name("Found").scroll_vertical == down, [down, _name("Found")])
	tap(_name("NotNow"))
	await _frames()
	net.ch.maps[0].tokens = net.ch.maps[0].tokens.filter(func(x): return not str(x.id).begins_with("h"))
	await ask.call(Oath.question(pal(9)), "n2")
	await ask.call(Oath.question(pal(9)), "n3")
	ok("asked twice: one card", root.get_node("HitCards/Box").get_children().filter(func(x): return str(x.get_meta("kind", "")) == "sense").size() == 1)
	var n0: int = net.notes.size()
	tap(_name("NotNow"))
	await _frames()
	ok("\"I'll say it myself\": nothing sent", _name("SenseCard") == null and net.notes.size() == n0)
	net.notes = []
	await ask.call("Is there a fiend here?")
	ok("any other note comes as ever", _name("SenseCard") == null and net.notes.size() == 1 and net.notes[0].read == false, net.notes)
	# 2014: not behind total cover.
	net.host_rec()["walls"] = [Walls.make(Vector2(4, 12), Vector2(17, 12))]
	var walled: Array = Oath.sensed(net.table_tokens(), net.table_token("eri"), 5, Walls.of(net.host_rec()))
	ok("a wall between is known", walled.filter(func(x): return x.wall).map(func(x): return x.id) == ["s"], [Walls.of(net.host_rec()), walled])
	await ask.call(Oath.question(o), "n4")
	tap(_name("Tell"))
	await _frames()
	ok("2014: one behind a wall starts left out", not str(net.notes[-1].text).contains("Skeleton") and str(net.notes[-1].text).contains("Imp"), net.notes[-1])
	await ask.call(Oath.question(pal(9)), "n5")
	tap(_name("Tell"))
	await _frames()
	ok("…2024: told as well", str(net.notes[-1].text).contains("undead, 10 ft south"), net.notes[-1])
	net.ch.maps[0].tokens = net.ch.maps[0].tokens.filter(func(x): return str(x.id) != "eri")
	await ask.call(Oath.question(pal(9)), "n6")
	ok("the paladin has no token: the note itself", _name("SenseCard") == null and net.notes[-1].read == false, net.notes[-1])
	for x in root.find_children("Familiar*", "", true, false):
		x.queue_free()
	mv.queue_free()
	_cards_gone()
	await _frames()

# ---------- the window ----------

func _open_at(ch: Dictionary, first := "") -> Array:
	var got := []
	var run := func(): got.append(await load("res://ui/channel.gd").ask_at(self, Themes.get_theme("obsidian"), ch, first))
	run.call()
	return got

func _at_table(me: Dictionary) -> Node:
	var net = Net.get_net(self)
	net.notes = []
	table_of(net, me)
	var toks: Array = me.maps[0].tokens
	toks[1].merge({"name": "Imp", "art": "imp"}, true)
	toks[2].merge({"name": "Baron Vane", "art": "vampire-spawn"}, true)
	toks[3].merge({"name": "Ogre", "art": "ogre", "c": 8}, true)
	toks.append({"id": "g4", "name": "Skeleton", "art": "skeleton", "c": 5, "r": 8, "hp": 9})
	toks.append({"id": "g5", "name": "Orc", "art": "orc", "c": 25, "r": 5, "hp": 9})
	net._guest_players = [{"id": net.device_id(), "name": "Eri"}, {"id": "dmdev", "name": "DM", "dm": true}]
	net.lock_off = false
	return net

func _the_window() -> void:
	var me := pal(9)
	var net := _at_table(me)
	var got := _open_at(me)
	await _frames()
	ok("Sacred Weapon first, on the first melee weapon", _label("Light the Longsword") != null and _name("Weapon_1") != null and _name("Weapon_2") == null and _label("Channel Divinity") != null and _label("2 of 2 left") != null)
	tap(_name("Weapon_1"))
	await _frames()
	tap(_name("Go"))
	await _frames()
	ok("…what it answers", got == [{"do": "Sacred Weapon", "id": "w-mace", "name": "Mace"}], got)
	got = _open_at(me, "Abjure Foes")
	await _frames()
	var win: Node = root.get_node("ChannelDivinity")
	ok("Abjure Foes: the nearest three picked, one too far greyed", win._picks == ["g1", "g2", "g3"] and _label("Abjure 3 foes") != null and _name("Far_g5") != null and _label("UP TO 3 WITHIN 60 FT") != null, win._picks)
	tap(_name("Foe_g4"))
	await _frames()
	ok("…a fourth swaps the first out", win._picks == ["g2", "g3", "g4"], win._picks)
	for id in ["g2", "g3"]:
		tap(_name("Foe_" + id))
		await _frames()
	ok("…one left: its name", _label("Abjure Skeleton") != null)
	tap(_name("Foe_g4"))
	await _frames()
	tap(_name("Go"))
	await _frames()
	ok("…none picked: it doesn't go", got.is_empty())
	tap(_name("Foe_g1"))
	await _frames()
	tap(_name("Go"))
	await _frames()
	ok("…who it goes to", got.size() == 1 and got[0].foes.map(func(x): return x.id) == ["g1"], got)
	got = _open_at(me, "Divine Sense")
	await _frames()
	ok("Divine Sense opens at itself, with the others beside it", _label("Sense them") != null and _name("Do_SacredWeapon") != null and _label_with("Your DM is asked") != null)
	tap(_name("Cancel"))
	await _frames()
	ok("…Cancel", got == [{"cancel": true}], got)
	# With the action gone, only what isn't an action can go.
	net.turn = {}
	net.my_turn()["action"] = true
	net.my_turn().did.append("Dash")
	got = _open_at(me)
	await _frames()
	ok("the action's gone: it opens at Divine Sense, a bonus action", root.get_node("ChannelDivinity")._do == "Divine Sense", root.get_node("ChannelDivinity")._do)
	tap(_name("Do_AbjureFoes"))
	await _frames()
	tap(_name("Go"))
	await _frames()
	ok("…Abjure Foes says why, and stays", got.is_empty() and root.get_node("ChannelDivinity")._why("Abjure Foes") != "")
	tap(_name("Cancel"))
	await _frames()
	net.turn = {}
	# 2014.
	var o := pal(5, "2014", DEVOTION)
	net = _at_table(o)
	got = _open_at(o, "Turn the Unholy")
	await _frames()
	ok("2014, Turn the Unholy: the known fiend and undead, not the Baron or the ogre", _name("Undead_g1") != null and _name("Undead_g4") != null and _name("Undead_g2") == null and _name("Undead_g3") == null and _label("Turn 2") != null and _name("Do_DivineSense") == null)
	tap(_name("Undead_g4"))
	await _frames()
	tap(_name("Go"))
	await _frames()
	ok("…what it answers", got.size() == 1 and got[0]["do"] == "Turn the Unholy" and got[0].ids == ["g1"] and got[0].out == ["g4"], got)
	got = _open_at(o, "Divine Sense")
	await _frames()
	ok("2014's Divine Sense: the window to itself, its own counter", _label("Divine Sense") != null and _label("4 of 4 left") != null and _name("Do_SacredWeapon") == null and _label("Channel Divinity") == null)
	tap(_name("Cancel"))
	await _frames()

# ---------- the turn's bar ----------

func _the_turn() -> void:
	var me := pal(9)
	var net := _at_table(me)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	await _frames()
	ui._action_list()
	await _frames()
	ok("in the Action list, with what's left", _name("ChannelChip") != null and _label("Channel Divinity · 2 ›") != null and _name("SenseChip") == null)
	ui._close_pop()
	var go := func(first: String) -> Array:
		sent(net)
		ui.channel(first)
		await _frames()
		tap(_name("Go"))
		await _frames(20)
		return sent(net)
	await go.call("Sacred Weapon")
	ok("Sacred Weapon: lit, a use gone, the action still there", ItemPlay.lit(me, {"id": "w-longsword"}).size() > 0 and Channel.left_of(me, "Sacred Weapon") == 1 and net.my_turn().get("action", false) == false and "Sacred Weapon" in net.my_turn().did and net.act_block("attack") == "", net.my_turn())
	me.resources[0].used = 0
	var l: Array = await go.call("Divine Sense")
	var note := l.filter(func(m): return m.get("t") == "note")
	ok("Divine Sense: the DM is asked, in private; the bonus action goes", note.size() == 1 and str(note[0].n.to) == "dm" and Oath.asked(str(note[0].n.text)) and net.my_turn().get("bonus", false) == true and net.my_turn().get("action", false) == false and Channel.left_of(me, "Divine Sense") == 1, [note, net.my_turn()])
	ok("…kept while it lasts", ItemPlay.records(me).filter(func(r): return r.name == "Divine Sense").size() == 1)
	ui._bonus_undo("bonus_undo")
	ok("…Not used after all: all of it back", ItemPlay.records(me).filter(func(r): return r.name == "Divine Sense").is_empty() and Channel.left_of(me, "Divine Sense") == 2, [me.state, net.my_turn()])
	net.turn = {}
	l = await go.call("Abjure Foes")
	var a := attacks_in(l)
	ok("Abjure Foes: one message for each, and the action", a.size() == 3 and a.map(func(x): return x.to_id) == ["g1", "g2", "g3"] and a.all(func(x): return x.save_ab == "wis" and x.cond == ["Frightened"] and x.cond_only and int(x.dc) == Oath.dc(me)) and net.my_turn().action == true, a)
	ok("a use for it", Channel.left_of(me, "Abjure Foes") == 1)
	me.resources[0].used = 2
	net.turn = {}
	ui.channel()
	await _frames()
	ok("none left: no window", not root.has_node("ChannelDivinity"))
	ui.queue_free()
	await _frames()
	# 2014.
	var o := pal(5, "2014", DEVOTION)
	net = _at_table(o)
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(o, "obsidian")
	ui.active = true
	await _frames()
	ui._action_list()
	await _frames()
	ok("2014: Divine Sense beside it, with its own count", _label("Divine Sense · 4 ›") != null and _label("Channel Divinity · 1 ›") != null)
	ui._close_pop()
	sent(net)
	ui.channel("Turn the Unholy")
	await _frames()
	tap(_name("Go"))
	await _frames(20)
	a = attacks_in(sent(net))
	ok("Turn the Unholy goes in one message", a.size() == 1 and a[0].attack == "Turn the Unholy" and a[0].turning.fiends == true and a[0].turning.ids == ["g1", "g4"] and net.my_turn().action == true, a)
	net.turn = {}
	ui.channel("Divine Sense")
	await _frames()
	tap(_name("Go"))
	await _frames(20)
	ok("2014's Divine Sense: an action, its own use, asked with \"not behind total cover\"", sent(net).any(func(m): return m.get("t") == "note" and str(m.n.text).contains("total cover")) and net.my_turn().action == true and int(o.resources[1].used) == 1 and int(o.resources[0].used) == 1 and ItemPlay.records(o).is_empty(), [o.resources, net.my_turn()])
	ui.queue_free()
	await _frames()

# ---------- the sheet ----------

func _the_sheet() -> void:
	var me := pal(9)
	var net := _at_table(me)
	net.lock_off = true
	Oath.light(me, "w-longsword")
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames(12)
	ok("the tag on its attack", root.find_children("SacredTag", "", true, false).size() >= 1 and _label_with("Sacred · 10 min") != null, root.find_children("SacredTag", "", true, false).size())
	# answer: the tap once it asks ("" closes it). The attack it sent, {} for a natural 1.
	var swing := func(n: String, answer: String) -> Dictionary:
		for i in 40:
			sent(net)
			sh.rail_attack(atk(me, n))
			for j in 200:
				await process_frame
				if _label_with("which damage, if it hits?") != null or net._out.size():
					break
			var asked: bool = _label_with("which damage, if it hits?") != null
			if asked:
				if answer != "":
					tap(_up(_label(answer)))
				else:  # closed, as a tap beside it does
					var h: Node = _label_with("which damage, if it hits?")
					while h != null and h.tree_exiting.get_connections().is_empty():
						h = h.get_parent()
					h.queue_free()
				await _frames(20)
			var got := attacks_in(sent(net))
			if got.size():
				return got[0].merged({"asked": asked})
		return {}
	var r: Dictionary = await swing.call("Longsword", "Radiant")
	ok("a swing asks, and Radiant is all of it", r.get("asked", false) and str(r.type) == "radiant", r)
	r = await swing.call("Longsword", "Slashing")
	ok("…or its own", r.get("asked", false) and str(r.type) == "slashing" and str(me.state.sacredLast) == "slashing", r)
	r = await swing.call("Longsword", "")
	ok("…closed: the attack still goes, with its own", r.get("asked", false) and str(r.type) == "slashing", r)
	r = await swing.call("Mace", "")
	ok("the other weapon doesn't ask", r.get("asked", true) == false and str(r.type) == "bludgeoning", r)
	sh.queue_free()
	await _frames()
