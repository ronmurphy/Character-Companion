# A turn's ways that the SRD read found missing (docs/srd/09-combat.md, 11-conditions-glossary.md, 2026-12-25): a
# held player's action to get free, knocking a creature out, a readied spell and a readied move.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (turn_ways): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Grapple := preload("res://core/grapple.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 92

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _escape(net)
	await _knock(net)
	await _ready_spell(net)
	await _ready_move(net)
	await _charm(net)
	await _fear(net)
	await _two(net)
	await _stable(net)
	await _give(net)
	await _action_names(net)
	await _door(net)
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("turn_ways: %d failed" % failed)
	quit(1 if failed else 0)

# The DM's device: Eri (a player's, dev1) and two creatures.
func _dm_table(net, sheet := {}) -> Dictionary:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [
		{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 10},
		{"id": "g2", "name": "Grik", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 14},
		{"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net._dm = ""
	net.dm = ""
	net.turn = {}
	net.combat_log = []
	net.sheets["dev1"] = sheet if sheet.size() else hero()
	net.fight = fight3()
	return rec.tokens[0]

func _conds(net, id: String) -> Array:
	return Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n))

func _escape(net) -> void:
	var croc := {"art": "crocodile", "ed": "2014"}
	ok("a crocodile's escape DC, 2014 and 2024", Grapple.escape_dc(Monsters.of(croc), "2014") == 12 and Grapple.escape_dc(Monsters.of(croc.merged({"ed": "2024"}, true)), "2024") == 12,
		[Grapple.escape_dc(Monsters.of(croc), "2014"), Grapple.escape_dc(Monsters.of(croc.merged({"ed": "2024"}, true)), "2024")])
	ok("a goblin's: a contest in 2014, 8 + STR + proficiency in 2024", Grapple.escape_dc({"abilities": [16, 10], "prof": 3}, "2014") == 0 and Grapple.escape_dc({"abilities": [16, 10], "prof": 3}, "2024") == 14 and Grapple.escape_dc({"abilities": [8, 10], "prof": 2}, "2024") == 9)
	ok("an attack that grapples and gives no DC: 10 + Athletics", Grapple.escape_dc({"abilities": [16, 10], "actions": [{"desc": "The target is grappled."}]}, "2014") == 13)
	ok("a mimic's glue, 2014 (a trait) and 2024", Grapple.escape_dc(Monsters.of({"art": "mimic", "ed": "2014"}), "2014") == 13 and Grapple.hold_words(Monsters.of({"art": "mimic", "ed": "2024"})).contains("to escape this grapple have Disadvantage"))
	# The DM's device settles it.
	var g1 := _dm_table(net)
	g1.art = "crocodile"
	var held := func(): net._fight_apply(net.device_id(), {"op": "cond", "id": "eri", "n": "Grappled", "on": true, "left": -1, "who": "g1"})
	var tries := func(tot: int) -> Dictionary:
		var e := {"id": net.new_id(), "k": "fight", "text": "Eri tries", "dev": "dev1", "free": {"id": "eri", "ab": "Athletics", "tot": tot}, "at": Time.get_unix_time_from_system()}
		net._log_merge(e)
		return net.log_entry(str(e.id))
	held.call()
	net._fight_apply(net.device_id(), {"op": "cond", "id": "eri", "n": "Restrained", "on": true, "left": -1, "who": "g1"})
	var l: Dictionary = tries.call(11)
	ok("11 against DC 12: still held, said", l.get("won") == false and str(l.text).contains("still held") and "Grappled" in _conds(net, "eri"), l)
	l = tries.call(12)
	ok("12: free, and no longer Restrained by the same bite; no DC in the players' line", l.get("won") == true and _conds(net, "eri").is_empty() and not str(l.text).contains("DC"), [l, _conds(net, "eri")])
	g1.art = "goblin"
	held.call()
	ok("2014's contest with a goblin: 40 beats its roll, -10 doesn't", tries.call(-10).get("won") == false and "Grappled" in _conds(net, "eri") and tries.call(40).get("won") == true and _conds(net, "eri").is_empty())
	net._fight_apply(net.device_id(), {"op": "cond", "id": "eri", "n": "Grappled", "on": true, "left": -1})
	l = tries.call(30)
	ok("nobody knows who holds them: the DM says", not l.has("won") and "Grappled" in _conds(net, "eri") and str(net.alert.text).contains("take Grappled off"), l)
	# The player's side.
	var powerful := {"features": [{"name": "Powerful Build"}]}
	ok("Powerful Build: advantage in 2024 only", Grapple.escape_adv(hero("Fighter", 5, [], "2024", powerful)) == ["Powerful Build"] and Grapple.escape_adv(hero("Fighter", 5, [], "2014", powerful)).is_empty())
	var me := hero("Fighter", 5, [], "2024", powerful)
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(me)
	tu.net = net
	tu.active = true
	await _frames()
	tu._action_list()
	await _frames()
	ok("not held: no such chip", root.find_children("EscapeChip", "", true, false).is_empty())
	tu._close_pop()
	await _frames()
	Play.set_condition(me, "Grappled", true)
	net.my_turn()
	tu._action_list()
	await _frames()
	var chip := root.find_children("EscapeChip", "", true, false)
	ok("held: \"Escape the grapple\" in the Action list", chip.size() == 1, [net.in_fight(), tu.ch == me, Play.has_condition(tu.ch, "Grappled"), tu._sheet(), _labels(root).map(func(x): return x.text).slice(-25)])
	tap(chip[0])
	await _frames()
	ok("…Athletics or Acrobatics, with their bonus", _label_with("Athletics +") != null and _label_with("Acrobatics +") != null, _labels(root).map(func(x): return x.text).slice(-12))
	tap(_up(_label_with("Athletics +")))
	await _frames(6)
	var said: Array = net.combat_log.filter(func(e): return e.get("free") is Dictionary)
	ok("…rolled, the action used, the line sent", said.size() == 1 and str(said[0].free.id) == "eri" and str(said[0].free.ab) == "Athletics" and net.turn.action == true and int(net.turn.rolls) == 1, [said, net.turn])
	net._log_merge({"id": str(said[0].id), "won": true, "text": "free"})
	ok("…the DM's answer shows here", _label_with("You're free") != null)
	tu.queue_free()
	sh.queue_free()
	Play.set_condition(me, "Grappled", false)
	await _frames()

