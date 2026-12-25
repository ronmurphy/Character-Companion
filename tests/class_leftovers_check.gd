# What was left of the class pages after the SRD read (docs/srd/02 to 06, 2026-12-25): a dragonborn's Breath Weapon
# (core/breath.gd), Studied Attacks, Tactical Shift and a Champion's walk, Repelling Blast, the pact weapon's damage and
# Hurl Through Hell (core/class_play.gd), and what a paladin, a druid, a cleric, a monk and a ranger still lacked.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (class_leftovers): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Breath := preload("res://core/breath.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Bonus := preload("res://core/bonus.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 53

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	_breath_rules()
	await _breathes()
	await _fighter()
	await _warlock()
	await _pushed()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("class_leftovers: %d failed" % failed)
	quit(1 if failed else 0)

func _sheet(net, c: Dictionary) -> Node:
	table_of(net, c)
	net.lock_off = false
	net.map_in = true
	net.fight.round = 2
	net.fight.cur = "eri"
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

func _bye(n: Node) -> void:
	n.queue_free()
	await _frames(2)

# The question on screen answered: the chip or button with these words.
func _tap(words: String) -> bool:
	for l in root.find_children("", "Label", true, false):
		if str(l.text) == words and l.is_visible_in_tree():
			var c: Control = l
			while c != null:
				if c.gui_input.get_connections().size():
					for down in [true, false]:
						var ev := InputEventMouseButton.new()
						ev.button_index = MOUSE_BUTTON_LEFT
						ev.pressed = down
						c.gui_input.emit(ev)
					return true
				c = c.get_parent() as Control
	return false

func _says(words: String) -> bool:
	return root.find_children("", "Label", true, false).any(func(l): return l.is_visible_in_tree() and str(l.text).contains(words))

# The DM's device's word on the last attack with this name.
func _verdict(net, r: Dictionary, more := {}) -> void:
	net.combat_log.append({"k": "hit", "id": str(r.get("log", "v%d" % randi())), "from": "%s (Eri)" % str(r.attack), "to": str(r.to), "to_id": str(r.to_id), "by_dev": net.my_id(), "taken": 5, "down": false}.merged(more, true))
	net.combat_changed.emit()
	await _frames(6)

func _left(c: Dictionary, n: String) -> int:
	for tr in Play.trackers(c):
		if str(tr.name) == n:
			return int(tr.max) - int(tr.used)
	return -1

# ---------- a dragonborn's Breath Weapon ----------

static func drake(y: String, dragon := "Red", lv := 1) -> Dictionary:
	return Maker.make({"year": y, "class": "Fighter", "species": "Dragonborn", "dragon": dragon, "level": lv})

func _breath_rules() -> void:
	var dice := func(y: String, lv: int) -> String:
		var c := hero("Fighter", lv, [], y, {"features": [{"name": "Breath Weapon"}, {"name": "Draconic Ancestry: Red"}]})
		return str(Breath.of(c).get("dice", ""))
	ok("2014's dice: 2d6, 3d6 at 6, 4d6 at 11, 5d6 at 16", [1, 5, 6, 10, 11, 15, 16].map(func(l): return dice.call("2014", l)) == ["2d6", "2d6", "3d6", "3d6", "4d6", "4d6", "5d6"])
	ok("2024's: 1d10, 2d10 at 5, 3d10 at 11, 4d10 at 17", [1, 4, 5, 11, 16, 17].map(func(l): return dice.call("2024", l)) == ["1d10", "1d10", "2d10", "3d10", "3d10", "4d10"])
	var c := drake("2014", "Green")
	var b := Breath.of(c)
	var con := int(Rules.compute(c).abilities.con.mod)
	ok("2014 green: a 15-ft cone of poison, a CON save, an action, once", b.type == "poison" and b.save == "con" and b.turn == "action" and b.shapes.keys() == ["15-ft cone"] and int(b.left) == 1, b)
	ok("…its DC: 8 + CON + the proficiency bonus", int(b.dc) == 8 + con + 2, [b.dc, con])
	ok("2014's dragons, each its own shape and save", ["Black", "Blue", "Brass", "Bronze", "Copper", "Gold", "Green", "Red", "Silver", "White"].map(func(d):
		var x := Breath.of(drake("2014", d))
		return "%s %s %s" % [x.type, x.shapes.keys()[0].get_slice(" ", 1), x.save]) == ["acid line dex", "lightning line dex", "fire line dex", "lightning line dex", "acid line dex", "fire cone dex", "poison cone con", "fire cone dex", "cold cone con", "cold cone con"])
	var n := Breath.of(drake("2024", "Green"))
	ok("2024 green: a cone or a line, DEX, in place of an attack, as often as the proficiency bonus", n.save == "dex" and n.turn == "attack" and n.shapes.keys() == ["15-ft cone", "30-ft line"] and int(n.left) == 2, n)
	ok("no dragon on the sheet: its words only", Breath.of(hero("Fighter", 5, [], "2014", {"features": [{"name": "Breath Weapon"}]})) == {} and Breath.of(hero()) == {})
	ok("…2024: what they resist says it", str(Breath.of(hero("Fighter", 5, [], "2024", {"features": [{"name": "Breath Weapon"}], "modifiers": [{"type": "resistance", "subType": "cold", "source": "Dragonborn"}]})).get("type", "")) == "cold")

