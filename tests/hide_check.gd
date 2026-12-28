# Hiding (core/hide.gd; the user's picks D + 2, 2026-12-10): the Hide action by each year's rules, what it takes of the
# turn, what ends it, the advantage it gives, the hidden token on every screen, and the DM's side: a monster that can't
# find them, its Search, Found in the token's menu, Undo. With tests/channel_check.gd's table and helpers. Through
# tests/all.sh (hide): it needs its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Hide := preload("res://core/hide.gd")
const Materials := preload("res://core/materials.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const DoorCard := preload("res://ui/door_card.gd")
const DmCard := preload("res://ui/dm_card.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ALL := 96

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_state()
	_words()
	await _turn_hides()
	await _skills_tab()
	await _ends()
	await _attacks()
	await _their_menu()
	await _host_side()
	await _dm_picks()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("hide: %d failed" % failed)
	quit(1 if failed else 0)

static func sneak(year := "2024", more := [], cls := "Rogue") -> Dictionary:
	return hero(cls, 5, [weapon("Shortbow", "1d6", "Piercing", ["Ammunition", "Two-Handed"], {"attack": "ranged", "range": 80, "longRange": 320}), weapon("Rapier", "1d8", "Piercing", ["Finesse"])], year,
		{"features": more.map(func(n): return {"name": n, "kind": "class"}), "abilities": {"str": {"base": 10}, "dex": {"base": 18}, "con": {"base": 12}, "wis": {"base": 12}},
		"spells": [SrdSpells.find("Fire Bolt", year), SrdSpells.find("Detect Magic", year), SrdSpells.find("Minor Illusion", year)].map(func(x): return x.duplicate(true).merged({"source": "Wizard", "prepared": true}, true)),
		"spellSlots": {"standard": [{"level": 1, "max": 9, "used": 0}]}})

# ---------- the state (core/hide.gd) ----------

func _state() -> void:
	var c := sneak("2024")
	Hide.start(c, 17)
	ok("2024: hidden is Invisible, with the total", Play.has_condition(c, "Invisible") and Hide.total(c) == 17 and Hide.only(c))
	Hide.stop(c)
	ok("…and not once it ends", not Play.has_condition(c, "Invisible") and Hide.total(c) == 0)
	Hide.start(c, 17)
	Play.set_condition(c, "Invisible", false)
	ok("Invisible taken off by hand: not hidden", Hide.total(c) == 0)
	Play.set_condition(c, "Invisible", true)
	Hide.start(c, 16)
	Hide.stop(c)
	ok("Invisible already, from something else: that stays", Play.has_condition(c, "Invisible"))
	var o := sneak("2014")
	Hide.start(o, 11)
	ok("2014: hidden, with no condition for it", Hide.total(o) == 11 and Play.conditions(o).is_empty() and Hide.plain(o))
	ok("the DC: 2024's 15, 2014 has none", not Hide.made(c, 14) and Hide.made(c, 15) and Hide.made(o, 6))
	ok("attacks have advantage, both years", Play.d20_effects(o, "attack").adv == ["Hidden"] and Play.d20_effects(_hid("2024"), "attack").adv == ["Invisible"], [Play.d20_effects(o, "attack").adv])
	ok("…2014 not on one that notices you, nor on a check", Play.d20_effects(o, "attack", "", "", {"noticed": true}).adv.is_empty() and Play.d20_effects(o, "check", "dex").adv.is_empty())
	ItemPlay.rest(o, false)
	ok("an hour's rest ends it", Hide.total(o) == 0)
	var back: Dictionary = JSON.parse_string(JSON.stringify(_hid("2014", 18)))
	ok("saved and read again", Hide.total(back) == 18 and ItemPlay.broken_by(back, "attack") == ["Hidden"] and Hide.total(back) == 0)

const ItemPlay := preload("res://core/item_play.gd")

static func _hid(year: String, n := 17) -> Dictionary:
	var c := sneak(year)
	Hide.start(c, n)
	return c

func _words() -> void:
	var bandit := tok("b", "Bandit", "bandit", 0, 0)
	ok("a bandit's passive Perception: 10; Poisoned, 5 less", Hide.passive(bandit) == 10 and Hide.passive(bandit, [{"n": "Poisoned"}]) == 5)
	ok("…a hidden 10 it finds, an 11 it doesn't", not Hide.from(10, bandit) and Hide.from(11, bandit) and not Hide.from(0, bandit))
	ok("a spoken spell; Minor Illusion isn't one; a wand's isn't, a scroll's is", Hide.voiced(SrdSpells.find("Fire Bolt", "2024")) and not Hide.voiced(SrdSpells.find("Minor Illusion", "2024"))
		and not Hide.voiced({"components": "V, S", "item": {"name": "Wand of Fireballs"}}) and Hide.voiced({"components": "V, S", "item": {"name": "Spell Scroll (Fireball)"}}))
	ok("in words", Hide.seen_said(["Bandit"]) == "By the map, Bandit can see you there: the DM decides" and Hide.seen_said(["A", "B", "C"]).contains("A and 2 more") and Hide.seen_said([]) == "")

# ---------- the player's side ----------

# A sheet at a table on Eri's turn, whose Stealth comes to exactly n (the d20 out of it).
func _sheet_of(me: Dictionary, fight := true):
	for x in root.get_children():
		if x is Control or x.has_method("through_turn"):
			x.queue_free()
	await _frames()
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	table_of(net, me)
	net._hid_tries = [0, 0]
	net.lock_off = false
	if not fight:
		net.fight = {}
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	return sh

func _stealth(sh, n: int) -> void:
	for sk in sh.s.skills:
		if str(sk.id) == "stealth":
			sk.total = n

static func _hids(l: Array) -> Array:
	return l.filter(func(m): return m.get("t") == "hid").map(func(m): return int(m.n))

func _turn_hides() -> void:
	var net = Net.get_net(self)
	var me := sneak("2024")
	var sh = await _sheet_of(me)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	await _frames()
	_stealth(sh, 30)
	ui._action_list()
	await _frames()
	ok("not trained in Stealth: Hide is under More, in the list all the same", ui.find_child("More_Hide", true, false) != null and _label("Hide") == null)
	tap(ui.find_child("MoreChip", true, false))
	await _frames()
	sent(net)
	tap(_up(_label("Hide")))
	await _frames(20)
	var n := Hide.total(me)
	var got := sent(net)
	ok("the Action list's Hide rolls Stealth: hidden, the action used", n > 30 and Play.has_condition(me, "Invisible") and net.my_turn().action == true and "Hide" in net.my_turn().did, [n, net.my_turn()])
	ok("…on the token, for every screen", _hids(got) == [n], got)
	var line: Array = got.filter(func(m): return m.get("t") == "log" and m.e.k == "check").map(func(m): return m.e)
	ok("…in History, with what it took", line.size() == 1 and line[0].what == "Stealth: hide" and int(line[0].total) == n and line[0].said == "hidden" and line[0].cost == "action", line)
	ok("the message says what finds you", _label_with("It takes a Perception check of %d to find you" % n) != null)
	ok("…and by the map who sees you there: the DM decides", _label_with("By the map, Goblin and 2 more can see you there: the DM decides") != null and str(line[0].rolls).contains("By the map, Goblin"), line)
	ui._action_list()
	await _frames()
	ok("rolled: no \"Not used after all\" and another try", _label("Not used after all") == null)
	ui._close_pop()
	net.hide_me(0)
	sent(net)
	ok("a second Hide with no action left: not rolled", not await sh.hide_go() and Hide.total(me) == 0 and sent(net).filter(func(m): return m.get("t") == "log").is_empty())
	# A 2024 total under 15.
	net.turn = {}
	_stealth(sh, -10)
	await sh.hide_go()
	await _frames()
	ok("under 15: not hidden, the action gone all the same", Hide.total(me) == 0 and net.my_turn().action == true and _label("Not hidden. It takes 15") != null, net.my_turn())
	# A wall between: nobody sees you.
	me.maps[0]["walls"] = [{"k": "wall", "a": [6, 0], "b": [6, 30]}]
	ok("a wall between: the map says nothing", Hide.seen_by(self).is_empty() and not Hide.in_dark(me.maps[0], me.maps[0].tokens, me.maps[0].tokens[0]), Hide.seen_by(self))
	me.maps[0].erase("walls")
	me.maps[0]["light"] = "dark"
	ok("nor in the dark; by a torch, yes", Hide.seen_by(self).is_empty())
	me.maps[0].tokens[1]["light"] = "torch"
	ok("…", Hide.seen_by(self).size() == 3, Hide.seen_by(self))
	me.maps[0].tokens[1].erase("light")
	me.maps[0].erase("light")
	me.maps[0].tokens[1]["hide"] = true
	ok("one the DM hides isn't named", not "Goblin" in Hide.seen_by(self), Hide.seen_by(self))
	ui.queue_free()
	# Cunning Action: the bonus action.
	me = sneak("2024", ["Cunning Action"])
	sh = await _sheet_of(me)
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	await _frames()
	_stealth(sh, 30)
	var e: Dictionary = ui._bonus_opts().filter(func(x): return x.name == "Cunning Action")[0]
	await ui._bonus_do(e, "Hide")
	await _frames(6)
	var tu: Dictionary = net.my_turn()
	ok("Cunning Action's Hide: hidden, the bonus action used once, the action still there", Hide.total(me) > 30 and tu.bonus == true and not tu.action and tu.did == ["Bonus: Cunning Action: Hide"], tu)
	ui._bonus_undo()
	ok("\"Not used after all\": not hidden", Hide.total(me) == 0)
	net.turn = {}
	ok("their Hide goes by it: the bonus action first, then the action", sh.hide_cost() == ["bonus", "Cunning Action"])
	_stealth(sh, 30)
	await sh._roll_check("Stealth check", 30, "check", "dex", {"hide": "skill"})
	await _frames(6)
	var by_bonus: bool = net.my_turn().bonus == true and Hide.total(me) > 30
	tap(_name("ToastUndo"))
	ok("the Skills tab's takes it too, and its Undo gives it back", by_bonus and not net.my_turn().bonus and Hide.total(me) == 0, net.my_turn())
	net.my_turn().bonus = true
	ok("…", sh.hide_cost() == ["action", ""])
	ui._haste_list()
	await _frames()
	tap(_up(_label("Hide")))
	await _frames(8)
	ok("Haste's Hide rolls it as well, and the action stays", Hide.total(me) > 30 and net.my_turn().haste == true and not net.my_turn().action and net.my_turn().did == ["Haste: Hide"], net.my_turn())
	ui.queue_free()

func _skills_tab() -> void:
	var net = Net.get_net(self)
	var me := sneak("2024")
	var sh = await _sheet_of(me)
	var sk: Dictionary = sh.s.skills.filter(func(x): return str(x.id) == "stealth")[0]
	sk.total = 30
	var btn: Control = sh._skill_btn(sk)
	root.add_child(btn)
	tap(btn)
	await _frames(12)
	btn.queue_free()
	ok("the Skills tab's Stealth, 15 or more: hidden, with the action", Hide.total(me) > 30 and net.my_turn().action == true, net.my_turn())
	sent(net)
	tap(_name("ToastUndo"))
	await _frames()
	var l := sent(net)
	ok("Undo: a roll for something else. Not hidden, the action back", Hide.total(me) == 0 and not net.my_turn().action and net.my_turn().did.is_empty() and _hids(l) == [0], [net.my_turn(), l])
	ok("…and History says so", l.filter(func(m): return m.get("t") == "log" and m.e.get("undone", false)).size() == 1, l)
	net.fight.cur = "g1"
	net.turn = {}
	await sh._roll_check("Stealth check", 30, "check", "dex", {"hide": "skill"})
	await _frames()
	ok("on another's turn: just the roll", Hide.total(me) == 0 and _label_with("Just the roll") != null)
	var o := sneak("2014")
	sh = await _sheet_of(o, false)
	await sh._roll_check("Stealth check", 5, "check", "dex", {"hide": "skill"})
	await _frames()
	ok("2014, no fight: hidden with any total, nothing taken", Hide.total(o) >= 6 and _label_with("Hidden from those with a passive Perception under %d" % Hide.total(o)) != null, Hide.total(o))
	net.role = ""
	Hide.stop(o)
	await sh._roll_check("Stealth check", 30, "check", "dex", {"hide": "skill"})
	ok("away from a table: a roll like any other", Hide.total(o) == 0)

# ---------- what ends it ----------

func _ends() -> void:
	var net = Net.get_net(self)
	for y in ["2024", "2014"]:
		var me := sneak(y)
		var sh = await _sheet_of(me)
		net.lock_off = true
		Hide.start(me, 20)
		await sh.rail_attack(atk(me, "Rapier"))
		await _frames()
		ok("%s: an attack roll gives you away, hit or miss" % y, Hide.total(me) == 0 and not Play.has_condition(me, "Invisible") and _label_with("Attacking gives you away") != null)
		ok("…and that one had advantage", str(sh._last_d20.mode) == "adv", sh._last_d20)
		await sh.rail_attack(atk(me, "Rapier"))
		ok("…the next one hasn't", str(sh._last_d20.mode) == "", sh._last_d20)
		Hide.start(me, 20)
		await sh.rail_attack(atk(me, "Fire Bolt"))
		await _frames()
		ok("%s: a cantrip's words give you away before its roll" % y, Hide.total(me) == 0 and not str(sh._last_d20.mode) == "adv" and _label_with("Its words give you away") != null, sh._last_d20)
		Hide.start(me, 20)
		sh.s = Rules.compute(me)
		var at := func(n: String) -> int: return range(me.spells.size()).filter(func(i): return me.spells[i].name == n)[0]
		await sh._cast(at.call("Minor Illusion"), 0)
		await _frames()
		ok("%s: a spell with no spoken part doesn't" % y, Hide.total(me) == 20)
		sh._status_menu()
		await _frames()
		ok("…Status has it, with the total", _label_with("Hidden · 20") != null)
		var dm: Dictionary = me.spells[at.call("Detect Magic")]
		Materials.subtle = Materials.key(dm)
		ok("…nor a Subtle one", not sh._spoke(dm) and Hide.total(me) == 20)
		Materials.subtle = ""
		await sh._cast(at.call("Detect Magic"), 1)
		await _frames(6)
		ok("%s: a spoken one does" % y, Hide.total(me) == 0)
		sh._unspoke()
		ok("…and a cast taken back: hidden as before", Hide.total(me) == 20 and Play.has_condition(me, "Invisible") == (y == "2024"))
	# The DM: found, and taken back.
	var c := sneak("2024")
	await _sheet_of(c)
	net.hide_me(19)
	sent(net)
	net._combat_in("dev2", {"t": "found", "by": "Goblin", "back": false})
	ok("only the DM's device can say they're found", Hide.total(c) == 19)
	net._combat_in("dmdev", {"t": "found", "by": "Goblin", "back": false})
	ok("found: not hidden, and told by whom", Hide.total(c) == 0 and not Play.has_condition(c, "Invisible") and str(net.alert.text).begins_with("Goblin found you") and _hids(sent(net)) == [0], net.alert)
	net._combat_in("dmdev", {"t": "found", "by": "Goblin", "back": true})
	ok("the DM's Undo: hidden again, with the same total", Hide.total(c) == 19 and _hids(sent(net)) == [19])
	# An older host never puts it on the token: asked a few times, no more.
	for i in 12:
		c.maps[0].tokens[0].erase("hid")
		net._hid_at = 0
		net._hid_tick()
	ok("an older host: asked a few times, then left alone", _hids(sent(net)).size() == 4)
	# A Thief's Stealth Attack.
	net.lock_off = true
	var sh2 = root.get_children().filter(func(x): return x.has_method("rail_attack"))[-1]
	await sh2.rail_attack(atk(c, "Rapier"))
	sh2._sneak_leave([{"p": "Stealth"}])
	ok("a Thief's Stealth Attack: still hidden after it", Hide.total(c) == 19)

# ---------- attacks ----------

func _attacks() -> void:
	var net = Net.get_net(self)
	var o := sneak("2014")
	var sh = await _sheet_of(o)
	net.lock_off = true
	Hide.start(o, 9)  # (a goblin's passive Perception: 9)
	await sh.rail_attack(atk(o, "Rapier"))
	await _frames()
	ok("2014: no advantage on one that notices you, and it says so", str(sh._last_d20.mode) == "" and _label_with("It notices you there") != null and Hide.total(o) == 0, sh._last_d20)
	Hide.start(o, 10)
	ok("hidden from the goblin beside you: no disadvantage with the bow", sh._target_fx(atk(o, "Shortbow")).get("dis", []).is_empty(), sh._target_fx(atk(o, "Shortbow")))
	Hide.start(o, 9)
	ok("…but from one that notices you, yes", str(sh._target_fx(atk(o, "Shortbow")).get("dis", [])).contains("within 5 ft"))
	# Leaving its reach: an opportunity attack only at one it can see.
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	var mv = load("res://ui/map_view.gd").new().setup(o, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames(8)
	var mine: Dictionary = mv._tokens()[0]
	var at := Vector2i(int(mine.c), int(mine.r))
	var leaves := func() -> Array: return mv._opp_check(mine, at, at + Vector2i(0, 8)).get("foes", []).map(func(x): return str(x.foe.id))
	ok("leaving the reach of the goblin that notices you: it may attack", "g1" in leaves.call(), [leaves.call(), at])
	Hide.start(o, 10)
	ok("…not when you're hidden from it", not "g1" in leaves.call(), leaves.call())
	mv.queue_free()

func _their_menu() -> void:
	var net = Net.get_net(self)
	var me := sneak("2024", ["Cunning Action"])
	var sh = await _sheet_of(me)
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	var mv = load("res://ui/map_view.gd").new().setup(me, Themes.get_theme("obsidian"))
	mv.start_on_me = false
	root.add_child(mv)
	await _frames(8)
	_stealth(sh, 30)
	MapMenu.open(mv, mv._token_pos(0, mv._tokens()[0], {}))
	await _frames()
	ok("your token's menu: Hide, with your Stealth and what it takes", _name("Menu_Hide") != null and _label("Stealth +30 · bonus action") != null)
	tap(_name("Menu_Hide"))
	await _frames(8)
	ok("…hidden, by the bonus action", Hide.total(me) > 30 and net.my_turn().bonus == true and not net.my_turn().action, net.my_turn())
	ok("your token's faded, with the total", mv._invisible(mv._tokens()[0]) and mv._hid_n(mv._tokens()[0]) == Hide.total(me))
	mv._pop_node = null
	MapMenu.open(mv, mv._token_pos(0, mv._tokens()[0], {}))
	await _frames()
	tap(_name("Menu_Stophiding"))
	await _frames()
	ok("Stop hiding", Hide.total(me) == 0 and mv._hid_n(mv._tokens()[0]) == 0 and not mv._invisible(mv._tokens()[0]))
	Hide.start(me, 12)
	var sig: String = mv._signature()
	Hide.start(me, 13)
	ok("the map's drawn again when it changes", mv._signature() != sig)
	Hide.stop(me)
	mv._tokens().append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 8, "r": 8, "hid": 17})
	ok("a friend who's hidden: faded here too, with their total", mv._invisible(mv._tokens()[-1]) and mv._hid_n(mv._tokens()[-1]) == 17)
	mv.queue_free()
	await _frames()

# ---------- the DM's device ----------

func _host_side() -> void:
	var net = Net.get_net(self)
	_dm_table(net, [tok("b", "Bandit", "bandit", 11, 10)])
	net.peers[7] = {"tcp": null, "state": "in", "device": "dev1", "name": "Eri", "char": "", "out": []}
	net._host_message(7, {"t": "hid", "file": "m.png", "n": 17})
	var eri: Dictionary = net.ch.maps[0].tokens[-1]
	ok("the host puts it on their token, and only theirs", int(eri.hid) == 17 and not net.ch.maps[0].tokens[0].has("hid"), eri)
	ok("…it goes to everyone with the tokens", net._tokens_for_guests(net.ch.maps[0])[-1].hid == 17)
	net._host_message(7, {"t": "hid", "file": "m.png", "n": 0})
	net._host_message(7, {"t": "hid", "file": "other.png", "n": 20})
	ok("…and off again; another map's isn't this one's", int(eri.hid) == 0, [eri, net.shared_file])
	net.sheets["dev1"] = _hid("2024", 21)
	eri.erase("hid")
	ok("at an older host's table the DM has it from their sheet", Hide.on_token(eri, net, {}) == 21)
	net.found_hid("dev9", "Bandit")
	ok("found while their phone's asleep: it waits for them", net._note_wait.get("dev9", []).map(func(x): return x.m.t) == ["found"], net._note_wait)
	net._note_wait.clear()
	net.peers.clear()

func _dm_picks() -> void:
	var net = Net.get_net(self)
	var b := tok("b", "Bandit", "bandit", 11, 10, {"target": "eri"})
	_dm_table(net, [b])
	for x in root.get_children():
		if x is Control:
			x.queue_free()
	var eri: Dictionary = net.ch.maps[0].tokens[-1]
	eri["hid"] = 17
	net.sheets["dev1"] = _hid("2024", 17)
	net.peers[7] = {"tcp": null, "state": "in", "device": "dev1", "name": "Eri", "char": "", "out": []}
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames(8)
	b = mv._tokens()[0]
	var st := Monsters.of(b)
	var chips := func() -> Control: return DmCard.target_chips(mv, b, Callable())
	var c: Control = chips.call()
	root.add_child(c)
	ok("who it's attacking: one it can't find is greyed, and why", c.find_child("Target_Eri", true, false).get_meta("dim") == true and c.find_child("Target_Eri", true, false).tooltip_text.contains("hidden 17: it can't find them (Perception 10)"))
	ok("…a tap still picks them: the line says it", DmCard.target_line_text(mv, b).contains("hidden 17 · its Perception 10"), DmCard.target_line_text(mv, b))
	ok("Search for Eri, its action", c.find_child("Search_Eri", true, false) != null and _label("its action · +0 vs 17") != null, [c.find_children("Search*", "", true, false), _label_with("its action")])
	var a: Dictionary = st.actions[0]
	ok("2024: its attack on them has disadvantage", int(DmCard.adv_rules(mv, b, st, a).mode) == -1 and str(DmCard.adv_rules(mv, b, st, a).dis).contains("invisible"))
	eri["hid"] = 10
	ok("…not when its Perception reaches the total", int(DmCard.adv_rules(mv, b, st, a).mode) == 0, DmCard.adv_rules(mv, b, st, a))
	var c2: Control = chips.call()
	ok("…it's a plain face then, no Search", c2.find_child("Target_Eri", true, false).get_meta("dim") == false and c2.find_child("Search_Eri", true, false) == null)
	c2.free()
	ok("…and one invisible by a spell too it still can't see", _spell_too(net) and int(DmCard.adv_rules(mv, b, st, a).mode) == -1)
	net.sheets["dev1"] = _hid("2014", 17)
	eri["hid"] = 17
	ok("2014: the same, by its own words", int(DmCard.adv_rules(mv, b, st, a).mode) == -1 and str(DmCard.adv_rules(mv, b, st, a).dis).contains("Eri is hidden"), DmCard.adv_rules(mv, b, st, a))
	# Search: the DM's pick, the dice's answer ticked.
	var routed := []
	var told := func() -> Array:
		var l := []
		for x in net.peers[7].out:
			l.append_array(Array((x as PackedByteArray).get_string_from_utf8().split("\n", false)).map(func(q): return JSON.parse_string(q)))
		net.peers[7].out.clear()
		return l.filter(func(m): return m is Dictionary and m.get("t") == "relayed" and m.m.get("t") == "found").map(func(m): return m.m)
	tap(c.find_child("Search_Eri", true, false))
	await _frames()
	ok("Search asks the DM, the dice's answer ticked", _name("SearchCard") != null and _label("Bandit searches for Eri") != null and _label_with("Wisdom (Perception): ") != null and _label_with("vs Eri's 17") != null)
	tap(_name("Search_open"))
	await _frames(6)
	routed = told.call()
	ok("found: their device is told, by whom", routed.size() == 1 and routed[0].by == "Bandit" and routed[0].back == false, routed)
	var e: Dictionary = net.combat_log[-1]
	ok("…in the DM's History only, with its dice", e.what == "Search for Eri" and e.dm_only == true and int(e.dc) == 17 and e.call == true and e.said == "It finds Eri", e)
	ok("…the note: its action is used", _label_with("Bandit finds Eri") != null and _label_with("Its action is used.") != null)
	tap(_name("NoteUndo"))
	ok("…Undo: hidden after all", told.call().map(func(m): return m.back) == [true])
	DoorCard.auto = 0
	await DmCard.search_for(mv, "b", "eri")
	DoorCard.auto = -1
	ok("not found: nothing goes out", told.call().is_empty() and net.combat_log[-1].said == "It doesn't find Eri")
	# Found, in the token's menu (a noise).
	MapMenu.open(mv, mv._token_pos(1, eri, {}))
	await _frames()
	ok("a hidden player's token: Found", _name("Menu_Found") != null and _label("hidden 17 · they're told") != null)
	tap(_name("Menu_Found"))
	await _frames()
	ok("…they're told", told.call().map(func(m): return m.back) == [false])
	eri["hid"] = 0
	mv._close_pop()
	MapMenu.open(mv, mv._token_pos(1, eri, {}))
	await _frames()
	ok("not hidden: no Found", _name("Menu_Found") == null or _name("Menu_Found").is_queued_for_deletion())
	eri["hid"] = 17
	ok("the token faded on the DM's map too", mv._invisible(eri) and mv._hid_n(eri) == 17)
	net.peers.clear()

func _spell_too(net) -> bool:
	var c := sneak("2024")
	ItemPlay.add_spell(c, {"name": "Invisibility", "by": "Bee", "from": "dev3", "level": 2})
	Hide.start(c, 10)
	net.sheets["dev1"] = c
	return Play.has_condition(c, "Invisible") and not Hide.only(c)