# ---------- knocking a creature out ----------

func _knock(net) -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	for y in ["2014", "2024"]:
		var g1 := _dm_table(net, hero("Fighter", 5, [], y))
		g1.hp = 4
		var hit := func(more := {}) -> Dictionary:
			for c in (root.get_node("HitCards/Box").get_children() if root.has_node("HitCards/Box") else []):
				c.free()
			HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Longsword", "dmg": 9, "type": "slashing", "roll": 30, "nofx": true}.merged(more, true), net)
			return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
		var btn := func() -> Array: return root.get_node("HitCards").find_children("KoCall", "", true, false).filter(func(n): return not n.is_queued_for_deletion())
		var s: Dictionary = hit.call()
		ok("%s: a goblin brought to 0 in melee: the card offers it" % y, int(g1.hp) == 0 and btn.call().size() == 1 and _conds(net, "g1").is_empty(), [g1, btn.call()])
		tap(btn.call()[0])
		ok("…knocked out: %s, Unconscious, and History says so" % ("at 0" if y == "2014" else "at 1 hit point"), int(g1.hp) == (0 if y == "2014" else 1) and "Unconscious" in _conds(net, "g1") and str(net.log_entry(str(s.log_id)).fort).contains("knocked out"), [g1.hp, _conds(net, "g1"), net.log_entry(str(s.log_id))])
		await _frames()
		tap(btn.call()[0])
		ok("…\"It dies\" after all", int(g1.hp) == 0 and _conds(net, "g1").is_empty() and str(net.log_entry(str(s.log_id)).fort) == "", [g1.hp, _conds(net, "g1")])
		await _frames()
		tap(btn.call()[0])
		HitCard.knocked_watch(net)
		var still := "Unconscious" in _conds(net, "g1")
		g1.hp = 5
		HitCard.knocked_watch(net)
		ok("…it stays out until it regains hit points", still and not "Unconscious" in _conds(net, "g1"), [still, _conds(net, "g1")])
	# From afar: no such choice.
	var g := _dm_table(net)
	g.hp = 4
	g.c = 20
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Longbow", "dmg": 9, "type": "piercing", "roll": 30, "nofx": true}, net)
	ok("an arrow from 50 ft kills it", int(g.hp) == 0 and HitCard._ko_word(net, root.get_node("HitCards/Box").get_child(-1).get_meta("s")) == "")
	# The token's own card, for damage taken off by hand.
	g = _dm_table(net)
	g.hp = 0
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var sw: Control = load("res://ui/dm_card.gd")._down_switch(mv, g)
	root.add_child(sw)
	await _frames(1)
	tap(_up(_label("Knocked out, not dead")))
	ok("the token's card has it too, by the table's year", HitCard.knocked(net, "g1") and int(g.hp) == (1 if Monsters.table_year() == "2024" else 0), [g.hp, _conds(net, "g1")])
	sw.queue_free()
	mv.queue_free()
	await _frames()