func _breathes() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := drake("2024", "Red", 5)
	var sh = await _sheet(net, c)
	ok("its button, under its counter", sh.find_children("BreathUse", "", true, false).size() >= 1)
	sh.breathe()
	await _frames(6)
	ok("2024: which shape?", _says("which shape?"))
	ok("(a cone)", _tap("15-ft cone"))
	await _frames(8)
	var st: Control = null
	for x in root.get_children():
		if x is Control and x.get("_modal") == true and not x.is_queued_for_deletion():
			st = x
	ok("then the map: placed as an area spell is", st != null and _says("Breath Weapon"))
	ok("…nothing spent yet", _left(c, "Breath Weapon") == 3 and int(net.my_turn().get("attacks", 0)) == 0, [_left(c, "Breath Weapon"), net.my_turn()])
	st._finish({"monsters": [{"id": "g1", "name": "Goblin", "c": 6, "r": 5}], "allies": [{"id": "h", "name": "Holt", "owner": "dev2", "c": 6, "r": 6}], "safe": {}, "feet": 15, "shape": "cone", "origin": Vector2(6, 5), "mid": Vector2(6, 5), "from": null,
		"area": {"shape": "cone", "size": 15, "at": Vector2(6, 5.5), "dir": Vector2(1, 0)}})
	await create_timer(2.0).timeout
	var all := sent(net)
	var a: Dictionary = attacks_in(all)[0] if attacks_in(all).size() else {}
	ok("the goblin saves on the DM's device: DEX, half", str(a.get("attack", "")) == "Breath Weapon" and str(a.get("save_ab", "")) == "dex" and a.get("half") == true and str(a.get("type", "")) == "fire" and int(a.get("dc", 0)) == int(Breath.of(c).dc), a)
	ok("…not a spell: no Magic Resistance", a.get("magic", true) == false and a.get("spell", false) == false, a)
	var h: Array = all.filter(func(m): return str(m).contains("save_ab") and str(m).contains("dev2"))
	ok("an ally in it saves on their own", h.size() == 1 and not str(h[0]).contains("\"magic\": true"), h)
	ok("History: uses, not casts", all.any(func(m): return m.get("t") == "log" and str(m.e.get("k", "")) == "area" and str(CombatLog.words(m.e, Themes.get_theme("obsidian"))[0]).contains(" uses Breath Weapon")), all.filter(func(m): return m.get("t") == "log"))
	ok("one attack of the turn, one use", int(net.my_turn().get("attacks", 0)) == 1 and _left(c, "Breath Weapon") == 2 and net.my_turn().did == ["Breath Weapon"], [net.my_turn(), _left(c, "Breath Weapon")])
	ok("…the other attack is still there", net.act_block("attack") == "")
	net.my_turn().attacks = 2
	sh.breathe()
	await _frames(3)
	ok("both used: no breath", not _says("which shape?") and str(net.alert.text).contains("used"), net.alert)
	net.my_turn()["hasteAtk"] = true
	net.my_turn()["haste_at"] = net.weapon_swings(net.my_turn())
	sh.breathe()
	await _frames(3)
	ok("…nor in place of Haste's own attack", net.act_block("attack") == "" and not _says("which shape?") and str(net.alert.text).contains("Attack action"), net.alert)
	await _bye(sh)
	c = drake("2014", "Blue", 5)
	sh = await _sheet(net, c)
	sh.breathe()
	await _frames(8)
	for x in root.get_children():
		if x is Control and x.get("_modal") == true and not x.is_queued_for_deletion():
			x._finish({"cancel": true})
	await _frames(4)
	ok("2014: straight to the map; Cancel spends nothing", _left(c, "Breath Weapon") == 1 and not net.my_turn().get("action", false))
	sh.breathe()
	await _frames(8)
	for x in root.get_children():
		if x is Control and x.get("_modal") == true and not x.is_queued_for_deletion():
			x._finish({"monsters": [], "allies": [], "safe": {}, "feet": 30, "shape": "line", "origin": Vector2(6, 5), "mid": Vector2(6, 5), "from": null, "area": {}})
	await _frames(8)
	ok("…the whole action, and the one use", net.my_turn().get("action", false) == true and _left(c, "Breath Weapon") == 0, net.my_turn())
	Play.short_rest(c)
	ok("…back on a short rest", _left(c, "Breath Weapon") == 1)
	await _bye(sh)

