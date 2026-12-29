# What was left of the class pages after the SRD read (docs/srd/02 to 06, 2026-12-25): a dragonborn's Breath Weapon
# (core/breath.gd), Studied Attacks, Tactical Shift and a Champion's walk, Repelling Blast, the pact weapon's damage and
# Hurl Through Hell (core/class_play.gd), and what a paladin, a druid, a cleric, a monk and a ranger still lacked.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (class_leftovers): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Breath := preload("res://core/breath.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Bonus := preload("res://core/bonus.gd")
const Effects := preload("res://core/effects.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 173

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	_breath_rules()
	await _breathes()
	await _fighter()
	await _warlock()
	await _pushed()
	await _paladin()
	await _land()
	await _druid()
	await _cleric()
	await _monk()
	await _ranger()
	await _hunter()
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

# ---------- the Devotion paladin ----------

func _pal(y: String, lv: int, names: Array, more := {}) -> Dictionary:
	return hero("Paladin", lv, [], y, {"features": (["Aura of Protection", "Aura Expansion"] + names).map(func(n): return {"name": n}), "speeds": {"walk": 30},
		"abilities": {"cha": {"base": 18}}, "spellSlots": {"pact": null, "standard": [{"level": 5, "max": 2, "used": 0}]},
		"resources": [{"name": "Holy Nimbus", "max": 1, "used": 0, "reset": "long"}] if "Holy Nimbus" in names else []}.merged(more, true))

func _paladin() -> void:
	var net = Net.get_net(self)
	# Smite of Protection.
	var c := _pal("2024", 15, ["Smite of Protection"])
	var cha := int(Rules.compute(c).abilities.cha.mod)
	ClassPlay.smite_aura(c, "Bless", "f")
	ClassPlay.smite_aura(c, "Divine Smite", "")
	ok("another spell, or no fight: no cover in the aura", Effects.aura_of(c).size() == 2, Effects.aura_of(c))
	ClassPlay.smite_aura(c, "Divine Smite", "f")
	ok("Divine Smite cast: Half Cover in the aura", Effects.aura_of(c) == [maxi(1, cha), 30, [], true], Effects.aura_of(c))
	var c14 := _pal("2014", 15, ["Smite of Protection"])
	ClassPlay.smite_aura(c14, "Divine Smite", "f")
	ok("…2024's only", Effects.aura_of(c14).size() == 2)
	var tk := {}
	Net._set_aura(tk, Effects.aura_of(c))
	ok("…on the token as told", tk.aura == [maxi(1, cha), 30, [], true], tk)
	Net._set_aura(tk, [3, 10])
	ok("…and an older device's aura as before", tk.aura == [3, 10], tk)
	table_of(net, c)
	var toks: Array = c.maps[0].tokens
	toks.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 5, "r": 11})
	var cov := func(from: String, to: String) -> int: return int(TargetPick.cover_of(self, from, to).get("n", 0))
	ok("(no cover without it)", cov.call("g3", "holt") == 0, TargetPick.cover_of(self, "g3", "holt"))
	Net._set_aura(toks[0], Effects.aura_of(c))
	ok("an ally in the aura has Half Cover", cov.call("g3", "holt") == 2, TargetPick.cover_of(self, "g3", "holt"))
	ok("…against an area's save too", int(TargetPick.cover_of(self, "", "holt", Vector2(5.5, 14)).get("n", 0)) == 2)
	ok("…the paladin too, an enemy in it not", cov.call("g2", "eri") == 2 and cov.call("eri", "g1") == 0)
	toks[-1].r = 12
	ok("…not 35 ft away", cov.call("g3", "holt") == 0)
	net.lock_off = false
	net.fight.round = 2
	net.fight.cur = "eri"
	net.turn = {}
	net.my_turn()
	ok("…until the start of the next turn", Effects.aura_of(c).size() == 2)
	# Holy Nimbus.
	for y in ["2024", "2014"]:
		var p := _pal(y, 20, ["Holy Nimbus"])
		var k: Dictionary = Rules.compute(p)
		var dmg := int(k.abilities.cha.mod) + int(k.profBonus) if y == "2024" else 10
		ok("%s: off, no light" % y, Effects.nimbus(p).is_empty())
		table_of(net, p)
		net.lock_off = false
		net.fight.round = 2
		net.fight.cur = "eri"
		var ui = load("res://ui/turn_ui.gd").new()
		root.add_child(ui)
		ui.net = net
		ui.active = true
		ui.set_character(p, "obsidian")
		await _frames()
		var e: Dictionary = Bonus.options(p, Rules.compute(p)).filter(func(x): return x.name == "Holy Nimbus")[0]
		await ui._bonus_do(e, "Start")
		await _frames(3)
		ok("%s: on, its use and its %s" % [y, "bonus action" if y == "2024" else "action"], Effects.nimbus(p) == [dmg, 30] and _left(p, "Holy Nimbus") == 0 and net.my_turn().bonus == (y == "2024") and net.my_turn().action == (y == "2014"), [Effects.nimbus(p), net.my_turn()])
		ok("%s: the save card's reminder" % y, str(Rules.compute(p).defenses.advantages).contains("Holy Nimbus"), Rules.compute(p).defenses.advantages)
		var burns := func(cur: String, round: int) -> Array:
			sent(net)
			net.fight.cur = cur
			net.fight.round = round
			net._nimbus_turn()
			net._nimbus_turn()
			return attacks_in(sent(net))
		var b: Array = burns.call("g1", 2)
		ok("%s: an enemy starts its turn in it: once, %d radiant" % [y, dmg], b.size() == 1 and int(b[0].dmg) == dmg and str(b[0].type) == "radiant" and str(b[0].to_id) == "g1" and b[0].save == false, b)
		ok("%s: …again a round later" % y, (burns.call("g1", 3) as Array).size() == 1)
		ok("%s: …not at the paladin's own turn" % y, (burns.call("eri", 4) as Array).is_empty())
		p.maps[0].tokens[1].c = 12
		ok("%s: …nor 35 ft away" % y, (burns.call("g1", 5) as Array).is_empty())
		p.maps[0].tokens[1].c = 6
		p.state["fxAt"] = {"Holy Nimbus": {"fight": "f1", "round": 1}}
		var last := 101 if y == "2024" else 11
		ok("%s: its time" % y, Effects.prune(p, "f1", last - 1, true).is_empty() and Effects.prune(p, "f1", last, true) == ["Holy Nimbus"])
		var again := Effects.set_on(p, "Holy Nimbus", true)
		if y == "2024":
			ok("2024: once more for a level 5 slot", again.contains("a level 5 spell slot") and Effects.is_on(p, "Holy Nimbus") and int(p.spellSlots.standard[0].used) == 1, again)
			Play._state(p)["conditions"] = [{"name": "Incapacitated"}]
			ok("2024: …none while the aura is off", Effects.nimbus(p).is_empty())
		else:
			ok("2014: once a long rest", again.begins_with("No ") and not Effects.is_on(p, "Holy Nimbus"), again)
		await _bye(ui)
	ok("one made in the app has its use", Maker.sub_uses("2014", "Oath of Devotion", 20)[0].name == "Holy Nimbus" and Maker.sub_uses("2024", "Oath of Devotion", 19).is_empty())
	# Purity of Spirit, 2014's.
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var foe := {"id": "g1", "name": "Bones", "art": "skeleton", "ed": "2014", "hp": 13, "hp_max": 13, "target": "eri", "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [foe, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}]}]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var dis := func(who: Dictionary, art: String) -> bool:
		net.sheets["dev1"] = who
		foe.art = art
		var st: Dictionary = Monsters.of(foe)
		var hit: Dictionary = st.actions.filter(func(x): return x.has("hit"))[0]
		return str(load("res://ui/dm_card.gd").adv_rules(mv, foe, st, hit)).contains("Purity of Spirit")
	ok("Purity of Spirit: an undead has disadvantage", dis.call(_pal("2014", 15, ["Purity of Spirit"]), "skeleton"))
	ok("…a goblin hasn't, nor on anyone else", not dis.call(_pal("2014", 15, ["Purity of Spirit"]), "goblin") and not dis.call(_pal("2014", 15, []), "skeleton"))
	await _bye(mv)

# ---------- the Land druid, the cleric ----------

# Made at a level, then on to another, one level with these picks.
func _grown(y: String, cls: String, sub: String, at: int, to: int, picks: Dictionary) -> Dictionary:
	var c := Maker.make({"year": y, "class": cls, "subclass": sub, "level": at})
	for l in range(at + 1, to + 1):
		Maker.level(c, {"class": cls, "picks": picks} if l == at + 1 else {"class": cls})
	return c

func _names(c: Dictionary) -> Array:
	return c.spells.filter(func(x): return x.get("alwaysPrepared", false)).map(func(x): return str(x.name))

func _ward(c: Dictionary) -> Array:
	return c.modifiers.filter(func(m): return m.type == "resistance" and str(m.get("from", m.get("source", ""))) == "Nature's Ward").map(func(m): return m.subType)

func _land() -> void:
	for y in Maker.LANDS:
		for l in Maker.LANDS[y]:
			var bad: Array = Maker.LANDS[y][l].reduce(func(a, b): return a + b, []).filter(func(n): return load("res://core/srd_spells.gd").find(n, y).is_empty())
			ok("%s %s: every spell is in the free rules" % [y, l], bad.is_empty(), bad)
	var c14 := _grown("2014", "Druid", "Land", 2, 5, {"land": ["Swamp"]})
	ok("2014: the land picked at level 3 says the spells", "Acid Arrow" in _names(c14) and "Stinking Cloud" in _names(c14) and not "Barkskin" in _names(c14), _names(c14))
	var plain := Maker.make({"year": "2014", "class": "Druid", "subclass": "Land", "level": 5})
	ok("…the forest unless they say", "Barkskin" in _names(plain) and Maker.land(plain) == "Forest", _names(plain))
	ok("…for good", Maker.land_class(c14) == -1)
	ok("Land's Stride: the save card's reminder, from level 6", str(Rules.compute(Maker.make({"year": "2014", "class": "Druid", "subclass": "Land", "level": 6})).defenses.advantages).contains("Entangle") and not str(Rules.compute(plain).defenses.advantages).contains("Entangle"))
	var c := Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": 10})
	ok("2024: temperate first", "Misty Step" in _names(c) and "Tree Stride" in _names(c) and _ward(c) == ["lightning"], [_names(c), _ward(c)])
	var n: int = c.spells.size()
	Maker.change_land(c, "Arid")
	ok("another after a long rest: its spells on, the old ones off", ["Blur", "Burning Hands", "Fire Bolt", "Fireball", "Blight", "Wall of Stone"].all(func(x): return x in _names(c)) and not "Misty Step" in _names(c) and not "Tree Stride" in _names(c), _names(c))
	ok("…and Nature's Ward's damage", _ward(c) == ["fire"], _ward(c))
	Maker.change_land(c, "Temperate")
	ok("…and back", c.spells.size() == n and _ward(c) == ["lightning"] and not "Fireball" in _names(c), [c.spells.size(), n])
	var net = Net.get_net(self)
	var sh = await _sheet(net, c)
	sh._land_ask()
	await _frames(3)
	ok("asked as a long rest ends", _tap("Polar"), true)
	await _frames(4)
	ok("…a tap changes it", Maker.land(c) == "Polar" and "Cone of Cold" in _names(c), _names(c))
	await _bye(sh)

func _druid() -> void:
	var net = Net.get_net(self)
	var c := Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": 10})
	c.id = "eri"
	var sh = await _sheet(net, c)
	sent(net)
	var acts: Array = sh.feature_acts().map(func(x): return x.name)
	ok("Wild Companion and Land's Aid in the Action list", acts == ["Wild Companion", "Land's Aid"], acts)
	var wild := _left(c, "Wild Shape")
	sh.companion()
	await _frames(3)
	ok("Wild Companion asks what it takes", _says("A Wild Shape") and _says("A level 1 slot"))
	_tap("A Wild Shape (%d left)" % wild)
	await create_timer(0.6).timeout
	ok("…a Wild Shape: Find Familiar with it, no slot, as the action", _left(c, "Wild Shape") == wild - 1 and int(c.spellSlots.standard[0].used) == 0 and net.my_turn().action == true, [_left(c, "Wild Shape"), wild, net.my_turn()])
	ok("…and off the sheet again", not c.spells.any(func(x): return x.name == "Find Familiar"))
	net.turn = {}
	sh.companion()
	await _frames(3)
	_tap("A level 1 slot")
	await create_timer(0.6).timeout
	ok("…or a slot", _left(c, "Wild Shape") == wild - 1 and int(c.spellSlots.standard[0].used) == 1, c.spellSlots)
	ok("…this turn's one slot", (net.my_turn().get("spells", []) as Array).any(func(x): return x.slot), net.my_turn())
	# Land's Aid.
	net.turn = {}
	sent(net)
	sh.lands_aid()
	await _frames(12)
	var st: Node = null
	for x in root.get_children():
		if x is Control and x.get("_modal") == true and not x.is_queued_for_deletion():
			st = x
	ok("Land's Aid: placed on the map first", st != null and _left(c, "Wild Shape") == wild - 1)
	st._finish({"monsters": [{"id": "g1", "name": "Goblin", "c": 6, "r": 5}], "allies": [{"id": "h", "name": "Holt", "owner": "dev2", "c": 6, "r": 6}], "safe": {"h": true}, "feet": 10, "shape": "sphere", "origin": Vector2(6, 5), "mid": Vector2(6, 5), "from": null,
		"area": {"shape": "sphere", "size": 10, "at": Vector2(6, 5.5)}})
	await _frames(6)
	ok("…who it heals", _tap("Holt"))
	await create_timer(2.5).timeout
	var all := sent(net)
	var a: Dictionary = attacks_in(all)[0] if attacks_in(all).size() else {}
	ok("…a CON save for the goblin, half necrotic", str(a.get("attack", "")) == "Land's Aid" and a.get("save_ab") == "con" and a.get("half") == true and a.get("type") == "necrotic" and int(a.get("dmg", 0)) in range(3, 19) and int(a.get("dc", 0)) == int(Rules.compute(c).casting[0].dc), a)
	ok("…Holt healed, not hurt", all.any(func(m): return str(m.get("to", "")) == "dev2" and str(m).contains("healing 3d6")) and not all.any(func(m): return str(m).contains("save_ab") and str(m).contains("dev2")), all.filter(func(m): return str(m).contains("save_ab")))
	ok("…a Wild Shape and the action", _left(c, "Wild Shape") == wild - 2 and net.my_turn().action == true, net.my_turn())
	ok("the dice by level", ["2d6", "3d6", "4d6"] == [3, 10, 14].map(func(l): return ClassPlay.lands_aid(Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "level": l})).dice))
	await _bye(sh)