# ---------- a readied spell and a readied move ----------

# The player's strip and sheet at the table, their turn in round 2.
func _strip(net, me: Dictionary) -> Array:
	table_of(net, me)
	net.fight.cur = "eri"
	net.reaction_used = false
	net.lock_off = false
	net.my_turn()
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(me)
	tu.net = net
	tu.active = true
	await _frames()
	return [sh, tu]

func _ready_spell(net) -> void:
	var ball := {"name": "Fireball", "level": 3, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "save": "dex", "range": {"origin": "Ranged", "feet": 150, "aoeType": "Sphere", "aoeValue": 20}, "damage": {"dice": "8d6", "type": "fire"}, "description": "A bright streak."}
	var hold := {"name": "Hold Person", "level": 2, "castingTime": "1 Action", "prepared": true, "concentration": true, "source": "Wizard", "save": "wis", "range": {"origin": "Ranged", "feet": 60}, "description": "Choose a humanoid."}
	var bolt := {"name": "Fire Bolt", "level": 0, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "attack": "ranged", "range": {"origin": "Ranged", "feet": 120}, "damage": {"dice": "1d10", "type": "fire"}, "description": "A mote of fire."}
	for y in ["2014", "2024"]:
		var me: Dictionary = hero("Wizard", 5, [], y, {"spells": [ball, hold, bolt].duplicate(true), "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 1}]}})
		var st: Array = await _strip(net, me)
		var sh = st[0]
		var tu = st[1]
		var used := func(lv: int) -> int: return int(me.spellSlots.standard[lv - 1].used)
		Play.concentrate(me, "Hold Person", str(net.fight.id), 2)
		tu._ready_list()
		await _frames()
		tap(_up(_label("A spell ›")))
		await _frames()
		tap(_up(_label_with("Fireball, level 3")))
		await _frames(6)
		ok("%s: Fireball readied: its slot is spent now, the action used" % y, used.call(3) == 2 and net.turn.action == true and "Ready" in net.turn.did, [me.spellSlots, net.turn])
		ok("…and it's what you concentrate on: Hold Person ended", Play.concentration(me) == "Fireball, readied" and Play.held_spell(me) == "Fireball" and _label_with("Hold Person ends") != null, Play.concentration(me))
		ok("…a hit asks its concentration save, as any", Play.conc_due(me).is_empty() and Play.concentration_dc(me, 10) == 10 and net.act_block("cast") != "")
		net.fight.cur = "g1"
		await sh._cast(1, 2)
		await _frames()
		ok("…another spell when it's time: no", used.call(2) == 0 and not net.reaction_used and _label_with("You readied Fireball") != null, me.spellSlots)
		await sh.rail_attack(atk(me, "Unarmed Strike"))
		await _frames()
		ok("…nor an attack", not net.reaction_used)
		var line: Control = sh.conc_line_ui()
		root.add_child(line)
		await _frames(1)
		var go := line.find_children("ReadyGo", "", true, false)
		ok("…\"Cast it now\" is on its line", go.size() == 1)
		net.lock_off = true
		sh.rail_cast(0)  # (as that button does)
		await _frames(8)
		for k in 6:  # its place, when it asks for one: it's at the one aimed at
			if net.reaction_used:
				break
			await _frames(4)
		net.lock_off = false
		ok("…it goes off with the reaction, and no slot more", net.reaction_used and used.call(3) == 2 and Play.concentration(me) == "", [net.reaction_used, me.spellSlots, Play.concentration(me)])
		line.queue_free()
		# Not used by the next turn: gone. A concentration spell held becomes itself.
		net.fight.round = 3
		net.fight.cur = "eri"
		net.my_turn()
		await sh.ready_spell(1)
		await _frames()
		ok("…Hold Person readied, a level 2 slot", used.call(2) == 1 and Play.concentration(me) == "Hold Person, readied")
		net.fight.cur = "g1"
		await sh.rail_cast(1)
		await _frames(8)
		ok("…let go: now it's Hold Person itself, no slot more", used.call(2) == 1 and Play.concentration(me) == "Hold Person" and net.reaction_used, [me.spellSlots, Play.concentration(me)])
		net.fight.round = 4
		net.fight.cur = "eri"
		net.my_turn()
		await sh.ready_spell(1)
		net.fight.round = 5
		net.fight.cur = "eri"
		net.my_turn()
		ok("…your next turn starts: a readied spell not used is gone, its slot too", used.call(2) == 2 and Play.concentration(me) == "" and str(net.alert.text).contains("wasn't used"), [me.spellSlots, net.alert])
		await sh.ready_spell(1)
		Play.end_concentration(me)  # a failed save
		net.fight.cur = "g1"
		await sh._cast(1, 2)
		await _frames()
		ok("…the concentration broken: it's lost, no other slot", used.call(2) == 3 and not net.reaction_used and _label_with("is gone: your concentration") != null, me.spellSlots)
		tu.queue_free()
		sh.queue_free()
		await _frames()
	net.fight = {}

func _ready_move(net) -> void:
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], "2014", {"speeds": {"walk": 30}})
	var st: Array = await _strip(net, me)
	var tu = st[1]
	tu._ready_list()
	await _frames()
	tap(_up(_label("A move, up to 30 ft")))
	await _frames()
	var at := Vector2i(5, 5)
	ok("a readied move: not on your own turn", net.turn.ready == "move" and net.jump_now().is_empty())
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	net.fight.cur = "g1"
	ok("…when it's time, up to your Speed", net.move_why(at, Vector2i(11, 5), 5) == "" and net.move_why(at, Vector2i(12, 5), 5) != "" and not net.readied() and net.act_block("attack") != "", net.jump_now())
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = me.maps[0].tokens[0]
	ok("…it can draw an opportunity attack, as any walk", not mv._opp_check(tk, at, Vector2i(1, 5)).is_empty())
	for g in me.maps[0].tokens.slice(1):
		g.c = 25
	mv._drop(tk, Vector2i(9, 5))
	ok("…moved 20 ft: the reaction is spent, 10 ft left", int(tk.c) == 9 and net.reaction_used and net.ready_walk_ft() == 10, [tk, net.turn])
	mv._drop(tk, Vector2i(12, 5))
	ok("…no farther than that", int(tk.c) == 9 and net.ready_walk_ft() == 10, tk)
	Play.set_condition(me, "Grappled", true)
	ok("…nor while Grappled", net.ready_walk_ft() == 0)
	Play.set_condition(me, "Grappled", false)
	# The upright phone's map (ui/table_map.gd): crawling costs double, so 10 ft left is one square, not two.
	Play.set_condition(me, "Prone", true)
	var up = load("res://ui/table_map.gd").new()
	up.t = Themes.get_theme("obsidian")
	root.add_child(up)
	up._move_to(net, tk, Vector2i(11, 5))
	ok("…on an upright phone too: farther than its feet pay for, it stays", int(tk.c) == 9 and net.ready_walk_ft() == 10, [tk.c, net.ready_walk_ft()])
	up._move_to(net, tk, Vector2i(10, 5))
	ok("…a square it pays for, it goes", int(tk.c) == 10 and net.ready_walk_ft() == 0, [tk.c, net.ready_walk_ft()])
	up.queue_free()
	Play.set_condition(me, "Prone", false)
	net.fight.round = 3
	net.fight.cur = "eri"
	net.my_turn()
	net.fight.cur = "g1"
	ok("…and it's over once your next turn has begun", net.jump_now().is_empty() and net.move_why(Vector2i(9, 5), Vector2i(10, 5), 5) != "")
	mv.queue_free()
	st[0].queue_free()
	tu.queue_free()
	net.fight = {}
	await _frames()

