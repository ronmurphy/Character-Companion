# Claude Duet's list of 2027-01-02, the fight's part: a reaction spell with the reaction spent, Blur against blindsight, Spirit
# Guardians behind a wall, a home-made monster's spells at a 2024 table, which attacks reach the one leaving, a Rage kept by a
# foe's save, Knock Out and its own hit's later dice, the off hand's weapon, Cleave after True Strike, and four small ones.
# With tests/monster_zones_check.gd's table and helpers. Through tests/all.sh (duet02_fight): its own settings. -- OUT_DIR
extends "res://tests/monster_zones_check.gd"

const Opp := preload("res://core/opp.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const OppCard := preload("res://ui/opp_card.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const DUETS := 152

var sh = null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _reaction()
	await _blur()
	await _guardians()
	await _home_made()
	await _dm_reach()
	await _my_reach()
	await _rage()
	await _knocked_out()
	await _other_hand()
	await _true_cleave()
	await _natural_one()
	await _hushed_bard()
	await _pounce()
	await _crawl()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		failed += 1
	print("duet02_fight: %d failed" % failed)
	quit(1 if failed else 0)

# A player's phone at the DM's table, on the goblin's turn.
func _seat_on(c: Dictionary) -> void:
	me = c
	table_of(net, c)
	net.lock_off = false
	net.fight.cur = "g1"
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}]
	net.reaction_used = false
	sh = _sheet_for(c)
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(c, "obsidian")
	ui.active = true
	ui.net = net
	await _frames(6)

func _seat_off() -> void:
	sh.queue_free()
	ui.queue_free()
	for l in _labels(root).filter(func(x): return str(x.text).contains("casting?")):  # (Counterspell's own window, still up)
		var n: Node = l
		while n.get_parent() != root:
			n = n.get_parent()
		n.queue_free()
	net.fight = {}
	net.role = ""
	net._guest_players = []
	net.reaction_used = false
	await _frames()

static func _spells(names: Array, y: String) -> Array:
	return names.map(func(n): return SrdSpells.find(n, y).duplicate(true).merged({"source": "Wizard", "ability": "int", "prepared": true, "alwaysPrepared": false, "usesSlot": int(SrdSpells.find(n, y).level) > 0, "uses": null}, true))

func _pressed(text: String) -> bool:
	var l := _label(text)
	if l != null:
		tap(_up(l))
	await _frames(8)
	return l != null

# ---------- 1: "you can't take another one until the start of your next turn" ----------

