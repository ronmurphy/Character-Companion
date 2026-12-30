# The second reader's list of 2026-12-29, the character's part: Find Steed's steed (its own saves, its paladin's aura, its
# opportunity attack, its slam's bonus, a mastiff's Bite, a tired rider, a word when it's too small), then subclasses missed,
# slots, once-a-day spells and gear. Both years. Through tests/all.sh (duet30_char): its own settings. -- OUT_DIR
extends "res://tests/ride_check.gd"

const SaveEdge := preload("res://core/save_edge.gd")
const AfterHit := preload("res://core/after_hit.gd")
const OppCard := preload("res://ui/opp_card.gd")
const DUET := 46

func _run() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_block()
	for y in ["2014", "2024"]:
		await _aura(y)
		await _loose(y)
		await _tired(y)
	_slam()
	_bite()
	await _bitten()
	_small()
	if ran != DUET:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUET is old)" % [ran, DUET])
		failed += 1
	print("duet30_char: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the steed ----------

func _steed_tok(y: String, art: String) -> Dictionary:
	return {"id": "sd1", "name": "Otherworldly Steed (Fey)" if y == "2024" else "%s (Fey steed)" % art.capitalize(), "of": "d1", "steed": true, "art": art, "hp": 25, "hp_max": 25, "ac": 12, "c": 3, "r": 3}

# Its saves: 2024's one stat block for every look, 2014's animal with an Intelligence of 6 at the least.
func _block() -> void:
	for look in ["camel", "dire-wolf", "elk", "warhorse"]:
		var st := Monsters.of(_steed_tok("2024", look))
		var b := ["dex", "con", "wis", "str", "int", "cha"].map(func(a): return Monsters.save_bonus(st, a))
		ok("2024 steed, a %s's look: the steed's own saves" % look, b == [1, 2, 1, 4, -2, -1], b)
	var elk := Monsters.of(_steed_tok("2014", "elk"))
	ok("2014 elk steed: Intelligence 6, the rest the elk's", int(elk.abilities[3]) == 6 and Monsters.save_bonus(elk, "int") == -2 and Monsters.save_bonus(elk, "str") == 3, elk.get("abilities"))
	ok("…a wild elk keeps its 2", int(Monsters.stats("elk", "2014").abilities[3]) == 2)
	for y in ["2014", "2024"]:
		var made := Steed.make(hero("Paladin", 5, [], y), "elk", "Fey", 2, 6)
		var st := Monsters.of(_steed_tok(y, "elk").merged({"name": made.name}, true))
		ok(y + ": a cast one's name tells its year", Monsters.save_bonus(st, "dex") == (1 if y == "2024" else 0) and int(st.abilities[3]) == 6, [made.name, st.get("abilities")])

func _aura(y: String) -> void:
	await _paladin(y)
	_my_tok()["aura"] = [3, 10, ["Frightened"]]
	var got := SaveEdge.aura_on(net, _its_tok())
	ok(y + ": its paladin's Aura of Protection is on the steed's saves", got == 3, got)
	ok(y + ": …Aura of Courage too", "Frightened" in str(Monsters.now(net, _its_tok()).get("cond_immune", "")), Monsters.now(net, _its_tok()).get("cond_immune"))
	_its_tok().c = int(_my_tok().c) + 9
	ok(y + ": …45 ft away: neither", SaveEdge.aura_on(net, _its_tok()) == 0 and not "Frightened" in str(Monsters.now(net, _its_tok()).get("cond_immune", "")))
	await _player_done()

# Nobody on it: a reaction of its own, asked on its player's device, with its own attacks.
func _loose(y: String) -> void:
	await _paladin(y)
	var its := _its_tok()
	its.merge({"c": 8, "r": 5, "reacts": true}, true)
	_my_tok().merge({"c": 2, "r": 5}, true)
	var wolf: Dictionary = me.maps[0].tokens[1]
	wolf.merge({"c": 9, "r": 5}, true)
	var left := func() -> Array:
		var stop: Dictionary = Opp.leaving(net, me.maps[0], wolf, Vector2i(9, 5), Vector2i(12, 5), {"mon": true}).stop
		return U.ag(stop, "foes").map(func(f): return [str(f.foe.id), str(f.dev)])
	ok(y + ": a wolf leaves a riderless steed's reach: its player is asked", left.call() == [["sd1", net.my_id()]], left.call())
	its.erase("reacts")
	ok(y + ": …with an older app on their phone, nobody is", left.call().is_empty(), left.call())
	its["reacts"] = true
	_my_tok().merge({"c": 8, "r": 5}, true)
	ok(y + ": …ridden, it's not the steed that's asked", not left.call().any(func(x): return x[0] == "sd1"), left.call())
	_my_tok().merge({"c": 2, "r": 5}, true)
	its["hp"] = 0
	ok(y + ": …nor at 0 hit points", left.call().is_empty())
	its["hp"] = 25
	its.erase("reacts")
	net.summon_put("sd1", "Steed", 8, 5, "", {"steed": true, "art": "warhorse", "hp": 25, "hp_max": 25, "ac": 12})
	ok(y + ": …put on the map by this app: it can be asked", _its_tok().get("reacts") == true, _its_tok())
	# The player's card. Their own reaction is another matter.
	var q := {"id": "o1", "mover": "Wolf", "mover_id": "w1", "foe": "Steed", "foe_id": "sd1", "from_dev": "dmdev", "at": [9, 5]}
	net.reaction_used = true
	var c = OppCard.open(self, net, q.duplicate(true))
	await _frames(2)
	var all := " ".join(_labels(c).map(func(l): return str(l.text))) if c != null else ""
	ok(y + ": its card: the steed's reach, its reaction, its attack", c != null and "your steed's reach" in all and "Its reaction" in all and ("Otherworldly Slam" if y == "2024" else "Hooves") in all, all)
	if c != null:
		c._answer(false)
	await _frames(2)
	Steed.react(net, true)
	var r2 = OppCard.open(self, net, q.duplicate(true).merged({"id": "o2"}, true))
	ok(y + ": …used this round: not asked", r2 == null)
	if r2 != null:
		r2._answer(false)
	_my_turn()
	ok(y + ": …back on their next turn", not Steed.reacted(net))
	Steed.ride(me, true)
	var r3 = OppCard.open(self, net, q.duplicate(true).merged({"id": "o3"}, true))
	ok(y + ": …ridden: not asked", r3 == null)
	if r3 != null:
		r3._answer(false)
	await _player_done()

# A rider worn out (2014's Exhaustion 5: speed 0) still gets carried; a held one doesn't.
func _tired(y: String) -> void:
	await _paladin(y, true)
	Play.set_exhaustion(me, 5)
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.role = "guest"
	net._dm = "dmdev"
	net.map_in = true
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	var wide = load("res://ui/map_view.gd").new().setup(me, ui.t)
	root.add_child(wide)
	var up = load("res://ui/table_map.gd").new()
	up.t = ui.t
	root.add_child(up)
	await _frames()
	up._start(net, false)
	ok(y + ": Exhaustion 5, riding: the steed's 60 ft, on both maps", [_left(), wide.my_feet_left(true)] == [60, 60] and "60 ft left" in up._pic.banner, [_left(), wide.my_feet_left(true), up._pic.banner])
	Play.set_condition(me, "Grappled", true)
	up._start(net, false)
	ok(y + ": …held: neither goes", [_left(), wide.my_feet_left(true)] == [0, 0] and up._pic.banner == "Grappled: you can't move", [_left(), wide.my_feet_left(true), up._pic.banner])
	wide.queue_free()
	up.queue_free()
	net.role = "host"
	Play.set_condition(me, "Grappled", false)
	Steed.ride(me, false)
	if y == "2014":
		ok("2014: …off it, their own speed is 0", Steed.stuck(me) == "Exhaustion 5", Steed.stuck(me))
	await _player_done()

# 2024: "Bonus equals your spell attack modifier": today's, and the paladin's own.
func _slam() -> void:
	var ch := hero("Paladin", 5, [], "2024")
	Steed.start(ch, Steed.make(ch, "elk", "Fey", 2, 5), "sd1")
	var cast := [{"className": "Paladin", "attack": 7}, {"className": "Sorcerer", "attack": 9}]
	ok("2024: the slam goes by the paladin's spell attack as it is now", Steed.attacks(ch, cast).map(func(a): return int(a.hit)) == [7], Steed.attacks(ch, cast))
	ok("…not a paladin's (Magical Secrets): the best there is", Steed.spell_hit(cast.slice(1)) == 9 and Steed.spell_hit([], 5) == 5)

# 2014: what a form's attack says besides its damage.
func _bite() -> void:
	var ch := hero("Paladin", 5, [], "2014")
	Steed.start(ch, Steed.make(ch, "mastiff", "Fey", 2, 5), "sd1")
	Steed.of(ch).attacks = [{"name": "Bite", "hit": 3, "dice": "1d6+1", "type": "piercing"}]  # an older build's
	var a: Dictionary = Steed.attacks(ch, [])[0]
	ok("2014 mastiff: its Bite says the save", int(a.get("dc", 0)) == 11 and "STR save, DC 11" in Steed.attack_line(a) and "Prone" in Steed.attack_line(a), a)
	Steed.start(ch, Steed.make(ch, "elk", "Fey", 2, 5), "sd1")
	var h: Array = Steed.attacks(ch, []).filter(func(x): return x.name == "Hooves")
	ok("2014 elk: its Hooves, at a Prone creature only", h.size() == 1 and "Prone creature only" in Steed.attack_line(h[0]), Steed.attacks(ch, []))

# …and the DM's card is told to ask for it.
func _bitten() -> void:
	await _paladin("2014")
	Steed.start(me, Steed.make(me, "mastiff", "Fey", 2, 5), "sd1")
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.role = "guest"
	net._dm = "dmdev"
	net.aim_my_token("w1")
	var got := {}
	for i in 40:  # (till it isn't a 1)
		net._out.clear()
		mv.steed_attack(Steed.attacks(me, [])[0], true)
		await _frames(3)
		var l := attacks_in(sent(net))
		if l.size() and l[0].get("after") is Dictionary:
			got = l[0].after
			break
	ok("2014 mastiff: the hit sent to the DM carries the save", U.ag(got, "do").map(func(x): return [x.get("p"), int(x.get("dc", 0))]) == [["Bite", 11]], got)
	ok("…a Strength save, and Prone when it fails", AfterHit.SAVE.Bite == "str" and AfterHit.COND.get("Bite") == "Prone")
	net.role = "host"
	await _player_done()

# The owner's word, 2026-12-30: too small a form is said, never refused.
func _small() -> void:
	var ch := hero("Paladin", 5, [], "2014")
	ch.identity["size"] = "Medium"
	ok("2014, Medium: a mastiff is too small to ride, a warhorse isn't", Steed.small(ch, "mastiff") == "mastiff" and Steed.small(ch, "warhorse") == "", [Steed.small(ch, "mastiff"), Steed.small(ch, "warhorse")])
	ch.identity["size"] = "Small"
	ok("…a Small rider's fits", Steed.small(ch, "mastiff") == "", Steed.small(ch, "mastiff"))
	ok("…2024's is Large, whatever it looks like", Steed.small(hero("Paladin", 5, [], "2024"), "mastiff") == "")