# ---------- Charmed and Frightened, by the one the app knows ----------

func _put(net, id: String, n: String, who: String) -> void:
	Fight.set_cond(net.fight, id, n, true, -1)
	net._src_put(Fight.entry(net.fight, id), n, who)

func _charm(net) -> void:
	var sword := weapon("Longsword", "1d8", "Slashing")
	var me := hero("Fighter", 5, [sword], "2014")
	var st: Array = await _strip(net, me)
	var sh = st[0]
	Play.set_condition(me, "Charmed", true)
	_put(net, "eri", "Charmed", "g1")
	var got := []
	var aim := func(): got.append(await sh._aim_first("Longsword", 5))
	aim.call()
	await _frames(6)
	ok("Charmed by the goblin, aimed at it: asked, not let through", got.is_empty() and _label_with("you're Charmed by Goblin") != null, [got, _labels(root).map(func(x): return x.text).slice(-10)])
	tap(_up(_label("Anyway")))
	await _frames(6)
	ok("…Anyway: at it after all", got == [" → Goblin"], got)
	me.maps[0].tokens[0].target = "g2"
	aim.call()
	await _frames(6)
	ok("…another one: no question", got.size() == 2 and got[1] == " → Grik", got)
	me.maps[0].tokens[0].target = "g1"
	net._src_put(Fight.entry(net.fight, "eri"), "Charmed", "")
	aim.call()
	await _frames(6)
	ok("…nor when nobody knows who charmed them", got.size() == 3 and got[2] == " → Goblin", got)
	Play._state(me)["aura"] = {"no": ["Charmed"], "no_by": "Pal"}
	_put(net, "eri", "Charmed", "g1")
	aim.call()
	await _frames(6)
	ok("…nor in a paladin's Aura of Devotion", got.size() == 4 and got[3] == " → Goblin", got)
	Play._state(me).erase("aura")
	# An opportunity attack is aimed already: asked too.
	net.fight.cur = "g2"
	net.use_reaction(true)  # as the opportunity attack's card does
	sh.rail_attack(Rules.compute(me).attacks.filter(func(a): return str(a.name) == "Longsword")[0], "", true)
	await _frames(6)
	ok("…an opportunity attack on it: asked", _label_with("you're Charmed by Goblin") != null, _labels(root).map(func(x): return x.text).slice(-10))
	var up: Node = _label_with("you're Charmed by Goblin")
	while up != null and not up.is_in_group("cc_popup"):
		up = up.get_parent()
	up.queue_free()
	await _frames(6)
	ok("…closed: no attack, and the reaction is still there", not net.reaction_used, net.reaction_used)
	st[0].queue_free()
	st[1].queue_free()
	await _frames()
	# A creature charmed by a player, on the DM's screen.
	var g1 := _dm_table(net)
	g1.target = "eri"
	net.fight.cur = "g1"
	net.ch.maps[0].tokens[2].erase("owner")  # (no device behind her here: she would leave the fight)
	_put(net, "g1", "Charmed", "eri")
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var DmCard = load("res://ui/dm_card.gd")
	mv._sel = 0
	mv._show_token_bar()
	await _frames()
	net.alert = {}
	tap(_up(_label("Roll")))
	await _frames()
	var state: Dictionary = DmCard._state(mv, mv._tokens()[0])
	ok("the DM's goblin, Charmed by Eri: its attack isn't rolled, and why", (state.get("lines", []) as Array).is_empty() and str(net.alert.get("text", "")).contains("Charmed by Eri"), [state.get("lines"), net.alert])
	tap(_up(_label("Roll")))
	await _frames()
	ok("…the same tap again rolls it", not (state.get("lines", []) as Array).is_empty(), state.get("lines"))
	var card = load("res://ui/opp_card.gd").new()
	card.net = net
	card.q = {"foe_id": "g1", "mover_id": "eri"}
	card.t = mv.t
	var rows := func() -> int: return card._rows(self).size()
	var none: int = rows.call()
	Fight.set_cond(net.fight, "g1", "Charmed", false)
	ok("…and no opportunity attack on Eri while it's Charmed", none == 0 and rows.call() > 0, [none, rows.call()])
	card.free()
	# Frightened: the DM's own walk of it, and a push.
	_put(net, "g1", "Frightened", "eri")
	g1.c = 15
	mv._drop(g1, Vector2i(13, 10))
	ok("a goblin Frightened of Eri walks nearer: it says so, and goes", int(g1.c) == 13 and _label_with("Frightened of Eri: it can't willingly go closer") != null, g1)
	var near: Dictionary = await DmCard._close_in(mv, g1, Monsters.of(g1).actions[0], {})
	ok("…its attack's own walk up to her says it too", near.ok and int(g1.c) == 11 and near.lines.any(func(l): return str(l[0]).contains("Frightened of Eri")), [near, g1])
	net.fight.cur = "eri"
	mv._note_node.free()
	g1.c = 13
	mv._drop(g1, Vector2i(12, 10))
	ok("…pushed off its turn: nothing said", int(g1.c) == 12 and _label_with("can't willingly go closer") == null, g1)
	mv.queue_free()
	net.fight = {}
	await _frames()

