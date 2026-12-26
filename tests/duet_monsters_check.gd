# Claude Duet's list of 2026-12-26, the monsters' part: how long what a hit puts on lasts, what a stat block's words ask
# for first (few hit points, Advantage, a line of sight), and who counts as an enemy. Both years. With
# tests/monster_saves_check.gd's table and helpers. Through tests/all.sh (duet_monsters): it needs its own settings. -- OUT_DIR
extends "res://tests/monster_saves_check.gd"

const TurnDue := preload("res://core/turn_due.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const HitBack := preload("res://core/hit_back.gd")
const THESE := 61

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_blocks()
	await _how_long()
	await _in_its_sight()
	await _by_the_dm()
	await _nightmare()
	await _whose_enemy()
	await _trap_on_adamantine()
	await _archer()
	if ran != THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THESE is old)" % [ran, THESE])
		failed += 1
	print("duet_monsters: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the words, and which stat blocks have them ----------

func _blocks() -> void:
	var has := {"its": [], "sight": [], "upto": [], "adv": [], "awake": [], "five": []}
	for y in ["2014", "2024"]:
		for k in _all_of(y):
			var m: Dictionary = _all_of(y)[k]
			if TurnHarm.aura(m).get("awake", false):
				has.awake.append("%s %s" % [y, k])
			for sec in ["actions", "bonus", "legendary"]:
				for a in (m.get(sec, []) if m.get(sec) is Array else []):
					var r := MS.read(a)
					if r.get("till", "") == "its":
						has.its.append("%s %s" % [y, k])
					for w in ["sight", "upto"]:
						if r.has(w):
							has[w].append("%s %s" % [y, k])
					if r.get("five", {}).has("mins"):
						has.five.append("%s %s" % [y, k])
					if MS.put(a).has("adv"):
						has.adv.append("%s %s" % [y, k])
	ok("until the start of its own next turn: 2014's dretch", has.its == ["2014 dretch"], has.its)
	ok("saved again with disadvantage in its sight: 2014's quasit and tarrasque", has.sight == ["2014 quasit", "2014 tarrasque"], has.sight)
	ok("20 hit points or fewer, else the damage: 2024's incubus", has.upto == ["2024 incubus"], has.upto)
	ok("only with Advantage: 2024's darkmantle", has.adv == ["2024 darkmantle"], has.adv)
	ok("an aura that stops while it's Incapacitated: 2024's azer", has.awake == ["2024 azer-sentinel"], has.awake)
	ok("1d10 minutes, by 5 or more: 2014's homunculus", has.five == ["2014 homunculus"], has.five)
	var b := HitBack.burst(_all_of("2014")["dust-mephit"])
	ok("a dust mephit's burst: saved again each turn", MS.read({"name": b.name, "desc": b.desc}).get("again", false) == true, b)
	var ot := MS.put(act("2024", "otyugh", "Bite"))
	ok("2024's otyugh: Poisoned with the bite, no save, till it's taken off", ot.get("conds") == ["Poisoned"] and not ot.has("left") and not ot.has("till") and not ot.has("drain"), ot)
	var fc := MS.read(act("2014", "dretch", "Fetid Cloud"))
	ok("a dretch's cloud in words", MS.time_words(fc) == "until the start of your next turn" and MS.time_words(MS.read(act("2024", "dretch", "Fetid Cloud"))) == "until the end of your next turn", MS.time_words(fc))
	var mins := {}
	for i in 60:
		mins[int(DmCard.save_with(null, {}, act("2014", "homunculus", "Bite")).rec.five.secs)] = true
	ok("a homunculus's minutes are rolled, one to ten", mins.size() > 3 and mins.keys().all(func(s): return s % 60 == 0 and s >= 60 and s <= 600), mins.keys())

# ---------- the player's phone ----------

# A monster's save on this player's phone, failed; on their own turn (an opportunity attack), or on the monster's.
func _fails(id: String, r: Dictionary, mine: bool, more := {}) -> void:
	_fight(cleric(5, "2014"))
	net.ch["maps"] = [{"map": out.path_join("dm.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [{"id": "me", "name": "Eri", "me": true, "c": 5, "r": 5}, {"id": "w1", "name": "Wolf", "art": "wolf", "hp": 11, "c": 8, "r": 5}]}]
	net.shared_file = "dm.png"
	net.fight.list[0].merge(more, true)
	if mine:
		net.fight.cur = "me"
		net._again_key = net._turn_key()
	_bite(id, r)
	await _until_card()
	_card()._finish({"n": 1, "app": true})
	await _frames()

func _next() -> void:
	_sync()
	net.fight_op({"op": "next"})
	net._again_turns()
	_sync()

func _how_long() -> void:
	var ghoul := MS.read(act("2024", "ghoul", "Claw"))
	await _fails("c1", ghoul, true)
	ok("a ghoul's opportunity attack: Paralyzed", conds(net, "me") == ["Paralyzed"] and Play.has_condition(me, "Paralyzed"), conds(net, "me"))
	_next()
	ok("…still, when that turn ends", conds(net, "me") == ["Paralyzed"], conds(net, "me"))
	_next()
	ok("…all through the next one", str(net.fight.cur) == "me" and conds(net, "me") == ["Paralyzed"], [net.fight.cur, conds(net, "me")])
	_next()
	ok("…and over as it ends", conds(net, "me").is_empty(), conds(net, "me"))
	await _fails("c2", ghoul, false)
	_next()
	ok("on the ghoul's own turn: through the next one", conds(net, "me") == ["Paralyzed"], conds(net, "me"))
	_next()
	ok("…and no longer", conds(net, "me").is_empty(), conds(net, "me"))
	# The claw on the ghoul's turn, and the DM went on before the save was rolled.
	_fight(cleric(5, "2014"))
	_bite("c3", ghoul)
	await _until_card()
	net.fight.cur = "me"
	_card()._finish({"n": 1, "app": true})
	await _frames()
	_next()
	ok("…nor when the save was rolled late, on the player's turn", conds(net, "me").is_empty(), conds(net, "me"))
	# The other way round: an opportunity attack on the player's turn, and the DM went on before they rolled.
	_fight(cleric(5, "2014"))
	net.fight.cur = "me"
	_bite("c3b", ghoul)
	await _until_card()
	net.fight.cur = "w1"
	_card()._finish({"n": 1, "app": true})
	await _frames()
	_next()
	ok("…hit on their turn, rolled after it: all through their next one", str(net.fight.cur) == "me" and conds(net, "me") == ["Paralyzed"], [net.fight.cur, conds(net, "me")])
	_next()
	ok("…and over as that one ends", conds(net, "me").is_empty(), conds(net, "me"))
	# A cockatrice the same: "at the end of its next turn" is the turn that has come since.
	_fight(cleric(5, "2014"))
	_bite("c4", MS.read(act("2014", "cockatrice", "Bite")))
	await _until_card()
	net.fight.cur = "me"
	net._again_key = net._turn_key()
	_card()._finish({"n": 1, "app": true})
	await _frames()
	_next()
	ok("a cockatrice's save rolled late: asked again as this turn ends", await _until_card())
	if _card() != null:
		_card()._finish({"n": 20, "app": true})
	await _frames()
	# 2014's dretch.
	var cloud := MS.read(act("2014", "dretch", "Fetid Cloud"))
	await _fails("c5", cloud, true)
	_next()
	ok("a dretch's cloud, saved as the turn starts: Poisoned past its end", conds(net, "me") == ["Poisoned"], [conds(net, "me"), net.my_entry()])
	_next()
	ok("…till the next one starts", str(net.fight.cur) == "me" and conds(net, "me").is_empty(), conds(net, "me"))
	await _fails("c6", cloud, false)
	_next()
	ok("…asked before that turn: all through it", conds(net, "me") == ["Poisoned"], conds(net, "me"))
	_next()
	ok("…and no longer", conds(net, "me").is_empty())
	# A mummy's glare, failed by 5: two conditions of one hit, both timed by its turns.
	await _fails("c7", MS.read(act("2014", "mummy", "Dreadful Glare")), false)
	ok("a mummy's glare by 5 or more: Frightened and Paralyzed", _same(conds(net, "me"), ["Frightened", "Paralyzed"]), [conds(net, "me"), net.my_entry()])
	_next()
	_next()
	ok("…both till the end of the mummy's next turn", _same(conds(net, "me"), ["Frightened", "Paralyzed"]) and str(net.fight.cur) == "w1", conds(net, "me"))
	_next()
	ok("…then neither", conds(net, "me").is_empty(), conds(net, "me"))

func _in_its_sight() -> void:
	var scare := MS.read(act("2014", "quasit", "Scare"))
	var asked := func() -> String:
		var why: Node = _card().find_child("SaveWhy", true, false) if _card() != null else null
		return why.text if why != null else ("" if _card() != null else "no card")
	await _fails("s1", scare, false)
	_next()
	_next()
	await _until_card()
	ok("a quasit in sight: saved again with disadvantage, and it says why", asked.call() == "Wolf is in sight: disadvantage", asked.call())
	_card()._finish({"n": 1, "app": true})
	await _frames()
	net.ch.maps[0]["walls"] = [{"id": "x", "a": [7, 0], "b": [7, 40], "k": "wall"}]
	_next()
	_next()
	await _until_card()
	ok("…behind a wall: an ordinary save", asked.call() == "", [asked.call(), net.Walls.of(net.ch.maps[0])])
	_card()._finish({"n": 1, "app": true})
	await _frames()
	net.ch.maps[0].erase("walls")
	net.ch.maps[0].tokens[1]["hp"] = 0
	_next()
	_next()
	await _until_card()
	ok("…dead: the same", asked.call() == "", asked.call())
	_card()._finish({"n": 20, "app": true})
	await _frames()

# ---------- the DM's device ----------

var mv

func _foes_on(foes: Array, year := "2014", npcs := []) -> void:
	_cards_gone()
	net._dm = ""
	net._told = {}
	net._again_key = ""
	_dm_table(net, foes)
	net.ch.maps[0]["npcs"] = npcs
	net.sheets["dev1"] = cleric(5, year)
	net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}}  # (her token stays on the map)
	if mv != null:
		mv.queue_free()
	mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()

func _t(id: String) -> Dictionary:
	return mv._tokens().filter(func(x): return str(x.get("id", "")) == id)[0]

func _by_the_dm() -> void:
	await _foes_on([tok("w", "Darkmantle", "darkmantle", 11, 10, {"target": "eri"})])
	var crush := act("2024", "darkmantle", "Crush")
	ok("2024's darkmantle without Advantage: no Blinded", DmCard.save_with(mv, {"mode": 0}, crush).is_empty() and DmCard.save_with(mv, {"mode": -1}, crush).is_empty(), DmCard.save_with(mv, {"mode": 0}, crush))
	ok("…with it: Blinded", DmCard.save_with(mv, {"mode": 1}, crush).get("put", {}).get("conds") == ["Blinded"], DmCard.save_with(mv, {"mode": 1}, crush))
	# A giant's rock on its target's own turn (readied): no save, the condition with the hit.
	var goes := DmCard.save_with(mv, {}, act("2024", "hill-giant", "Trash Lob"))
	net.fight.cur = "eri"
	DmCard._put_on(net, _t("w"), goes.put, "eri", "g1")
	net.fight_op({"op": "next"})
	ok("a hill giant's Trash Lob on their own turn: Poisoned past its end", "Poisoned" in conds(net, "eri"), conds(net, "eri"))
	net.fight.cur = "eri"
	net.fight_op({"op": "next"})
	ok("…to the end of the next", not "Poisoned" in conds(net, "eri"), conds(net, "eri"))
	DmCard._put_on(net, _t("w"), MS.put(act("2024", "storm-giant", "Thunderbolt")), "eri", "g2")
	ok("a storm giant's Thunderbolt: Blinded and Deafened, both", _same(conds(net, "eri"), ["Blinded", "Deafened"]), conds(net, "eri"))
	net.fight_op({"op": "cond", "id": "eri", "n": "Blinded", "on": false, "uid": "g2", "undo": true})
	net.fight_op({"op": "cond", "id": "eri", "n": "Deafened", "on": false, "uid": "g2", "undo": true})
	ok("…both taken back", conds(net, "eri").is_empty() and not Fight.entry(net.fight, "eri").has("mast"), Fight.entry(net.fight, "eri"))
	# An azer's aura.
	await _foes_on([tok("az", "Azer", "azer-sentinel", 11, 10)], "2024")
	net.fight.cur = "az"
	var due := func() -> int: return TurnDue.rows(net).filter(func(r): return r.kind == "area").size()
	ok("2024's azer: its Fire Aura is due", due.call() == 1, TurnDue.rows(net))
	for c in ["Incapacitated", "Stunned"]:
		Fight.set_cond(net.fight, "az", c, true)
		ok("…not while it's %s" % c, due.call() == 0, TurnDue.rows(net))
		Fight.set_cond(net.fight, "az", c, false)
	_t("az")["art"] = "salamander"
	Fight.set_cond(net.fight, "az", "Stunned", true)
	ok("…a stunned salamander's goes on: its words don't say so", due.call() == 1, TurnDue.rows(net))

func _nightmare() -> void:
	await _foes_on([tok("in", "Incubus", "incubus", 11, 10, {"target": "eri"})], "2024")
	var a := act("2024", "incubus", "Nightmare")
	var rec := MS.read(a)
	var send := {"attack": "Nightmare", "dmg": 18, "type": "psychic", "by": {"psychic": 18}, "dc": true, "dc_n": 15, "dc_ab": "WIS", "half": false, "to": "Eri", "to_dev": "dev1", "to_id": "eri", "rec": rec, "where": MS.where(a)}
	var hp := int(Rules.compute(net.sheets.dev1).hitPoints.current)
	var ask := func() -> Dictionary:
		var state := {"target": "Eri", "target_dev": "dev1", "send": send.duplicate(true)}
		DmCard._ask(mv, _t("in"), state, "dev1")
		return net.log_entry(str(state.asked[0].id))
	var e: Dictionary = ask.call()
	ok("Nightmare at more than 20 HP: 18 psychic, no sleep", int(e.dmg) == 18 and str(e.get("cond_fail", "")) == "" and not e.has("rider"), [hp, e])
	net.sheets.dev1.state["damage"] = hp - 21
	ok("…at 21 too", int((ask.call() as Dictionary).dmg) == 18)
	net.sheets.dev1.state["damage"] = hp - 20
	e = ask.call()
	ok("…at 20: Unconscious for an hour, no damage", int(e.dmg) == 0 and e.save_only == true and str(e.cond_fail) == "Unconscious" and e.rider.conds == ["Unconscious"] and int(e.cond_secs) == 3600 and e.rider.get("wake", false), e)
	ok("the DM's card says which", str(DmCard._power_lines(mv.t, rec)).contains("unconscious for 1 hour with 20 HP or fewer, else the damage"), DmCard._power_lines(mv.t, rec))
	# The DM's own "Failed".
	for low in [true, false]:
		net.sheets.dev1.state["damage"] = hp - 20 if low else 0
		Fight.entry(net.fight, "eri")["conds"] = []
		var state := {"target": "Eri", "target_dev": "dev1", "send": send.duplicate(true)}
		var row: Control = DmCard._send_row(mv, _t("in"), state)
		root.add_child(row)
		_press(row, "Failed: send 18 ›")
		var h: Dictionary = net.log_entry(str(state.get("sent", "")))
		ok("Failed by the DM at %s: %s" % [["more", "20 HP"][int(low)], ["the damage", "asleep"][int(low)]], int(h.get("dmg", -1)) == (0 if low else 18) and ("Unconscious" in conds(net, "eri")) == low, [h, conds(net, "eri")])
		row.queue_free()

func _whose_enemy() -> void:
	var npcs := [{"id": "np1", "name": "Tam", "key": "commoner", "ed": "2014", "mood": "friendly"}]
	await _foes_on([tok("t", "Tam", "scout", 11, 10, {"npc": "np1", "ed": "2014"}), tok("g", "Goblin", "goblin", 10, 11, {"ed": "2014"}), tok("k", "Kobold", "kobold", 30, 30, {"ed": "2014"})], "2014", npcs)
	var came := []
	net.attack_came.connect(func(r): came.append(str(r.to_id)))
	var burn := func(id: String) -> Array:
		came.clear()
		net._attack_ui({"id": net.new_id(), "dev": "dev1", "who": "Eri", "attack": "Holy Nimbus", "to": id, "to_id": id, "dmg": 10, "type": "radiant", "save": false, "nofx": true})
		return came
	ok("Holy Nimbus: a goblin burns", (await burn.call("g")) == ["g"], came)
	ok("…a friendly NPC doesn't", (await burn.call("t")) == [], came)
	npcs[0].mood = "indifferent"
	ok("…nor an indifferent one", (await burn.call("t")) == [], came)
	npcs[0].mood = "hostile"
	ok("…a hostile one does", (await burn.call("t")) == ["t"], came)
	_cards_gone()
	# Who shoots with an enemy beside them, on the DM's card.
	var bow := act("2014", "scout", "Longbow")
	var near := func(id: String) -> bool: return str(DmCard.adv_rules(mv, _t(id), Monsters.of(_t(id)), bow).get("dis", [])).contains("within 5 ft")
	npcs[0].mood = "friendly"
	_t("t")["target"] = "k"
	_t("g")["r"] = 30
	ok("a friendly scout beside Eri shoots as ever", not near.call("t"))
	_t("g").merge({"c": 12, "r": 10, "target": "eri"}, true)
	ok("…with a goblin beside him at disadvantage", near.call("t"))
	ok("…and so does the goblin, beside him", near.call("g"))
	_t("g")["hp"] = 0
	ok("…not with the goblin dead", not near.call("t"))
	npcs[0].mood = "hostile"
	ok("a hostile scout beside Eri: at disadvantage", near.call("t"))
	mv.queue_free()
	mv = null
	await _frames()

func _trap_on_adamantine() -> void:
	net.fight = {}
	var plate := {"id": "ad", "name": "Adamantine Armor (Plate)", "equipped": true, "quantity": 1, "armor": {"type": "heavy", "ac": 18}}
	var hh = load("res://ui/hurt_heal.gd").open(self, Themes.get_theme("obsidian"), net)
	await _frames()
	hh._names = {"p1": "Holt"}
	hh._hit = 8
	for on in [true, false]:
		net.sheets["p1"] = hero("Fighter", 5, [plate] if on else [], "2014")
		net.combat_log = []
		for i in 300:
			hh._amt.text = "d1 piercing"  # (1, and 2 on a critical hit)
			hh._attack(["p1"], "Poison Darts")
		var crits: int = net.combat_log.filter(func(e): return e.get("crit", false) == true or int(e.get("dmg", 0)) > 1).size()
		ok("a trap's 20 on %s: %s" % [["plain skin", "Adamantine Armor"][int(on)], ["critical", "a normal hit"][int(on)]], (crits == 0) == on, crits)
	hh.queue_free()
	await _frames()

# ---------- the player's own bow ----------

func _archer() -> void:
	var c := hero("Fighter", 5, [weapon("Longbow", "1d8", "Piercing", ["Ammunition"], {"attack": "ranged", "range": 150, "longRange": 600})], "2014")
	c["maps"] = [{"map": out.path_join("dm.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [{"id": "eri", "name": "Eri", "me": true, "target": "g1", "c": 10, "r": 10},
		{"id": "g1", "name": "Grik", "art": "goblin", "ed": "2014", "hp": 7, "c": 20, "r": 10}, {"id": "t", "name": "Tam", "art": "commoner", "ed": "2014", "hp": 4, "npc": "np1", "c": 11, "r": 10}]}]
	net.ch = c
	net.shared_file = "dm.png"
	net._dm = "dmdev"
	net.fight = fight3()
	net.fight.cur = "eri"
	net.fight.list[0].dev = Net.device_id()
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var dis := func() -> Array: return sh._target_fx(atk(c, "Longbow").merged({"opp": true})).get("dis", [])
	var tam: Dictionary = c.maps[0].tokens[2]
	ok("an NPC beside the archer: no disadvantage", dis.call() == [], dis.call())
	tam["target"] = "g1"
	ok("…nor one going for the goblin", dis.call() == [], dis.call())
	tam["target"] = "eri"
	ok("…one going for the party is an enemy", str(dis.call()).contains("Tam is within 5 ft"), dis.call())
	tam["target"] = ""
	tam.erase("npc")
	ok("…a monster is one anyway", str(dis.call()).contains("Tam is within 5 ft"), dis.call())
	sh.queue_free()
	await _frames()