func _cleric() -> void:
	var net = Net.get_net(self)
	var c := Maker.make({"year": "2024", "class": "Cleric", "level": 10})
	c.id = "eri"
	var sh = await _sheet(net, c)
	ok("Divine Intervention: a use, with its button", _left(c, "Divine Intervention") == 1 and sh._slots_chip("Divine Intervention") != null)
	ok("(level 5 and under, no reactions)", "Raise Dead" in ClassPlay.intervene_spells(5) and "Spirit Guardians" in ClassPlay.intervene_spells(3))
	var before: Array = c.spellSlots.standard.map(func(x): return int(x.used))
	sh.intervene("res:%d" % c.resources.find_custom(func(r): return r.name == "Divine Intervention"))
	await _frames(3)
	_tap("Level 2")
	await _frames(4)
	ok("…a level, then the spell", _tap("Silence"))
	await create_timer(0.6).timeout
	ok("…a Silence is placed on the table's map first; Cancel there: nothing is used", _tap("Cancel") and _left(c, "Divine Intervention") == 1 and Play.concentration(c) == "", _left(c, "Divine Intervention"))
	await _frames(4)
	sh.intervene("res:%d" % c.resources.find_custom(func(r): return r.name == "Divine Intervention"))
	await _frames(3)
	_tap("Level 2")
	await _frames(4)
	_tap("Silence")
	await create_timer(0.6).timeout
	var still: Array = root.get_children().filter(func(x): return x.get("_cast_l") is Label)
	ok("…placed", still.size() == 1 and _tap(str(still[0]._cast_l.text)), still.size())
	await create_timer(1.0).timeout
	ok("…on everyone's map, from its line in History", net.combat_log.any(func(l): return l.get("veil") is Dictionary and str(l.veil.get("k", "")) == "hush"), net.combat_log.slice(-3))
	ok("…cast with no slot, once a long rest", _left(c, "Divine Intervention") == 0 and c.spellSlots.standard.map(func(x): return int(x.used)) == before and Play.concentration(c) == "Silence", [_left(c, "Divine Intervention"), c.state])
	Play.long_rest(c)
	ok("…back after it", _left(c, "Divine Intervention") == 1)
	ClassPlay.intervened(c, 2)
	Play.set_used(c, "res:%d" % c.resources.find_custom(func(r): return r.name == "Divine Intervention"), 1)
	Play.long_rest(c)
	ok("after a Wish: not after one", _left(c, "Divine Intervention") == 0)
	Play.long_rest(c)
	ok("…after the last", _left(c, "Divine Intervention") == 1)
	await _bye(sh)
	# 2014's d100: sure at 20.
	var old := Maker.make({"year": "2014", "class": "Cleric", "level": 20})
	old.id = "eri"
	sh = await _sheet(net, old)
	sent(net)
	sh.intervene("res:%d" % old.resources.find_custom(func(r): return r.name == "Divine Intervention"))
	await create_timer(0.6).timeout
	ok("2014 at 20: it succeeds, the action used", net.my_turn().action == true and int(old.state.get("intervened", 0)) == 7 and str(sent(net)).contains("your deity intervenes"), [old.state, net.my_turn()])
	for i in 6:
		Play.long_rest(old)
	ok("…not again for 7 days", _left(old, "Divine Intervention") == 0)
	Play.long_rest(old)
	ok("…then it is", _left(old, "Divine Intervention") == 1)
	await _bye(sh)
	old = Maker.make({"year": "2014", "class": "Cleric", "level": 10})
	old.id = "eri"
	sh = await _sheet(net, old)
	sent(net)
	sh.intervene("res:%d" % old.resources.find_custom(func(r): return r.name == "Divine Intervention"))
	await create_timer(1.5).timeout
	var said := str(sent(net))
	ok("2014 at 10: a d100, in History", _left(old, "Divine Intervention") == 0 and said.contains("Divine Intervention") and (old.state.has("intervened") == said.contains("your deity intervenes")), said)
	await _bye(sh)
	# Improved Blessed Strikes.
	c = _grown("2024", "Cleric", "Life Domain", 6, 14, {"blessed": ["Potent Spellcasting"]})
	c.id = "eri"
	c.identity.name = "Eri"
	var i: int = c.spells.find_custom(func(x): return x.name == "Sacred Flame")
	var n := ClassPlay.vitality(c, c.spells[i])
	ok("twice the Wisdom modifier, from level 14, with Potent Spellcasting", n == 2 * int(Rules.compute(c).abilities.wis.mod) and n > 0
		and ClassPlay.vitality(_grown("2024", "Cleric", "Life Domain", 6, 13, {"blessed": ["Potent Spellcasting"]}), c.spells[i]) == 0
		and ClassPlay.vitality(_grown("2024", "Cleric", "Life Domain", 6, 14, {"blessed": ["Divine Strike"]}), c.spells[i]) == 0, n)
	sh = await _sheet(net, c)
	sh._send_attack("Sacred Flame", null, false, 9, "radiant", true, {"rolls": []})
	await create_timer(0.3).timeout
	ok("nothing before the DM's word", not _says("temporary hit points?"))
	await _verdict(net, attacks_in(sent(net))[0])
	ok("it dealt damage: who gets them", _says("who gets %d temporary hit points?" % n) and _tap("You"))
	await _frames(4)
	ok("…theirs", int(c.state.get("tempHp", 0)) == n, c.state)
	sh._send_attack("Sacred Flame", null, false, 5, "radiant", true, {"rolls": []})
	await create_timer(0.3).timeout
	await _verdict(net, attacks_in(sent(net))[0], {"taken": 0})
	ok("no damage, none", not _says("temporary hit points?"))
	await _bye(sh)