func _fear(net) -> void:
	var me := hero("Fighter", 5, [], "2024", {"speeds": {"walk": 30}})
	var st: Array = await _strip(net, me)
	_put(net, "eri", "Frightened", "g3")
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	var toks: Array = me.maps[0].tokens
	toks[1].c = 25
	toks[2].c = 25
	toks[3].c = 15
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	mv._drop(toks[0], Vector2i(4, 5))
	ok("walking away from the one feared: nothing said", _label_with("willingly go closer") == null, _labels(root).map(func(x): return x.text).slice(-5))
	mv._drop(toks[0], Vector2i(6, 5))
	ok("nearer: \"You're Frightened of Far one\"", int(toks[0].c) == 6 and _label_with("You're Frightened of Far one: you can't willingly go closer") != null, _labels(root).map(func(x): return x.text).slice(-5))
	mv.queue_free()
	await _frames()
	var tm = load("res://ui/table_map.gd").new()
	tm.t = Themes.get_theme("obsidian")
	root.add_child(tm)
	net.alert = {}
	tm._move_to(net, toks[0], Vector2i(7, 5))
	ok("…a phone held upright says it too", str(net.alert.get("text", "")).contains("Frightened of Far one"), net.alert)
	tm.queue_free()
	st[0].queue_free()
	st[1].queue_free()
	net.fight = {}
	await _frames()