# ---------- the fighter ----------

func _fighter() -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 13, [weapon("Longsword", "1d8", "Slashing")], "2024", {"features": [{"name": "Studied Attacks"}, {"name": "Tactical Shift"}, {"name": "Remarkable Athlete"}, {"name": "Second Wind"}], "speeds": {"walk": 30},
		"resources": [{"name": "Second Wind", "max": 3, "used": 0, "reset": "short"}], "state": {"damage": 20}})
	var sh = await _sheet(net, c)
	sent(net)
	sh._send_attack("Longsword", 9, false, 5, "slashing", false, {"rolls": []})
	await create_timer(0.3).timeout
	var a: Dictionary = attacks_in(sent(net))[0]
	ok("an attack goes with its History line's id", str(a.get("log", "")) != "", a)
	ok("no word on it yet: nothing", not sh._studies(net))
	await _verdict(net, a, {"miss": true, "taken": 0})
	ok("Studied Attacks: advantage after a miss", sh._studies(net))
	var rolled: Array = await sh._hit_roll(5, "Longsword", atk(c, "Longsword"))
	ok("…on the next attack roll, said", str(rolled).contains("Studied Attacks"), rolled)
	ok("…that one only", not sh._studies(net))
	sh._nat1_said("Longsword", ["", 6, 1, [], ""])
	ok("a natural 1 is a miss too", sh._studies(net))
	net.fight.round = 3
	ok("…to the end of my next turn", sh._studies(net))
	net.fight.cur = "holt"
	ok("…no longer", not sh._studies(net))
	net.fight.round = 2
	net.fight.cur = "eri"
	c.features.remove_at(0)
	sh._nat1_said("Longsword", ["", 6, 1, [], ""])
	sh._studied = {}
	sh._nat1_said("Longsword", ["", 6, 1, [], ""])
	ok("nobody else's", not sh._studies(net))
	# A Champion's critical hit.
	net.turn = {}
	net.my_turn()
	sent(net)
	sh._send_attack("Longsword", 25, true, 5, "slashing", false, {"rolls": [], "critical": true})
	await create_timer(0.3).timeout
	a = attacks_in(sent(net))[0]
	ok("a critical hit: no feet before the DM's word", net.free_walk_ft() == 0)
	await _verdict(net, a)
	ok("…then half the speed, with no opportunity attacks", net.free_walk_ft() == 15 and str(net.alert.text).contains("Remarkable Athlete"), [net.free_walk_ft(), net.alert])
	# Tactical Shift.
	net.turn.moved = 10
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	ui.set_character(c, "obsidian")
	await _frames()
	var e: Dictionary = Bonus.options(c, Rules.compute(c)).filter(func(x): return x.name == "Second Wind")[0]
	await ui._bonus_do(e, "Use")
	await _frames(3)
	ok("Second Wind: half the speed more, beside what was left of the other", net.free_walk_ft() == 20 and int(load("res://ui/turn_ui.gd").move_left(net.turn, {"walk": 30})[1]) == 60, [net.turn])
	ui._bonus_undo()
	ok("…not used after all: only the first is left", net.free_walk_ft() == 5 and int(load("res://ui/turn_ui.gd").move_left(net.turn, {"walk": 30})[1]) == 45, net.turn)
	await _bye(ui)
	await _bye(sh)

# ---------- the warlock ----------

func _lock(y: String, names: Array) -> Dictionary:
	return hero("Warlock", 14, [weapon("Longsword", "1d8", "Slashing")], y, {"features": names.map(func(n): return {"name": n}), "abilities": {"str": {"base": 10}, "cha": {"base": 18}},
		"resources": [{"name": "Hurl Through Hell", "max": 1, "used": 0, "reset": "long"}], "spellSlots": {"pact": {"max": 3, "used": 0, "level": 5}}})