func _reaction() -> void:
	for y in ["2014", "2024"]:
		await _seat_on(hero("Wizard", 9, [], y, {"spells": _spells(["Shield", "Counterspell", "Feather Fall"], y),
			"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 3, "max": 3, "used": 0}]}}))
		var used := func() -> Array: return me.spellSlots.standard.map(func(x): return int(x.used))
		sh._cast(1, 3)
		await _frames(8)
		ok(y + " Counterspell, the reaction still there: whose spell it is, at once", _label_with("your reaction is used") == null and _label_with("casting?") != null, _labels(root).map(func(l): return l.text).slice(-8))
		await _seat_off()
		await _seat_on(me.merged({"state": {}}, true))
		net.use_reaction(true)
		for x in [["Counterspell", 1, 3], ["Feather Fall", 2, 1], ["Shield", 0, 1]]:
			sh._cast(x[1], x[2])
			await _frames(8)
			ok("%s %s, the reaction spent: a word first" % [y, x[0]], _label("%s · your reaction is used" % x[0]) != null)
			await _pressed("Not now")
			ok("…Not now: no slot gone, nothing else asked", used.call() == [0, 0] and _label_with("casting?") == null and _label_with("your reaction is used") == null, used.call())
		sh._cast(1, 3)
		await _frames(8)
		await _pressed("Cast anyway")
		ok("…Counterspell, Cast anyway: on to whose spell it is", _label_with("casting?") != null)
		await _seat_off()
		await _seat_on(me.merged({"state": {}}, true))
		net.use_reaction(true)
		sh._cast(0, 1)
		await _frames(8)
		await _pressed("Cast anyway")
		ok("…Shield, Cast anyway: cast, its slot gone", used.call() == [1, 0] and net.reaction_spent(), used.call())
		await _seat_off()

# ---------- 4: Blur, "with blindsight … with truesight" ----------

func _vs_blurred(art: String, c: int, spell := "Blur") -> void:
	await _foes([["m", art.capitalize(), art, {"ed": "2014", "c": 20, "r": 20, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": c, "r": 20}]])
	var h := hero("Wizard", 9, [], "2014")
	ItemPlay.add_spell(h, {"name": spell, "from": ""})
	net.sheets = {"dev2": h}
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}

func _against(a := {}) -> String:
	var st := Monsters.of(_tok("m"))
	return str(DmCard.adv_rules(mv, _tok("m"), st, a if a.size() else st.actions.filter(func(x): return x.has("hit") and str(x.get("desc", "")).begins_with("Melee"))[0]).get("dis", []))

func _blur() -> void:
	await _vs_blurred("ogre", 22)
	ok("an ogre at a Blurred Holt: disadvantage", _against().contains("Blur"), _against())
	await _dm_done()
	await _vs_blurred("adult-red-dragon", 23)
	ok("…a red dragon, blindsight 60 ft: none", not _against().contains("Blur"), _against())
	Fight.set_cond(net.fight, "m", "Blinded", true)
	ok("…Blinded, its blindsight still has him", not _against().contains("Blur"), _against())
	Fight.set_cond(net.fight, "m", "Blinded", false)
	await _dm_done()
	await _vs_blurred("adult-red-dragon", 39)
	var rock := {"name": "Rock", "desc": "Ranged Weapon Attack: +5 to hit, range 200/400 ft., one target.", "hit": 5}
	ok("…from 85 ft off, past it: disadvantage", _against(rock).contains("Blur"), _against(rock))
	ok("…its bite walks up to him first: none", not _against().contains("Blur"), _against())
	await _dm_done()
	await _vs_blurred("glabrezu", 23)
	ok("a glabrezu, truesight 120 ft: none", not _against().contains("Blur"), _against())
	Fight.set_cond(net.fight, "m", "Blinded", true)
	ok("…Blinded, truesight sees nothing", _against().contains("Blur"), _against())
	await _dm_done()
	await _vs_blurred("adult-red-dragon", 23, "Foresight")
	ok("Foresight has no such exception", _against().contains("Foresight"), _against())
	await _dm_done()

# ---------- 10: Spirit Guardians, "no unblocked straight line … isn't included" ----------

func _guardians() -> void:
	await _foes([["g1", "Goblin", "goblin", {"c": 12, "r": 10}]])
	net.combat_log.append({"k": "fx", "fx": "aura", "dev": net.my_id(), "auras": [{"kind": "spirits", "name": "Spirit Guardians", "feet": 15, "dt": "radiant"}]})
	ok("a goblin 10 ft from the cleric: in their Spirit Guardians, half its speed", net.spirits_on(_tok("g1")) == [net.my_id()] and mv.slowed_ft(_tok("g1"), 30) == 15, net.spirits_on(_tok("g1")))
	for x in [["a wall", {"k": "wall"}, true], ["a shut door", {"k": "door"}, true], ["an open one", {"k": "door", "open": true}, false], ["a window", {"k": "window"}, false]]:
		mv.current()["walls"] = [(x[1] as Dictionary).merged({"a": [12.0, 0.0], "b": [12.0, 30.0]})]
		ok("…behind %s: %s" % [x[0], "not reached" if x[2] else "in it still"], net.spirits_on(_tok("g1")).is_empty() == x[2] and mv.slowed_ft(_tok("g1"), 30) == (0 if x[2] else 15), net.spirits_on(_tok("g1")))
	mv.current()["walls"] = []
	await _dm_done()

# ---------- 11: the DM's own monsters, for both years ----------

func _home_made() -> void:
	var was: String = Edition.lock
	Monsters.dir = out.path_join("mons")
	DirAccess.make_dir_recursive_absolute(Monsters.dir)
	var f := FileAccess.open(Monsters.dir.path_join("monsters.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"monsters": {"my-priest": Monsters.stats("priest", "2014").merged({"name": "My Priest"}, true), "my-dragon": Monsters.stats("adult-red-dragon", "2024").merged({"name": "My Dragon"}, true), "my-green": Monsters.stats("adult-green-dragon", "2024").merged({"name": "My Green"}, true)}}))
	f.close()
	Monsters.forget()
	for y in ["2014", "2024"]:
		Edition.lock = y
		for ed in ["", y]:
			await _foes([["p", "My Priest", "my-priest", {"ed": ed, "c": 12, "r": 10}]])
			ok("%s: a home-made priest%s has no year of its own, its spells have the table's" % [y, "" if ed == "" else ", put down in it"], Monsters.year_of(_tok("p")) == "" and Monsters.cast_year(_tok("p")) == y, [Monsters.year_of(_tok("p")), Monsters.cast_year(_tok("p"))])
			_to("p")
			ok("…it casts Spirit Guardians", await _cast("p", "Spirit Guardians, level 3"))
			net._mon_aura_at = -9999
			net._mon_aura_tick()
			ok("…with its ring, and Eri in it at half speed", net.mon_auras(_tok("p")).size() == 1 and net.spirits_on(_tok("eri")) == ["m:p"], net.mon_auras(_tok("p")))
			_to("eri")
			if y == "2024":
				_next()
			ok("…and it asks again as her turn %s" % ("starts" if y == "2014" else "ends"), _zone().size() >= 1, _lines())
			await _dm_done()
	ok("a token put down in 2014 keeps 2014's at a 2024 table", Monsters.cast_year({"art": "my-priest", "ed": "2014"}) == "2014")
	ok("…and no swap is offered for a home-made one", Monsters.swap_list([{"art": "my-priest", "ed": "2014"}], "2024").is_empty())
	# Legendary actions: a spell's own words by the year, its next ray, and what taking it back says.
	await _foes([["v", "My Green", "my-green", {"ed": "", "c": 20, "r": 20, "target": "eri"}]])
	var green: Control = DmCard._legendary(mv, _tok("v"), Monsters.of(_tok("v")), DmCard._state(mv, _tok("v")))
	ok("a home-made green dragon's row: 2024's Mind Spike", green.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains("their place is known to it")), green.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
	green.free()
	await _dm_done()
	await _foes([["d", "My Dragon", "my-dragon", {"ed": "", "c": 20, "r": 20, "target": "eri"}]])
	var st := Monsters.of(_tok("d"))
	var rays: Dictionary = st.legendary.filter(func(a): return str(a.name) == "Fiery Rays")[0]
	var box: Control = DmCard._legendary(mv, _tok("d"), st, DmCard._state(mv, _tok("d")))
	var seen: Array = box.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	box.free()
	ok("…a home-made dragon's legendary row says its spell, by the table's year", seen.any(func(l): return l == "Scorching Ray, level 2 · +12 to hit, 3 rays · 2d6 fire"), seen)
	await DmCard.leg_use(mv, _tok("d"), st, rays, DmCard._state(mv, _tok("d")))
	seen = (DmCard._state(mv, _tok("d")).get("lines", []) as Array).map(func(l): return str(l[0]))
	ok("…and casts it: a d20 at Eri, one action gone", "Scorching Ray → Eri" in seen and seen.any(func(l): return l.contains("d20 (")) and int(Fight.entry(net.fight, "d").get("leg", 0)) == 1, seen)
	ok("…in 2024's words", seen.any(func(l): return l.contains("You hurl three fiery rays")), seen)
	box = DmCard._legendary(mv, _tok("d"), st, DmCard._state(mv, _tok("d")))
	ok("…its next ray there to roll", box.find_children("*", "Label", true, false).any(func(l): return str(l.text).to_lower().contains("next ray (2 left)")), box.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
	ok("…Take it back: a Counterspell gives the slot back in 2024", box.find_children("*", "Control", true, false).any(func(c): return str(c.tooltip_text).contains("or a Counterspell stopped it")))
	tap(box.find_child("NextRay", true, false))
	await _frames(20)
	seen = (DmCard._state(mv, _tok("d")).get("lines", []) as Array).map(func(l): return str(l[0]))
	ok("…and rolls: no second action gone", "Scorching Ray → Eri" in seen and seen.any(func(l): return l.contains("d20 (")) and int(Fight.entry(net.fight, "d").get("leg", 0)) == 1, seen)
	box.free()
	await _dm_done()
	Monsters.dir = ""
	Monsters.forget()
	Edition.lock = was

# ---------- M1: "right before the creature leaves your reach" ----------

func _card_rows(q: Dictionary) -> Array:
	var card = OppCard.new()
	card.net = net
	card.q = q
	card.t = Themes.get_theme("obsidian")
	var rows: Array = card._rows(self)
	card.free()
	return rows.map(func(r): return str(r[0]))

func _dm_reach() -> void:
	await _foes([["d", "Red Dragon", "adult-red-dragon", {"ed": "2014", "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 30, "r": 20}],
		["s", "Holt's steed", "", {"owner": "", "of": "dev2", "steed": true, "size": "Large", "c": 30, "r": 20}]])
	var q := {"foe_id": "d", "mover_id": "holt", "mover": "Holt"}
	for x in [[25, ["Tail"]], [24, ["Bite", "Tail"]], [23, ["Bite", "Claw", "Tail"]]]:
		ok("leaving a red dragon from %d ft off: %s" % [(x[0] - 22) * 5, ", ".join(x[1])], _card_rows(q.merged({"at": [x[0], 20]})) == x[1], _card_rows(q.merged({"at": [x[0], 20]})))
	ok("…an older app doesn't say from where: all of them", _card_rows(q) == ["Bite", "Claw", "Tail"], _card_rows(q))
	# The same through the question itself: from core/opp.gd leaving.
	var toks: Array = mv.current().tokens
	var went: Dictionary = Opp.leaving(net, mv.current(), _tok("holt").merged({"c": 25, "r": 20}, true), Vector2i(25, 20), Vector2i(27, 20), {"mine": true})
	var f: Dictionary = went.stop.get("foes", [{}])[0]
	ok("…asked as he goes from 15 ft to 20", f.get("at") == Vector2i(25, 20) and str(f.foe.id) == "d" and toks.size() == 4, went)
	# A rider goes by the steed under them: its near edge is what leaves.
	var ride := q.merged({"at": [18, 20], "steed_id": "s", "steed": "Holt's steed"})
	_tok("d").c = 21
	ok("on a Large steed, leaving the other way: from its near edge", _card_rows(ride) == ["Bite", "Tail"], _card_rows(ride))
	ok("…the steed gone meanwhile: from his own", _card_rows(ride.merged({"steed_id": "x"}, true)) == ["Tail"], _card_rows(ride.merged({"steed_id": "x"}, true)))
	await _dm_done()
	await _foes([["v", "Vampire Spawn", "wraith", {"ed": "2014", "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 21, "r": 20}]])
	net.ch.maps[0].grid["feet"] = 10
	ok("squares of 10 ft: a 5-ft reach has the next one", _card_rows({"foe_id": "v", "mover_id": "holt", "at": [21, 20]}).size() == 1, _card_rows({"foe_id": "v", "mover_id": "holt", "at": [21, 20]}))
	await _dm_done()

func _my_reach() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		for n in ["Glaive", "Dagger", "Longbow"]:
			var it: Dictionary = load("res://core/srd_items.gd").find(n, y)
			it["equipped"] = true
			Play.add_item(c, it)
		await _seat_on(c)
		c.maps[0].tokens[1].c = 12
		var q := {"foe_id": "eri", "mover_id": "g1", "mover": "Goblin"}
		ok(y + ": a goblin leaves from 10 ft off: the glaive only", _card_rows(q.merged({"at": [7, 5]})) == ["Glaive"], _card_rows(q.merged({"at": [7, 5]})))
		var near := _card_rows(q.merged({"at": [6, 5]}))
		ok("…from beside you: the dagger and your fist too", "Glaive" in near and "Dagger" in near and "Unarmed Strike" in near and not "Longbow" in near, near)
		ok("…an older app's question: the same", _card_rows(q) == near, _card_rows(q))
		await _seat_off()

# ---------- M2: "Force an enemy to make a saving throw" ----------

func _rage() -> void:
	for y in ["2014", "2024"]:
		await _seat_on(hero("Barbarian", 14, [], y, {"features": [{"name": "Intimidating Presence"}, {"name": "Rage"}], "abilities": {"str": {"base": 18}, "dex": {"base": 14}, "con": {"base": 12}, "cha": {"base": 14}},
			"resources": [{"id": "r0", "name": "Rage", "max": 4, "used": 1, "reset": "long"}] + ([{"id": "r1", "name": "Intimidating Presence", "max": 1, "used": 0, "reset": "long"}] if y == "2024" else [])}))
		var kept := func() -> String: return str(Play._state(me).get("rageKept", ""))
		_my_turn()
		Effects.set_on(me, "Rage", true)
		for there in [false, true]:  # the DM's device away: nobody saves
			me.state.erase("rageKept")
			for r in me.resources:
				r.used = 0
			net.turn = {}
			net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true, "away": not there}] if there else []
			net._dm = "dmdev" if there else ""
			sent(net)
			ui.dread()
			await _frames()
			tap(root.find_child("Go", true, false))
			await _frames()
			var n := attacks_in(sent(net)).size()
			ok("%s Intimidating Presence, %s: %s" % [y, "sent to the DM" if there else "no DM's device", "the Rage goes on" if there and y == "2024" else "it doesn't keep a Rage"], (n > 0) == there and kept.call() == ("attack" if there and y == "2024" else ""), [n, kept.call()])
		if y == "2024":
			ui._bonus_undo()
			ok("…not used after all: nor was the Rage kept", kept.call() == "", kept.call())
			me.resources[1].used = 0
			net.turn = {}
			ui.dread()
			await _frames()
			tap(root.find_child("Go", true, false))
			await _frames()
			net.turn_use("attack")
			ui._bonus_undo()
			ok("…with a swing since: that keeps it", kept.call() == "attack", kept.call())
		await _seat_off()
	# A barbarian with a level of cleric or paladin.
	for x in [["Cleric", "Turn Undead"], ["Cleric", "Divine Spark"], ["Paladin", "Abjure Foes"]]:
		var c := hero("Barbarian", 5, [], "2024", {"features": [{"name": "Rage"}, {"name": "Channel Divinity"}, {"name": x[1]}], "abilities": {"str": {"base": 18}, "dex": {"base": 14}, "con": {"base": 12}, "wis": {"base": 14}, "cha": {"base": 14}},
			"resources": [{"id": "r0", "name": "Rage", "max": 3, "used": 0, "reset": "long"}, {"id": "cd", "name": "Channel Divinity", "max": 2, "used": 0, "reset": "short"}]})
		c.classes.append({"name": x[0], "level": 2 if x[0] == "Cleric" else 9, "hitDie": 8})
		await _seat_on(c)
		c.maps[0].tokens[1].merge({"art": "skeleton", "name": "Skeleton"}, true)
		_my_turn()
		Effects.set_on(me, "Rage", true)
		for none in [true, false]:
			me.state.erase("rageKept")
			net.turn = {}
			c.maps[0].tokens[1].c = 25 if none else 6  # (out of Turn Undead's reach)
			for tk in c.maps[0].tokens.slice(1):  # (Abjure Foes lists them from any distance, as long as they're up)
				tk["hp"] = 0 if none else 20
			sent(net)
			ui.channel(x[1])
			await _frames()
			var win = root.get_node_or_null("ChannelDivinity")
			if win == null:
				ok("%s's window" % x[1], false)
				continue
			if x[1] == "Divine Spark":  # on yourself it heals
				var at: int = win._targets.find_custom(func(z): return (str(z.get("id", "")) == "g1") != none)
				win._pick_spark(at)
				win._fill()
			tap(root.find_child("Go", true, false))
			await _frames(20)
			if is_instance_valid(win) and not win.is_queued_for_deletion():
				win.queue_free()
				await _frames()
			ok("%s with %s: %s" % [x[1], ("nobody in it" if x[1] != "Divine Spark" else "healing") if none else "a foe asked to save", "a Rage isn't kept" if none else "the Rage goes on"], str(me.state.get("rageKept", "")) == ("" if none else "attack"), [me.state, net.my_turn()])
		await _seat_off()

# ---------- M3: "the effect occurs immediately after the attack's damage is dealt" ----------

func _knocked_out() -> void:
	await _foes([["og", "Ogre", "ogre", {"ac": 11, "hp": 300, "hp_max": 300}], ["r", "Rogue", "", {"dev": "dev1", "owner": "dev1", "c": 12, "r": 10}]])
	net.sheets = {"dev1": hero("Rogue", 14)}
	var hit := func(m: Dictionary) -> void:
		HitCard.player_attack(self, Themes.get_theme("obsidian"), JSON.parse_string(JSON.stringify({"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true, "ed": "2024", "type": "fire"}.merged(m, true))), net)
	var out_cold := func() -> bool: return _has_cond("og", "Unconscious")
	for on in ["a", "b"]:  # its dice's own message, or the swing's card (a hit that had no dice to roll)
		if on == "a":
			hit.call({"attack": "Rapier", "roll": 25, "dmg": 8, "log": "L0" + on})
			hit.call({"attack": "Sneak Attack", "dmg": 3, "log": "sn" + on, "rides": "L0" + on, "after": {"on": "", "do": [{"p": "Knock", "dc": 40, "y24": true}]}})
		else:
			hit.call({"attack": "Rapier", "roll": 25, "dmg": 8, "log": "L0" + on, "after": {"on": "", "do": [{"p": "Knock", "dc": 40, "y24": true}]}})
		ok("Knock Out: the save failed, out cold", out_cold.call(), Fight.entry(net.fight, "og"))
		hit.call({"attack": "Fire's Burn", "dmg": 7, "log": "g1" + on, "rides": "L0" + on})
		ok("…Fire's Burn of the same hit: still out", out_cold.call() and int(_tok("og").hp) < 290, _tok("og").hp)
		hit.call({"attack": "Poison", "dmg": 9, "log": "p1" + on, "rides": "L0" + on, "save": true, "save_ab": "con", "dc": 40, "half": true})
		ok("…the poison on that blade, with a save of its own: still out", out_cold.call())
		hit.call({"attack": "Dagger", "roll": 25, "dmg": 4, "log": "L1" + on})
		ok("…another hit wakes it", not out_cold.call())
		hit.call({"attack": "Rapier", "roll": 25, "dmg": 8, "log": "L2" + on})
		hit.call({"attack": "Sneak Attack", "dmg": 3, "log": "sn2" + on, "rides": "L2" + on, "after": {"on": "", "do": [{"p": "Knock", "dc": 40, "y24": true}]}})
		hit.call({"attack": "Fire's Burn", "dmg": 7, "log": "g0" + on, "rides": "L1" + on})
		ok("…the dice of another hit wake it too", not out_cold.call())
		hit.call({"attack": "Sneak Attack", "dmg": 3, "log": "sn3" + on, "rides": "L2" + on, "after": {"on": "", "do": [{"p": "Knock", "dc": 40, "y24": true}]}})
		hit.call({"attack": "Fire's Burn", "dmg": 7, "log": "g2" + on})
		ok("…and an older app's, which don't say whose they are", not out_cold.call())
		for r in root.get_children():
			if r.name.begins_with("HitCards"):
				r.free()
	await _dm_done()

# ---------- M4: "a different Light weapon" ----------

func _other_hand() -> void:
	const WORD := "this one is with a different light weapon"
	for y in ["2014", "2024"]:
		for two in [false, true]:
			var d := weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light"], {})
			d.quantity = 2 if two else 1
			await _seat_on(hero("Rogue", 5, [d, weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])], y))
			var row := func() -> Dictionary: return ui._bonus_opts().filter(func(x): return str(x.kind) == "offhand")[0]
			_my_turn()
			ok("%s, %s: nothing said before a swing" % [y, "two daggers and a shortsword" if two else "a dagger and a shortsword"], not str(row.call().note).contains(WORD), row.call().note)
			await sh.rail_attack(atk(me, "Dagger"))
			ok("…the dagger swung: %s" % ("nothing, there's another" if two else "a word"), str(row.call().note).contains("You attacked with your Dagger: " + WORD) != two and row.call().ok != false, row.call().note)
			if y == "2024":
				ok("…and no promise of Nick with that one", str(row.call().note).contains("Nick: with your Dagger") == two and row.call().has("nick"), row.call())
			ui._offhand_list(row.call())
			await _frames()
			ok("…its button is there all the same%s" % ("" if two else ", under the word"), root.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains("Dagger · ")) and (_label_with(WORD) != null) != two)
			ui._close_pop()
			var older: Dictionary = net.my_turn().duplicate(true)
			if not two:
				net.my_turn().erase("light_with")
				ok("…a turn an older app kept: as before", not str(row.call().note).contains(WORD), row.call().note)
				net.swung(atk(me, "Dagger"))
				ok("…nor after a second swing, with the first one not known", not str(row.call().note).contains(WORD), row.call().note)
				net.turn.merge(older, true)
			net.swung(atk(me, "Shortsword"))
			ok("…the shortsword swung too: either may follow", not str(row.call().note).contains(WORD), row.call().note)
			await _seat_off()

# ---------- M5: "If you hit a creature with a melee attack roll using this weapon" ----------

func _true_cleave() -> void:
	var c := hero("Fighter", 5, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])], "2024", {"abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 20}},
		"spells": _spells(["True Strike"], "2024")})
	await _seat_on(c)
	net.lock_off = true
	_my_turn()
	var strike := func() -> void:
		for i in 40:
			seed(1000 + i)
			net.turn = {}
			sh._cast(0, -1)
			for k in 60:
				await process_frame
				if _label("Slashing") != null or _label("Radiant") != null or not net._out.is_empty():
					break
			await _pressed("Slashing")
			if attacks_in(sent(net)).size():
				return
	await strike.call()
	ok("True Strike with a greataxe: Cleave waits for the DM's word", sh._cleave_wait.size() == 1, sh._cleave_wait)
	if sh._cleave_wait.size() == 1:
		var w: Dictionary = sh._cleave_wait[0].a
		ok("…with the axe's own attack: Strength, and none of the spell's dice", int(w.toHit) == int(atk(c, "Greataxe").toHit) and not str(w).contains("True Strike"), w)
	net._log_merge({"id": "t1", "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6})
	net.combat_changed.emit()
	await _frames(8)
	ok("…it hit: who else?", _label("Cleave · who else?") != null)
	var cl := []
	for i in 40:
		seed(50 + i)
		sent(net)
		await _pressed("Grik")
		for k in 30:  # (a natural 1 sends nothing)
			cl += attacks_in(sent(net))
			await process_frame
		if cl.size():
			break
		sh._cleaved = ""
		await strike.call()
		net._log_merge({"id": "t2-%d" % i, "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6})
		net.combat_changed.emit()
		await _frames(8)
	ok("…at Grik: 1d12 and no more", cl.size() == 1 and str(cl[0].to_id) == "g2" and str(cl[0].attack) == "Greataxe (Cleave)" and int(cl[0].dmg) <= 24 and not str(cl[0].rolls).contains("True Strike"), cl)
	ok("…and it doesn't go on from there", sh._cleave_wait.is_empty(), sh._cleave_wait)
	await _seat_off()

# ---------- M7a: "the next attack roll made by another creature" ----------

func _natural_one() -> void:
	await _seat_on(hero("Fighter", 5, [weapon("Longbow", "1d8", "Piercing", [], {"attack": "ranged", "range": 150, "longRange": 600})], "2024"))
	_my_turn()
	var on := func() -> Array: return Fight.mast_by(Fight.entry(net.fight, "g1"), "Sunder")
	var h: Array = await sh._hit_roll(5, "Longbow", atk(me, "Longbow"))
	Fight.mast_put(net.fight, "g1", {"p": "Sunder", "by": "eri", "name": "Eri", "uid": "s0"})
	sent(net)
	sh._nat1_said("Longbow", h)
	ok("your own Sundering Blow isn't for your roll", on.call() == ["Eri"] and not str(sent(net)).contains("mastery_used"), on.call())
	net.fight.list.filter(func(e): return e.id == "g1")[0].erase("mast")
	Fight.mast_put(net.fight, "g1", {"p": "Sunder", "by": "holt", "name": "Holt", "uid": "s1"})
	sh._nat1_said("Longbow", h)
	var ops: Array = sent(net).filter(func(m): return m.get("t") == "fight_op" and m.op.op == "mastery_used").map(func(m): return m.op)
	ok("a natural 1 on a friend's Sundered goblin: the +5 is used, here and for the table", on.call().is_empty() and ops.size() == 1 and ops[0].p == "Sunder" and ops[0].id == "g1" and ops[0].by == "holt", ops)
	await _seat_off()
	# …on the DM's device, as that message comes in.
	await _foes([["g1", "Goblin", "goblin", {"ac": 30}], ["eri1", "Eri", "", {"dev": "dev1", "owner": "dev1", "c": 12, "r": 10}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 13, "r": 10}]])
	net.sheets = {"dev1": hero("Fighter", 5), "dev2": hero("Barbarian", 17)}
	net.peers = {1: {"tcp": null, "out": [], "device": "dev1", "name": "Eri", "char": "Eri", "state": "in"}, 2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}
	Fight.mast_put(net.fight, "g1", {"p": "Sunder", "by": "holt", "name": "Holt", "uid": "s1"})
	var op: Dictionary = ops[0] if ops.size() else {"op": "mastery_used", "id": "g1", "p": "Sunder", "by": "holt"}
	net._fight_apply("nobody", op)
	ok("…from someone not in the fight: no", on.call() == ["Holt"], on.call())
	net._fight_apply("dev1", op)
	ok("…from Eri's phone: gone for everyone", on.call().is_empty(), on.call())
	for dev in ["dev2", "dev1"]:  # a greatsword's natural 1 comes to the DM: Graze
		Fight.entry(net.fight, "g1").erase("mast")
		Fight.mast_put(net.fight, "g1", {"p": "Sunder", "by": "holt", "name": "Holt", "uid": "s2"})
		HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": dev, "to_id": "g1", "nofx": true, "ed": "2024", "attack": "Greatsword", "roll": 6, "dmg": 0, "type": "slashing", "log": "gz" + dev, "nat1": true, "mastery": {"p": "Graze", "mod": 3, "dc": 14}}, net)
		ok("…a natural 1 with Graze, %s: %s" % [["the barbarian's own", "it stays"] if dev == "dev2" else ["Eri's", "used"]][0], on.call().is_empty() == (dev == "dev1"), on.call())
	await _dm_done()

# ---------- M7b: "if you are incapacitated or silenced" ----------

func _hushed_bard() -> void:
	for y in ["2014", "2024"]:
		await _seat_on(hero("Bard", 7, [], y, {"features": [{"name": "Countercharm"}]}))
		_my_turn()
		net.charm_on(true)
		var all: int = 14 if y == "2014" else 24
		ok(y + "'s Countercharm is on", net.my_charm() == all, net.my_charm())
		me.state["hushed"] = true
		ok("…in a Silence: %s" % ("over" if y == "2014" else "still theirs, its words name none"), net.my_charm() == (0 if y == "2014" else all), net.my_charm())
		me.state.erase("hushed")
		ok("…out of it again: %s" % ("it doesn't come back" if y == "2014" else "as it was"), net.my_charm() == (0 if y == "2014" else all), net.my_charm())
		await _seat_off()

# ---------- M7c: a crawl costs one foot more for each, off its turn too ----------

func _pounce() -> void:
	for down in [false, true]:
		await _foes([["d", "Red Dragon", "adult-red-dragon", {"ed": "2024", "c": 5, "r": 20, "target": "eri"}]])
		_go("eri", 25, 20)
		if down:
			Fight.set_cond(net.fight, "d", "Prone", true)
		var st := Monsters.of(_tok("d"))
		await DmCard.leg_use(mv, _tok("d"), st, st.legendary.filter(func(a): return str(a.name) == "Pounce")[0], DmCard._state(mv, _tok("d")))
		ok("a dragon's Pounce%s: %d ft" % [", Prone" if down else "", 10 if down else 20], int(_tok("d").c) == (7 if down else 9), _tok("d").c)
		ok("…the DM's own drag off its turn still counts nothing", mv.step_cost(_tok("d")) == 1)
		await _dm_done()

# ---------- M7d: on its feet ----------

func _crawl() -> void:
	for x in [["giant-owl", "2014", 1, 12], ["giant-owl", "2024", 1, 12], ["adult-red-dragon", "2014", 8, 16], ["ghost", "2014", 8, 8], ["giant-sea-horse", "2014", 8, 8]]:
		await _foes([["m", "It", x[0], {"ed": x[1], "c": 20, "r": 20}]])
		_to("m")
		ok("%s %s: %d squares a turn" % [x[1], x[0], x[3]], mv.speed_squares(_tok("m")) == x[3], mv.speed_squares(_tok("m")))
		Fight.set_cond(net.fight, "m", "Prone", true)
		ok("…Prone, by its feet: %d" % x[2], mv.speed_squares(_tok("m")) == x[2], mv.speed_squares(_tok("m")))
		ok("…and it can get up", mv.stand_up(_tok("m")) and not _has_cond("m", "Prone") and mv.spare_squares(_tok("m")) < x[3], [mv.stand_squares(_tok("m")), mv.spare_squares(_tok("m"))])
		await _dm_done()