# ---------- two effects of one condition on a player, each with its own rounds ----------

func _two(net) -> void:
	var me := hero("Fighter", 5, [], "2014")
	var start := func():
		table_of(net, me)
		net.role = "host"
		net.dm = "dmdev"
		Play.set_condition(me, "Frightened", false)
		net._cond_by = {}
		net.fight.cur = "eri"
	var hit := func(id: String, left: int): net.take_hit({"id": id, "from": "A fright", "from_id": "g1", "attack": "Fear " + id, "dmg": 0, "save_ab": "wis", "dc": 40, "save_d": 5, "save_only": true, "cond_fail": "Frightened", "cond_left": left})
	var c := func() -> Dictionary: return Fight._cond_of(Fight.entry(net.fight, "eri"), "Frightened")
	var turns := func(n: int) -> void:
		for i in n:
			net.fight.cur = "eri"
			for x in Fight.next(net.fight).get("expired", []):
				if str(x.dev) == net.my_id():
					Play.set_condition(me, str(x.n), false)
	start.call()
	hit.call("a", 2)
	hit.call("b", 5)
	ok("Frightened for 2 rounds, then for 5: the longest is shown", int(c.call().get("left", 0)) == 5 and (c.call().get("more", []) as Array).size() == 1, c.call())
	turns.call(2)
	ok("…after 2 rounds still Frightened, 3 left", int(c.call().get("left", 0)) == 3 and not c.call().has("more") and Play.has_condition(me, "Frightened"), c.call())
	net._fix_hp("b", -1, "")
	ok("…the second one undone after the first ran out: free", not Play.has_condition(me, "Frightened"), [c.call(), net._cond_by])
	start.call()
	hit.call("a", 2)
	hit.call("b", 5)
	net._fix_hp("b", -1, "")
	ok("the second undone at once: the first one's 2 rounds stay", int(c.call().get("left", 0)) == 2 and Play.has_condition(me, "Frightened"), [c.call(), net._cond_by])
	start.call()
	hit.call("a", 2)
	hit.call("b", -1)
	turns.call(2)
	ok("a second one with no end of its own outlasts the first", c.call().get("left") == -1 and Play.has_condition(me, "Frightened"), c.call())
	net.role = "guest"
	Play.set_condition(me, "Frightened", false)
	net.fight = {}

# ---------- Stable for 1d4 hours, a save failed by choice, 2024's actions, a door as the free object ----------