func _warlock() -> void:
	ok("Repelling Blast: Eldritch Blast's, or the cantrip picked", ClassPlay.repels(_lock("2014", ["Repelling Blast"]), "Eldritch Blast") and not ClassPlay.repels(_lock("2024", []), "Eldritch Blast") \
		and ClassPlay.repels(hero("Warlock", 5, [], "2024", {"features": [{"name": "Repelling Blast (Fire Bolt)", "of": "Fire Bolt"}]}), "Fire Bolt") and not ClassPlay.repels(_lock("2014", ["Repelling Blast"]), "Longsword"))
	var net = Net.get_net(self)
	var c := _lock("2024", ["Repelling Blast", "Pact of the Blade", "Hurl Through Hell"])
	var sh = await _sheet(net, c)
	sent(net)
	sh._send_attack("Eldritch Blast", 19, false, 5, "force", false, {"rolls": [], "mastery": {}})
	await create_timer(0.3).timeout
	ok("…goes to the DM's device as a push", str(U.dg(attacks_in(sent(net))[0], "mastery").get("p", "")) == "Push")
	var a := atk(c, "Longsword")
	var got := {}
	var ask := func(): got["a"] = await sh._sacred_hit(a)
	ask.call()
	await _frames(6)
	ok("the pact weapon's damage: four types to pick from", ["Slashing", "Necrotic", "Psychic", "Radiant"].all(func(w): return _says(w)))
	_tap("Psychic")
	await _frames(6)
	ok("…the hit deals the one picked", str(got.get("a", {}).get("damage", "")) == "1d8+4 Psychic", got)
	var old := _lock("2014", ["Pact of the Blade"])
	ok("…2014's has no such choice", (await _picked_plain(sh, old)) == str(atk(old, "Longsword").damage))
	# Hurl Through Hell.
	var hu := ClassPlay.hurl(c)
	ok("2024: 8d10, a CHA save against the spell DC, Incapacitated", hu.dice == "8d10" and hu.how.save_ab == "cha" and int(hu.how.dc) == 8 + 4 + 5 and hu.how.cond == ["Incapacitated"] and hu.how.half == false, hu)
	var h14 := ClassPlay.hurl(_lock("2014", ["Hurl Through Hell"]))
	ok("2014: 10d10, no save", h14.dice == "10d10" and not h14.has("how") and str(h14.then).contains("next turn ends"), h14)
	ok("a fiend takes no damage", str(ClassPlay.hurl(c, "Fiend").dice).begins_with("0 "))
	var out_ := {"lines": [], "add": 0, "more": 0, "maybe": 0, "parts": []}
	await sh._turn_rider(a, false, out_, net, "Hurl Through Hell", hu, "slashing")
	sent(net)
	await _verdict(net, {"attack": "Longsword", "to": "Goblin", "to_id": "g1"})
	ok("asked once it hit", _says("Hurl Through Hell · through the lower planes?"))
	ok("(hurl it)", _tap("Hurl it · 8d10 psychic"))
	await create_timer(1.0).timeout
	var r: Array = attacks_in(sent(net))
	ok("…to the DM's device with its save", r.size() == 1 and str(r[0].attack) == "Hurl Through Hell" and r[0].save == true and str(r[0].save_ab) == "cha" and int(r[0].dmg) >= 8, r)
	ok("…its use spent; then a pact slot, 2024 only", _left(c, "Hurl Through Hell") == 0 and str(ClassPlay.hurl(c).get("slot", "")) == "pact")
	var used := _lock("2014", ["Hurl Through Hell"])
	used.resources[0].used = 1
	ok("…2014: once a long rest", ClassPlay.hurl(used) == {})
	await _bye(sh)

func _picked_plain(sh, c: Dictionary) -> String:
	var was: Dictionary = sh.ch
	sh.ch = c
	var a: Dictionary = await sh._sacred_hit(atk(c, "Longsword"))
	sh.ch = was
	return str(a.damage)

# The DM's device: a push of any size is 2014's.
func _pushed() -> void:
	ok("a Push of any size from a message", M.clean({"p": "Push", "any": true}).get("any", false) and not M.clean({"p": "Push"}).has("any"))
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var giant := {"id": "g1", "name": "Hill Giant", "art": "hill-giant", "hp": 100, "hp_max": 105, "ac": 13, "c": 11, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [giant, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	for any in [false, true]:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Eldritch Blast", "dmg": 5, "type": "force", "roll": 18, "nofx": true, "mastery": {"p": "Push", "mod": 0, "dc": 10}.merged({"any": true} if any else {})}, net)
		await _frames(2)
		ok("a huge giant: %s" % ("2014's Repelling Blast moves it 10 ft" if any else "too big for 2024's"), ([giant.c, giant.r] != [11, 10]) == any, [giant.c, giant.r])