# ---------- the monk, the ranger ----------

func _mon(y: String, lv: int, names: Array, used := 0) -> Dictionary:
	return hero("Monk", lv, [], y, {"features": names.map(func(n): return {"name": n}), "speeds": {"walk": 30}, "state": {"damage": 30},
		"resources": [{"name": "Focus Points" if y == "2024" else "Ki Points", "max": lv, "used": used, "reset": "short"}, {"name": "Uncanny Metabolism", "max": 1, "used": 0, "reset": "long"}]})

func _bar(net, c: Dictionary) -> Node:
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	ui.set_character(c, "obsidian")
	await _frames()
	return ui

func _row_of(c: Dictionary, n: String) -> Dictionary:
	return Bonus.options(c, Rules.compute(c)).filter(func(x): return x.name == n)[0]

func _monk() -> void:
	var net = Net.get_net(self)
	var c := _mon("2024", 18, ["Superior Defense", "Uncanny Metabolism", "Monk's Focus", "Fleet Step"])
	ok("Superior Defense: 3 points, resistance to all but force", Effects.set_on(c, "Superior Defense", true, "f1", 1) == "" and _left(c, "Focus Points") == 15 and Effects.resists(c).size() == 12 and not "Force" in Effects.resists(c), [Effects.resists(c), c.resources])
	ok("…over after a minute", Effects.prune(c, "f1", 10, true).is_empty() and Effects.prune(c, "f1", 11, true) == ["Superior Defense"])
	Effects.set_on(c, "Superior Defense", true, "f1", 1)
	Play.set_condition(c, "Stunned", true)
	ok("…or Incapacitated", Effects.resists(c).is_empty())
	Play.set_condition(c, "Stunned", false)
	c.resources[0].used = 16
	ok("…not with 2 points", Effects.set_on(c, "Superior Defense", true).begins_with("No") and not Effects.is_on(c, "Superior Defense") and _left(c, "Focus Points") == 2)
	# Uncanny Metabolism.
	var sh = await _sheet(net, c)
	net.fight.round = 3
	ok("Uncanny Metabolism: as initiative is rolled, no later", not sh.feature_acts().any(func(x): return x.name == "Uncanny Metabolism"))
	net.fight.round = 1
	ok("…its button in round 1", sh._slots_chip("Uncanny Metabolism") != null)
	var hp := int(Rules.compute(c).hitPoints.current)
	sh.metabolize()
	await create_timer(1.2).timeout
	var got := int(Rules.compute(c).hitPoints.current) - hp
	ok("…all the points, and the die + the level healed, once", _left(c, "Focus Points") == 18 and got >= 19 and got <= 30 and _left(c, "Uncanny Metabolism") == 0 and ClassPlay.metabolism(c).is_empty(), [got, c.resources])
	# Fleet Step.
	net.turn = {}
	ok("no bonus action yet: no Fleet Step", not ClassPlay.fleet(c, net.my_turn()))
	net.turn_use("bonus", "Bonus: Patient Defense: Disengage")
	ok("Fleet Step: Step of the Wind after it", ClassPlay.fleet(c, net.my_turn()))
	var ui = await _bar(net, c)
	ui._bonus_list()
	await _frames(3)
	ok("…the list says so", _says("Fleet Step: Step of the Wind is still yours"))
	ui._close_pop()
	net.my_turn().did.clear()
	await ui._bonus_do(_row_of(c, "Patient Defense"), "Disengage + Dodge")
	await ui._bonus_do(_row_of(c, "Step of the Wind"), "Dash + Disengage")
	ok("…a point each, and no third", _left(c, "Focus Points") == 16 and not ClassPlay.fleet(c, net.my_turn()), [c.resources[0], net.my_turn()])
	ui._bonus_undo()
	ok("…not used after all: both points back", _left(c, "Focus Points") == 18, c.resources[0])
	await _bye(ui)
	await _bye(sh)
	# Empty Body.
	var m := _mon("2014", 18, ["Empty Body", "Ki"])
	table_of(net, m)
	net.lock_off = false
	net.fight.round = 2
	net.fight.cur = "eri"
	ui = await _bar(net, m)
	await ui._bonus_do(_row_of(m, "Empty Body"), "Start")
	ok("Empty Body: 4 ki and the action, Invisible and resistant", _left(m, "Ki Points") == 14 and net.my_turn().action == true and net.my_turn().bonus == false and Play.has_condition(m, "Invisible") and Effects.resists(m).size() == 12, [m.state, m.resources, net.my_turn()])
	ui._bonus_undo("act_undo")
	ok("…not used after all: all of it back", _left(m, "Ki Points") == 18 and net.my_turn().action == false and not Play.has_condition(m, "Invisible"), [m.state, m.resources])
	Effects.set_on(m, "Empty Body", true, "f1", 1)
	ok("…a minute, its Invisible with it", Effects.prune(m, "f1", 11, true) == ["Empty Body"] and not Play.has_condition(m, "Invisible"), m.state)
	Effects.set_on(m, "Empty Body", true, "f1", 1)
	Play.end_of_fight(m, "f1")
	ok("…or the fight", not Play.has_condition(m, "Invisible") and not Effects.is_on(m, "Empty Body"), m.state)
	Effects.set_on(m, "Empty Body", true)
	var undo := Play.time_up(m, [{"what": "fx", "key": "Empty Body"}])
	ok("…or the DM's clock", not Play.has_condition(m, "Invisible") and not Effects.is_on(m, "Empty Body"), m.state)
	Play.time_up_back(m, undo)
	ok("…and back with the time taken back", Play.has_condition(m, "Invisible") and Effects.is_on(m, "Empty Body"), m.state)
	Effects.set_on(m, "Empty Body", false)
	await _bye(ui)