func _stable(net) -> void:
	for y in ["2014", "2024"]:
		var me := hero("Fighter", 5, [], y)
		table_of(net, me)
		net.fight = {}
		net.held = []
		net.role = "host"
		net.dm = "dmdev"
		net._clock_apply("dmdev", {"op": "new"})
		net._clock_apply("dmdev", {"op": "add", "s": 60})
		var mx: int = Rules.compute(me).hitPoints.max
		Play._state(me)["damage"] = mx
		Play.back_down(me)
		Play.set_death_saves(me, 3, 0)
		var h: int = me.state.get("stableH", 0)
		net._clock_apply("dmdev", {"op": "add", "s": h * 3600 - 60})
		var hp := func() -> int: return int(Rules.compute(me).hitPoints.current)
		ok("%s: stable, not yet 1d4 hours: still at 0" % y, h >= 1 and h <= 4 and hp.call() == 0 and Play.death_state(me) == "stable", [h, hp.call()])
		net._clock_apply("dmdev", {"op": "add", "s": 60})
		ok("…1d4 hours by the game's clock: 1 hit point, awake, said", hp.call() == 1 and not Play.has_condition(me, "Unconscious") and str(net.alert.get("text", "")).contains("You come to with 1 hit point"), [hp.call(), net.alert])
		net._clock_apply("dmdev", {"op": "undo"})
		ok("…the DM takes that time back: stable at 0 again", hp.call() == 0 and Play.death_state(me) == "stable" and Play.has_condition(me, "Unconscious"), [hp.call(), net.alert])
	net.role = "guest"

func _give(net) -> void:
	for y in ["2014", "2024"]:
		var me := hero("Fighter", 5, [], y)
		table_of(net, me)
		net.fight = {}
		net._hit_in({"id": "s" + y, "from": "A friend's spell", "attack": "Calm", "dmg": 0, "save_ab": "cha", "dc": 1, "save_only": true, "cond_fail": "Charmed", "ask": true})
		await _frames()
		var b := root.find_children("SaveGive", "", true, false)
		if y == "2014":
			ok("2014's save card: no such choice", b.is_empty() and not net._save_pads.is_empty())
			for p in net._save_pads.values():
				p._finish({"n": 20})
			await _frames()
			continue
		ok("2024's: \"Fail it by choice\"", b.size() == 1)
		tap(b[0])
		await _frames()
		ok("…failed without a roll, against DC 1", Play.has_condition(me, "Charmed") and net._save_pads.is_empty(), [Play.conditions(me), net.combat_log])
	net.fight = {}

func _action_names(net) -> void:
	for y in ["2014", "2024"]:
		var st: Array = await _strip(net, hero("Fighter", 5, [], y))
		st[1]._action_list()
		await _frames()
		tap(st[1].find_child("MoreChip", true, false))  # they're under More ›
		await _frames()
		var there := [_label_with("Influence") != null, _label("Study") != null, _label_with("Utilize") != null]
		ok("%s's Action list: %s Influence, Study, Utilize" % [y, "no" if y == "2014" else "has"], there == ([false, false, false] if y == "2014" else [true, true, true]), there)
		if y == "2024":
			tap(_up(_label("Study")))
			await _frames()
			ok("…Study takes the action", net.turn.action == true and (net.turn.did as Array).has("Study"), net.turn)
		st[0].queue_free()
		st[1].queue_free()
		await _frames()

func _door(net) -> void:
	var DoorCard = load("res://ui/door_card.gd")
	var me := hero("Fighter", 5, [], "2014")
	var st: Array = await _strip(net, me)
	me.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	me.maps[0]["walls"] = [{"k": "door", "a": [5, 5], "b": [5, 6]}]
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var c: Dictionary = load("res://core/checks.gd").of("open")
	ok("a door is the turn's one free object", DoorCard.cost_now(net, c) == "free")
	DoorCard.open(mv, 0)
	await _frames()
	tap(root.find_children("Door_open", "", true, false)[0])
	await _frames()
	ok("…opened: no action used", me.maps[0].walls[0].get("open") == true and net.turn.action != true and DoorCard.cost_now(net, c) == "action", [me.maps[0].walls, net.turn])
	DoorCard.open(mv, 0)
	await _frames()
	var row := root.find_children("Door_shut", "", true, false)
	ok("…the second one that turn says it takes the action", _label_with("action (a second object)") != null, _labels(root).map(func(x): return x.text).slice(-6))
	tap(row[0])
	await _frames()
	ok("…and does", me.maps[0].walls[0].get("open") != true and net.turn.action == true, [me.maps[0].walls, net.turn])
	mv.queue_free()
	st[0].queue_free()
	st[1].queue_free()
	net.fight = {}
	await _frames()