func _ranger() -> void:
	var net = Net.get_net(self)
	var c := hero("Ranger", 15, [], "2024", {"features": [{"name": "Nature's Veil"}, {"name": "Superior Hunter's Defense", "description": "When you take damage, you can take a Reaction"}], "speeds": {"walk": 30},
		"resources": [{"name": "Nature's Veil", "max": 3, "used": 0, "reset": "long"}]})
	table_of(net, c)
	net.lock_off = false
	net.fight.round = 2
	net.fight.cur = "eri"
	sent(net)
	var ui = await _bar(net, c)
	await ui._bonus_do(_row_of(c, "Nature's Veil"), "Use")
	var ops := sent(net).filter(func(m): return str(m).contains("Invisible") and str(m).contains("\"cond\""))
	ok("Nature's Veil: Invisible for this turn and the next", Play.has_condition(c, "Invisible") and _left(c, "Nature's Veil") == 2 and ops.size() >= 1 and str(ops[0]).contains("\"left\": 2"), ops)
	var f := {"id": "f", "round": 1, "cur": "a", "list": [{"id": "a", "dev": "d1", "name": "A", "init": 20, "d": 1, "tie": 1, "conds": []}, {"id": "b", "dev": "d2", "name": "B", "init": 10, "d": 1, "tie": 1, "conds": []}]}
	Fight.set_cond(f, "a", "Invisible", true, 2)
	Fight.next(f)
	Fight.next(f)
	ok("…still there on the next turn", Fight.entry(f, "a").conds.any(func(x): return x.n == "Invisible") and f.cur == "a", f)
	Fight.next(f)
	ok("…gone at its end", not Fight.entry(f, "a").conds.any(func(x): return x.n == "Invisible"), f)
	ui._bonus_undo()
	ok("…not used after all", not Play.has_condition(c, "Invisible") and _left(c, "Nature's Veil") == 3)
	await _bye(ui)
	# Superior Hunter's Defense.
	var h := {"from": "Goblin", "attack": "Scimitar", "dmg": 9, "taken": 9, "type": "slashing", "roll": 18, "hp_was": 40, "hp": 31, "kind": "melee"}
	var r: Array = load("res://core/reactions.gd").for_hit(c, "slashing", h).filter(func(x): return x.name == "Superior Hunter's Defense")
	ok("Superior Hunter's Defense is offered", r.size() == 1 and r[0].effect == "halve", r)
	var msg: Dictionary = load("res://core/reactions.gd").use(c, r[0].merged({"turn_key": net._turn_key()}), h)
	ok("…half of it back, and resistance to that type", int(msg.back) == 5 and Effects.resists(c) == ["Slashing"], [msg, Effects.resists(c)])
	net._buzz_turn()
	ok("…all this turn", Effects.resists(c) == ["Slashing"])
	net.fight.cur = "g1"
	net._buzz_turn()
	ok("…no longer", Effects.resists(c).is_empty(), c.state)
	var c14: Dictionary = c.duplicate(true)
	c14.meta.rules = "2014"
	ok("2014's feature by that name is another", load("res://core/reactions.gd").for_hit(c14, "slashing", h).filter(func(x): return x.name == "Superior Hunter's Defense").is_empty())
	# Superior Hunter's Prey.
	c = hero("Ranger", 11, [weapon("Longsword", "1d8", "Slashing")], "2024", {"features": [{"name": "Superior Hunter's Prey"}],
		"spells": [load("res://core/srd_spells.gd").find("Hunter's Mark", "2024").duplicate(true).merged({"prepared": true, "source": "Ranger", "ability": "wis"}, true)],
		"state": {"concentration": "Hunter's Mark", "mark": {"spell": "Hunter's Mark", "id": "g1", "name": "Goblin"}}})
	ok("Superior Hunter's Prey: the mark's dice, on the marked one only", ClassPlay.prey(c, "g1") == "1d6" and ClassPlay.prey(c, "g2") == "", [ClassPlay.prey(c, "g1"), c.state])
	var sh = await _sheet(net, c)
	sent(net)
	sh._send_attack("Longsword", 18, false, 7, "slashing", false, {"rolls": []})
	await create_timer(0.3).timeout
	await _verdict(net, attacks_in(sent(net))[0])
	ok("…once it's hurt: who else?", _says("who else does the mark hurt?") and _says("Grik") and _tap("Far one"))
	await create_timer(1.5).timeout
	var a: Array = attacks_in(sent(net))
	ok("…its force damage to that one", a.size() == 1 and str(a[0].to_id) == "g3" and str(a[0].type) == "force" and int(a[0].dmg) in range(1, 7), a)
	sh._send_attack("Longsword", 18, false, 7, "slashing", false, {"rolls": []})
	await create_timer(0.3).timeout
	await _verdict(net, attacks_in(sent(net))[0])
	ok("…once a turn", not _says("who else does the mark hurt?"))
	await _bye(sh)

# The DM's card: a Hunter's Multiattack Defense.
func _hunter() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	var foe := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 13, "hp_max": 13, "target": "eri", "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [foe, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}]}]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	net.fight.cur = "g1"
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var st: Dictionary = Monsters.of(foe)
	var hit: Dictionary = st.actions.filter(func(x): return x.has("hit"))[0]
	var am := func(y: String) -> Dictionary:
		net.sheets["dev1"] = hero("Ranger", 7, [], y, {"features": [{"name": "Multiattack Defense"}]})
		return load("res://ui/dm_card.gd").adv_rules(mv, foe, st, hit)
	ok("Multiattack Defense: nothing before a hit", int(am.call("2014").ac_plus) == 0 and not str(am.call("2024")).contains("Multiattack Defense"))
	load("res://ui/dm_card.gd").send_parked(mv, foe, {"send": {"to": "Eri", "attack": "Scimitar", "dmg": 4, "type": "slashing", "roll": 18, "ac": 14, "to_dev": "dev1", "to_id": "eri"}})
	ok("…2014: +4 AC against that one's next attacks", int(am.call("2014").ac_plus) == 4, am.call("2014"))
	ok("…2024: disadvantage on them", int(am.call("2024").ac_plus) == 0 and str(am.call("2024")).contains("Multiattack Defense"), am.call("2024"))
	net.fight.round = int(net.fight.round) + 1
	ok("…that turn only", int(am.call("2014").ac_plus) == 0)
	await _bye(mv)
