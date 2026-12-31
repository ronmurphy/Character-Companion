# The cantrips of both free rules (docs/srd/spells-0.md): True Strike's own attack, Produce Flame's light and hurl apart,
# Shillelagh on the staff, Guidance's and Resistance's d4, and what a hit or a failed save leaves on the creature
# (core/mastery.gd OF_SPELL, core/fight.gd mast_put). Through tests/all.sh (cantrips): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const ItemPlay := preload("res://core/item_play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const Again := preload("res://core/again.gd")
const Walls := preload("res://core/walls.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 125

const WISE := {"str": {"base": 8}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 18}, "cha": {"base": 18}}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	_staff()
	await _strike()
	await _flame()
	await _guided()
	await _sorcery()
	_marks()
	await _on_it()
	await _buttons()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("cantrips: %d failed" % failed)
	quit(1 if failed else 0)

static func spell(n: String, y: String, cn := "Druid", ab := "wis") -> Dictionary:
	var e: Dictionary = SrdSpells.find(n, y).duplicate(true)
	e.merge({"source": cn, "ability": ab, "prepared": true, "alwaysPrepared": false, "usesSlot": int(e.level) > 0, "uses": null}, true)
	return e

static func caster(cls: String, lv: int, y: String, names: Array, items := []) -> Dictionary:
	var ab := "wis" if cls == "Druid" else "cha"
	return hero(cls, lv, items, y, {"abilities": WISE.duplicate(true), "features": [], "spells": names.map(func(n): return spell(n, y, cls, ab))})

func shown(net, c: Dictionary) -> Control:
	table_of(net, c)
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

# A new turn of theirs, with nothing sent yet.
func fresh(net) -> void:
	net.turn = {}
	net._out.clear()

# What the attack rolled with each seed sent, till one isn't a natural 1.
func hit_of(net, go: Callable) -> Dictionary:
	for i in 60:
		seed(i)
		fresh(net)
		await go.call()
		await _frames(2)
		var l := attacks_in(sent(net))
		if l.size() and not l[0].get("nat1", false):
			return l[0]
	return {}

# The question on the screen (the last thing put on it), answered.
func asked(w: String) -> Control:
	var l := _labels(root).filter(func(x): return str(x.text) == w and x.is_visible_in_tree())
	return l[-1] if l.size() else null

func tap_word(w: String) -> void:
	for i in 60:
		await _frames(1)
		var c := asked(w)
		if c != null and _up(c) != null and _up(c).get_parent() is HFlowContainer:
			tap(_up(c))
			return
	print("(no question with %s)" % w)

# ---------- the words, and who's asked ----------

func _words() -> void:
	var small: Array = SrdSpells.data()["2024"].values().filter(func(e): return int(e.level) == 0)
	ok("2024's cantrips that grow say Cantrip Upgrade, not a slot", small.filter(func(e): return str(e.description).contains("<strong>Cantrip Upgrade.</strong>")).size() == 15 and not small.any(func(e): return str(e.description).contains("Spell Slot")))
	ok("…a spell with slots still says so", str(SrdSpells.find("Fireball", "2024").description).contains("Using a Higher-Level Spell Slot."))
	var reach := func(n: String, y: String) -> int:
		return TargetPick.spell_reach(Rules.compute(caster("Druid", 5, y, [n])).spells[0])
	ok("2014's Resistance and Light aren't aimed at a foe", reach.call("Resistance", "2014") == -1 and reach.call("Light", "2014") == -1, [reach.call("Resistance", "2014"), reach.call("Light", "2014")])
	ok("…nor Bless and Haste, whose words name a saving throw too", [reach.call("Bless", "2014"), reach.call("Bless", "2024"), reach.call("Haste", "2014")] == [-1, -1, -1])
	var own := caster("Druid", 5, "2014", ["Light"])
	own.spells[0].merge({"name": "Old Hex", "save": null, "description": "The target must succeed on a DC 14 Wisdom saving throw or fall asleep."}, true)
	ok("a spell whose save is only in its words is still aimed", TargetPick.spell_reach(Rules.compute(own).spells[0]) == 5)

# ---------- Shillelagh ----------

func _staff() -> void:
	var kit := [weapon("Quarterstaff", "1d6", "Bludgeoning", ["Versatile"], {"versatile": "1d8", "category": "simple"}), weapon("Longsword", "1d8", "Slashing")]
	for y in ["2014", "2024"]:
		var c := caster("Druid", 1, y, ["Shillelagh"], kit.duplicate(true))
		ok(y + ": the staff before Shillelagh: Strength", str(atk(c, "Quarterstaff").damage).begins_with("1d8-1") and int(atk(c, "Quarterstaff").toHit) == 1, atk(c, "Quarterstaff"))
		ItemPlay.add_spell(c, {"name": "Shillelagh", "from": ""})
		var a := atk(c, "Quarterstaff")
		ok("…with it: Wisdom and a d8", str(a.damage) == "1d8+4 Bludgeoning" and int(a.toHit) == 6 and str(a.ab) == "wis", a)
		ok("…not the sword", int(atk(c, "Longsword").toHit) == 1 and not str(atk(c, "Longsword").notes).contains("Shillelagh"))
		ok("…and it's magical", str(a.stuff) == "magic", a.stuff)
		var dice := []
		for lv in [4, 5, 11, 17]:
			c.classes[0].level = lv
			dice.append(str(atk(c, "Quarterstaff").damage).get_slice("+", 0))
		ok("…its die by level", dice == (["1d8", "1d8", "1d8", "1d8"] if y == "2014" else ["1d8", "1d10", "1d12", "2d6"]), dice)
		ok("…force in 2024, if they like", atk(c, "Quarterstaff").either == (["force"] if y == "2024" else []), atk(c, "Quarterstaff").either)
		c.abilities.str.base = 20
		ok("…\"you can\": Strength when it's better", str(atk(c, "Quarterstaff").ab) == "str")

# ---------- True Strike, 2024 ----------

func _strike() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := caster("Bard", 11, "2024", ["True Strike"], [weapon("Longsword", "1d8", "Slashing"), weapon("Longbow", "1d8", "Piercing", ["Ammunition", "Two-Handed"], {"attack": "ranged", "range": 150, "longRange": 600})])
	var sh = await shown(net, c)
	var r: Dictionary = await hit_of(net, func():
		var go := func(): sh._cast(0, -1)
		go.call()
		await tap_word("Longsword")
		await tap_word("Radiant"))
	ok("2024's True Strike makes the weapon's attack", str(r.get("attack", "")) == "Longsword" and int(r.get("roll", 0)) - int(sh._last_d20.d) == 8, r)
	ok("…radiant if they like, and 2d6 more at level 11", str(r.get("type", "")) == "radiant" and str(r.get("rolls", "")).contains("True Strike: 2d6"), r.get("rolls"))
	ok("…with Charisma in its damage", str(r.get("rolls", "")).contains("+ 4"), r.get("rolls"))
	var tu: Dictionary = net.my_turn()
	ok("…for the action, once, as a cantrip cast", tu.get("action", false) == true and int(tu.get("attacks", 0)) == 0 and tu.get("spells", []).size() == 1, tu)
	fresh(net)
	await _frames(2)
	var go := func(): sh._cast(0, -1)
	go.call()
	await _frames(4)
	ok("…with several weapons it asks which", _label("True Strike · with which weapon?") != null and _label("Longbow") != null)
	sh.queue_free()
	await _frames()
	c.abilities.str.base = 20
	ok("…always by the casting ability, a better Strength or not", str(Rules.compute(c.merged({"strike": "Longsword"}, true)).attacks.filter(func(x): return x.name == "Longsword")[0].ab) == "cha")
	ok("nothing of it stays on the sheet", str(atk(c, "Longsword").ab) == "str" and not c.has("strike"))

# ---------- Produce Flame ----------

func _flame() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := caster("Druid", 5, y, ["Produce Flame"])
		var sh = await shown(net, c)
		ok(y + ": Produce Flame is hurled %s" % ("60 ft" if y == "2024" else "30 ft"), TargetPick.attack_reach(atk(c, "Produce Flame")) == (60 if y == "2024" else 30), atk(c, "Produce Flame"))
		fresh(net)
		if y == "2014":
			var go := func(): sh._cast(0, -1)
			go.call()
			await tap_word("Keep it lit")
		else:
			ok("…2024: nothing to hurl before it's cast", atk(c, "Produce Flame").has("off"))
			await sh._cast(0, -1)
		await _frames(4)
		var tu: Dictionary = net.my_turn()
		ok("…cast: a flame in hand, nothing hurled", ItemPlay.has_spell(c, "Produce Flame") and attacks_in(sent(net)).is_empty(), ItemPlay.records(c))
		ok("…for %s" % ("the bonus action" if y == "2024" else "the action"), (tu.get("bonus", false) == true and not tu.get("action", false)) if y == "2024" else tu.get("action", false) == true, tu)
		ok("…its light is one of theirs on the map", Walls.gear_lights(c).any(func(l): return l.name == "Produce Flame" and Walls.LIGHTS[l.k] == ([20, 40] if y == "2024" else [10, 20])), Walls.gear_lights(c))
		var r: Dictionary = await hit_of(net, func(): await sh.rail_attack(atk(c, "Produce Flame")))
		ok("…the action hurls it", str(r.get("attack", "")) == "Produce Flame" and int(net.my_turn().get("attacks", 0)) >= 1, r)
		ok("…%s" % ("and it burns on" if y == "2024" else "and that ends it"), ItemPlay.has_spell(c, "Produce Flame") == (y == "2024"))
		if y == "2014":
			r = await hit_of(net, func():
				var go := func(): sh._cast(0, -1)
				go.call()
				await tap_word("Hurl it"))
			ok("…or hurled as it's cast: no flame left", str(r.get("attack", "")) == "Produce Flame" and not ItemPlay.has_spell(c, "Produce Flame"), r)
			# With nobody aimed at: asked who first, nothing rolled or spent till then (the review of the joined fixes, 2026-12-25).
			fresh(net)
			var mine: Dictionary = net.table_tokens().filter(func(x): return str(x.get("owner", "")) == "dev1" or x.get("me", false))[0]
			var was: String = str(mine.get("target", ""))
			mine["target"] = ""
			var go2 := func(): sh._cast(0, -1)
			go2.call()
			await tap_word("Hurl it")
			await _frames(6)
			ok("…with no target: asked who, nothing spent", net.my_turn().get("action", false) != true and attacks_in(sent(net)).is_empty(), [net.my_turn(), net.my_target()])
			mine["target"] = was
		sh.queue_free()
		await _frames()

# ---------- Guidance and Resistance ----------

func _guided() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := caster("Druid", 5, y, ["Guidance", "Resistance"])
		var sh = await shown(net, c)
		for w in [["Guidance", "Stealth"], ["Resistance", "Fire"]]:
			fresh(net)
			var go := func(): sh._cast(0 if w[0] == "Guidance" else 1, -1)
			go.call()
			await _frames(6)
			tap(_up(asked("You")))
			if y == "2024":
				await tap_word(w[1])
			await _frames(6)
			ok("%s: %s is on its caster" % [y, w[0]], ItemPlay.has_spell(c, w[0]) and Play.concentration(c) == w[0], [ItemPlay.records(c), _labels(root).filter(func(x): return x.is_visible_in_tree()).map(func(x): return x.text).slice(-12)])
			if y == "2014":
				var kind := "check" if w[0] == "Guidance" else "save"
				var o: Array = Again.options(c, {"kind": kind, "d": 9, "bonus": 1, "dc": 13})
				ok("…1d4 offered on a %s it can turn" % kind, o.size() == 1 and int(o[0].die) == 4 and str(o[0].btn) == w[0] + ": + 1d4", o)
				ok("…not one it can't, nor on the other kind", Again.options(c, {"kind": kind, "d": 5, "bonus": 1, "dc": 13}).is_empty() and Again.has(c, "save" if kind == "check" else "check").is_empty())
				Again.spend(c, o[0])
				ok("…used: the spell and its concentration end", not ItemPlay.has_spell(c, w[0]) and Play.concentration(c) == "", ItemPlay.records(c))
				# A friend's: theirs ends too, told over the table.
				ItemPlay.add_spell(c, {"name": w[0], "from": "dev2", "conc": w[0]})
				Again.spend(c, Again.has(c, kind)[0])
				fresh(net)
				net._conc_watch()
				var told: Array = sent(net).filter(func(m): return m.get("t") == "relay" and m.to == "dev2")
				ok("…a friend's: their device is told", not ItemPlay.has_spell(c, w[0]) and told.size() == 1 and told[0].m == {"t": "buff_used", "spell": w[0]}, told)
				Play.concentrate(c, w[0])
				net._buff_sent = {w[0]: {"dev3": {}}}
				net._combat_in("dev2", {"t": "buff_used", "spell": w[0]})
				ok("…one it isn't on can't end it", Play.concentration(c) == w[0])
				net._combat_in("dev3", {"t": "buff_used", "spell": w[0]})
				ok("…and their concentration ends", Play.concentration(c) == "")
				net._buff_sent = {}
			elif w[0] == "Guidance":
				ok("2024: nothing to ask on the roll", Again.has(c, "check").is_empty())
				ok("…the words name the skill", ItemPlay.text_of(c, ItemPlay.records(c)[0]).ends_with("chosen skill: Stealth."), ItemPlay.text_of(c, ItemPlay.records(c)[0]))
				var a: Array = await sh._d20("check", "dex", 2, "Stealth check")
				var b: Array = await sh._d20("check", "dex", 2, "Acrobatics check")
				ok("…a Stealth check has its 1d4", str(a[0]).contains(" Guidance") and int(a[1]) - int(a[2]) in [3, 4, 5, 6], a)
				ok("…an Acrobatics check hasn't", not str(b[0]).contains("Guidance"), b)
				ItemPlay.records(c)[0]["choose"] = "Athletics"
				for d in ["force_door", "pick_lock"]:
					var door := {"d": 2, "dice": [2], "bonus": 1, "minus": 0, "total": 3, "dc": 40, "ok": false, "line": "", "label": ""}
					await load("res://ui/door_card.gd")._again(sh, sh.t, c, load("res://core/checks.gd").of(d), door, false)
					ok("…a door too: %s" % d, (int(door.total) in [4, 5, 6, 7]) == (d == "force_door") and (int(door.total) == 3) == (d == "pick_lock"), door)
			else:
				var hp := func() -> int: return int(Rules.compute(c).hitPoints.current)
				ok("2024: 1d4 less, not half", not "Fire" in Rules.compute(c).defenses.resistances)
				var h0: int = hp.call()
				net.take_hit({"id": "f1", "dmg": 8, "type": "fire", "from": "Goblin", "attack": "Torch"})
				var took: int = h0 - int(hp.call())
				ok("…a fire hit is 1 to 4 less", took >= 4 and took <= 7, took)
				net.take_hit({"id": "f2", "dmg": 2, "type": "cold", "from": "Goblin", "attack": "Ice"})
				net.take_hit({"id": "f3", "dmg": 6, "type": "fire", "from": "Goblin", "attack": "Torch"})
				ok("…not cold, and only once a turn", h0 - int(hp.call()) == took + 8, h0 - int(hp.call()))
				net.fight.cur = "g2" if str(net.fight.cur) != "g2" else "g1"
				net.take_hit({"id": "f4", "dmg": 5, "type": "cold", "dmg2": 4, "type2": "fire", "from": "Goblin", "attack": "Torch"})
				ok("…the next turn again, a hit's second damage too", h0 - int(hp.call()) < took + 17, h0 - int(hp.call()))
				net.fight.round = int(net.fight.round) + 1
				h0 = hp.call()
				sh._hp_pad_done({"mode": "damage", "n": 9, "type": "Fire"})
				ok("…and typed on the HP pad", h0 - int(hp.call()) >= 5 and h0 - int(hp.call()) <= 8, h0 - int(hp.call()))
		sh.queue_free()
		await _frames()

# ---------- the sorcerer's and wizard's: Sorcerous Burst, Shocking Grasp, True Strike and Acid Splash of 2014; Spare the Dying's range ----------

func _sorcery() -> void:
	var net = Net.get_net(self)
	var c := caster("Sorcerer", 5, "2024", ["Sorcerous Burst"])  # Charisma 18
	var sh = await shown(net, c)
	c.spells[0]["lastType"] = "fire"
	var n := []
	for i in 40:
		seed(i)
		n.append(await sh._burst("Sorcerous Burst", ["2d8 (8, 8, 8, 8, 8) = 40 fire", 40]))
	ok("Sorcerous Burst: an 8 rolls one more, four at most with Charisma 18", n.all(func(r): return str(r[0]).contains("for an 8 4d8 more") and int(r[1]) >= 44 and int(r[1]) <= 72), n[0])
	ok("…one 8, one more (and more for an 8 on that)", (await sh._burst("Sorcerous Burst", ["2d8 (8, 3) + 4 = 15 fire", 15]))[1] >= 16)
	ok("…none without an 8, nor for another spell", (await sh._burst("Sorcerous Burst", ["2d8 (7, 3) = 10 fire", 10])) == ["2d8 (7, 3) = 10 fire", 10] and (await sh._burst("Fire Bolt", ["2d8 (8, 3) = 11 fire", 11]))[1] == 11)
	# With their own dice: the pad once more for each 8 there may be in the total.
	RollPad.set_real_dice(true)
	var own := {}
	var by_hand := func(): own["r"] = await sh._burst("Sorcerous Burst", ["2d8 (yours: 11) + 4 = 15 fire", 15])
	by_hand.call()
	await _frames(3)
	var pads := root.get_children().filter(func(x): return x.get_script() == RollPad)
	ok("…own dice: asked for one more", pads.size() == 1 and str(pads[0].what) == "1d8", pads)
	pads[0]._finish({"n": 5, "total": 5})
	await _frames(3)
	ok("…11 on two dice has one 8 at most, so that's all", own.has("r") and int(own.r[1]) == 20 and not root.get_children().any(func(x): return x.get_script() == RollPad and not x.is_queued_for_deletion()), own)
	RollPad.set_real_dice(false)
	for how in ["rail", "cast"]:
		var got := {}
		for i in 80:
			seed(i)
			fresh(net)
			var go := func():
				if how == "rail":
					sh.rail_attack(atk(c, "Sorcerous Burst"))
				else:
					sh._cast(0, -1)
			go.call()
			await tap_word("Fire")
			await _frames(3)
			var l := attacks_in(sent(net))
			if l.size() and str(l[0].get("rolls", "")).contains("for an 8"):
				got = l[0]
				break
		ok("…from the %s: in what goes to the DM" % how, not got.is_empty() and str(got.rolls).contains(" = %d" % int(got.dmg)), got)
	sh.queue_free()
	await _frames()
	for y in ["2014", "2024"]:
		c = caster("Sorcerer", 5, y, ["Shocking Grasp", "True Strike", "Acid Splash"])
		sh = await shown(net, c)
		fresh(net)
		var adv := func(sp: String) -> String: return str(sh._target_fx({"kind": "spell", "name": sp}).get("adv", []))
		var gob: Dictionary = c.maps[0].tokens[1]
		ok(y + " Shocking Grasp: a goblin wears leather", adv.call("Shocking Grasp") == "[]", adv.call("Shocking Grasp"))
		gob["art"] = "hobgoblin"
		gob["ed"] = "2014"
		ok("…a hobgoblin's chain mail %s" % ("gives advantage" if y == "2014" else "gives nothing"), adv.call("Shocking Grasp").contains("wears metal (Chain Mail)") == (y == "2014") and adv.call("Fire Bolt") == "[]", adv.call("Shocking Grasp"))
		gob["art"] = "goblin"
		if y == "2024":
			Fight.set_cond(net.fight, "g1", "Invisible", true)
			ok("an invisible one is hard to hit", str(sh._target_fx({"kind": "spell", "name": "Fire Bolt"}).get("dis", [])).contains("nvisible"), sh._target_fx({"kind": "spell", "name": "Fire Bolt"}))
			Fight.mast_put(net.fight, "g1", {"p": "Lit", "by": "eri", "uid": "l", "till": "end", "spell": "Starry Wisp"})
			ok("…not with a Starry Wisp on it, for the player's roll too", sh._target_fx({"kind": "spell", "name": "Fire Bolt"}).get("dis", []).is_empty())
			sh.queue_free()
			await _frames()
			continue
		await sh._cast(1, -1)
		await _frames(3)
		ok("2014 True Strike: concentration, nothing this turn", Play.concentration(c) == "True Strike" and adv.call("Fire Bolt") == "[]" and attacks_in(sent(net)).is_empty(), [adv.call("Fire Bolt"), Play.concentration(c)])
		net.fight.round = int(net.fight.round) + 1
		c.maps[0].tokens[0].target = "g2"
		ok("…next turn, not against another", adv.call("Fire Bolt") == "[]", adv.call("Fire Bolt"))
		c.maps[0].tokens[0].target = "g1"
		ok("…advantage against its target", adv.call("Fire Bolt").contains("True Strike"), adv.call("Fire Bolt"))
		net.fight.round = int(net.fight.round) + 1
		ok("…not the turn after that", adv.call("Fire Bolt") == "[]")
		net.fight.round = int(net.fight.round) - 1
		var h: Array = await sh._hit_roll(5, "Shocking Grasp to hit", {"kind": "spell", "name": "Shocking Grasp"})
		ok("…two d20s for the first attack, and it's over", str(h[3]).contains("True Strike") and adv.call("Fire Bolt") == "[]" and Play.concentration(c) == "", h)
		# Acid Splash: a second creature within 5 ft of the first.
		fresh(net)
		var go := func(): sh._cast(2, -1)
		go.call()
		await _frames(4)
		var q := _labels(root).filter(func(x): return x.is_visible_in_tree() and str(x.text).contains("Acid Splash, 2 of 2"))
		ok("2014 Acid Splash asks for a second one", q.size() == 1, _labels(root).filter(func(x): return x.is_visible_in_tree()).map(func(x): return x.text).slice(-14))
		tap(_up(asked("Grik")))
		await _frames(8)
		var l := attacks_in(sent(net))
		ok("…both get the damage, each its own save", l.size() == 2 and l[0].dmg == l[1].dmg and l.all(func(r): return r.save_ab == "dex") and str(l[0].get("to", "")) != str(l[1].get("to", "")), l)
		for tk in c.maps[0].tokens.slice(2):
			tk.c = 15
		ok("…nobody near it: not asked", not TargetPick.foe_beside(self, "g1"))
		sh.queue_free()
		await _frames()
	c = caster("Cleric", 5, "2024", ["Thaumaturgy"])
	sh = await shown(net, c)
	for w in ["Booming Voice", "Another One"]:
		fresh(net)
		var go := func(): sh._cast(0, -1)
		go.call()
		await tap_word(w)
		await _frames(4)
		var sk: Dictionary = Rules.compute(c).skills.filter(func(x): return x.name == "Intimidation")[0]
		ok("2024 Thaumaturgy, %s: %s" % [w, "advantage on Intimidation" if w == "Booming Voice" else "the voice booms on"], sk.advFrom == ["Thaumaturgy"] and net.my_turn().get("action", false) == true, [sk.advFrom, ItemPlay.records(c)])
	sh.queue_free()
	await _frames()
	ok("2014's asks nothing", load("res://core/in_app.gd").buff_of("Thaumaturgy", "2014").is_empty())
	for x in [["2014", 5, "Touch"], ["2024", 4, "15 ft."], ["2024", 5, "30 ft."], ["2024", 11, "60 ft."], ["2024", 17, "120 ft."]]:
		var sp: Dictionary = Rules.compute(caster("Druid", x[1], x[0], ["Spare the Dying"])).spells[0]
		ok("Spare the Dying, %s level %d: %s on the card" % x, str(sp.computed.rangeText) == x[2], sp.computed.rangeText)

# ---------- what a cantrip leaves on a creature ----------

func _marks() -> void:
	var said := func(y: String, n: String) -> Array:
		var x: Dictionary = M.clean(JSON.parse_string(JSON.stringify(M.of_spell(n, y))))
		return [x.get("p", ""), x.get("till", "")]
	ok("2014's four, and till when", [said.call("2014", "Vicious Mockery"), said.call("2014", "Ray of Frost"), said.call("2014", "Shocking Grasp"), said.call("2014", "Chill Touch"), said.call("2014", "Starry Wisp")]
		== [["Sap", "own"], ["Slow", "start"], ["NoReact", "its"], ["NoHeal", "start"], ["", ""]])
	ok("2024's five", [said.call("2024", "Vicious Mockery"), said.call("2024", "Ray of Frost"), said.call("2024", "Shocking Grasp"), said.call("2024", "Chill Touch"), said.call("2024", "Starry Wisp")]
		== [["Sap", "own"], ["Slow", "start"], ["Addle", "its"], ["NoHeal", "end"], ["Lit", "end"]])
	ok("a message can't make one up", M.clean({"p": "NoHeal", "spell": "Doom", "till": "end"}).is_empty() and M.clean({"p": "NoHeal"}).is_empty())
	var f := fight3()  # Eri, the Goblin, Holt, Grik; Eri's turn
	var e := Fight.entry(f, "g1")
	for x in [["g1", "Sap", "own", "a"], ["g2", "Sap", "own", "b"], ["g1", "Sap", "", "c"]]:
		Fight.mast_put(f, x[0], {"p": x[1], "by": "eri", "uid": x[3], "till": x[2], "spell": "Vicious Mockery" if x[2] != "" else ""})
	Fight.next(f)
	ok("Vicious Mockery: still there on the creature's own turn", str(f.cur) == "g1" and Fight.sap_why(e) == ["Eri's Vicious Mockery", "sapped by Eri"], e)
	Fight.next(f)
	ok("…over when that turn ends; a sapped one waits for Eri's", Fight.sap_why(e) == ["sapped by Eri"], e)
	f = fight3()
	f.cur = "g1"
	e = Fight.entry(f, "g1")
	Fight.mast_put(f, "g1", {"p": "Sap", "by": "eri", "uid": "a", "till": "own", "spell": "Vicious Mockery"})
	Fight.next(f)
	Fight.next(f)
	Fight.next(f)
	ok("…put on during its turn: past Eri's next turn, to the end of the creature's", str(f.cur) == "eri" and Fight.sap_why(e).size() == 1, e)
	Fight.next(f)
	Fight.next(f)
	ok("…and no longer", not e.has("mast"), e)
	Fight.mast_put(f, "g2", {"p": "NoReact", "by": "eri", "uid": "z", "till": "its", "spell": "Shocking Grasp"})
	ok("Shocking Grasp: no reactions", Fight.no_opp(Fight.entry(f, "g2")) and Fight.mast_word(Fight.entry(f, "g2").mast[0]) == "Shocking Grasp by Eri" and Fight.mast_why(Fight.entry(f, "g2").mast[0]) == "No reactions, until its own turn starts. Tap: off", Fight.mast_why(Fight.entry(f, "g2").mast[0]))
	Fight.next(f)
	ok("…until its own turn starts", str(f.cur) == "g2" and not Fight.no_opp(Fight.entry(f, "g2")))

func _on_it() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	# The player's device sends it, from the cast and from the Attacks list.
	for y in ["2014", "2024"]:
		var c := caster("Druid", 5, y, ["Ray of Frost", "Vicious Mockery", "Chill Touch"])
		var sh = await shown(net, c)
		var got := []
		for k in 3:
			got.append(U.dg(await hit_of(net, func(): await sh._cast(k, -1)), "mastery").get("p", ""))
		got.append(U.dg(await hit_of(net, func(): await sh.rail_attack(atk(c, "Ray of Frost"))), "mastery").get("p", ""))
		ok(y + ": sent with the hit and with the save", got == ["Slow", "Sap", "NoHeal", "Slow"], got)
		sh.queue_free()
		await _frames()
	# The DM's.
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	var bones := {"id": "g2", "name": "Bones", "art": "skeleton", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 13, "target": "eri", "c": 11, "r": 11}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, bones, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	net.sheets["dev1"] = hero()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var hit := func(n: String, y: String, id := "g1", more := {}) -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": id, "attack": n, "dmg": 5, "type": "cold", "roll": 18, "nofx": true, "spell": true, "ed": y, "mastery": M.of_spell(n, y)}.merged(more, true), net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var holder := func() -> Node: return root.get_node("HitCards/Box").get_child(-1)
	var e := func(id := "g1") -> Dictionary: return Fight.entry(net.fight, id)
	var clear := func():
		for c in root.get_node("HitCards/Box").get_children():
			c.free()
		for x in net.fight.list:
			x.erase("mast")
	var s: Dictionary = hit.call("Ray of Frost", "2014", "g1", {"dmg": 0})
	ok("Ray of Frost: 10 ft slower, though its cold did nothing", mv.slowed_ft(gob) == 10 and str(s.mast_line) == "Ray of Frost: 10 ft less speed, until Eri's next turn starts", s.get("mast_line"))
	HitCard._dm_apply(self, th, net, s, holder.call(), 1)
	ok("…\"It misses\" takes it off", mv.slowed_ft(gob) == 0)
	clear.call()
	var bad := {"save": true, "save_ab": "wis", "dc": 40, "half": false}
	var DmCard = load("res://ui/dm_card.gd")
	var stat: Dictionary = Monsters.of(gob)
	var scim: Dictionary = stat.actions.filter(func(x): return x.has("hit"))[0]
	for dc in [1, 40]:
		var r := {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Vicious Mockery", "dmg": 2, "type": "psychic", "nofx": true, "spell": true, "ed": "2024", "mastery": M.of_spell("Vicious Mockery", "2024")}
		HitCard.player_attack(self, th, r.merged(bad, true).merged({"dc": dc}, true), net)
		var am: Dictionary = DmCard.adv_for(mv, gob, stat, scim, {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1})
		ok("Vicious Mockery: %s" % ("a save made leaves nothing" if dc == 1 else "a failed one, disadvantage on its next attack, and why"), int(am.mode) == (0 if dc == 1 else -1) and str(am.rules.dis).contains("Vicious Mockery") == (dc == 40), am)
	DmCard._roll(stat, scim, mv, {"target": "Eri", "target_dev": "dev1", "lines": [], "typing": -1}, gob)
	ok("…used up by it", not e.call().has("mast"), e.call())
	clear.call()
	# Chill Touch: no healing.
	gob.hp = 10
	hit.call("Chill Touch", "2024")
	var was := int(gob.hp)
	net._heal_tok_in({"id": "h1", "tok": "g1", "n": 8, "from": "Holt", "what": "Cure Wounds"})
	ok("Chill Touch: a heal gives it nothing", int(gob.hp) == was and was == 5, gob.hp)
	clear.call()
	net._heal_tok_in({"id": "h2", "tok": "g1", "n": 8, "from": "Holt", "what": "Cure Wounds"})
	ok("…without it, it does", int(gob.hp) == was + 8, gob.hp)
	hit.call("Chill Touch", "2014", "g2")
	var bs: Dictionary = Monsters.of(bones)
	var sword: Dictionary = bs.actions.filter(func(x): return x.has("hit"))[0]
	ok("2014's on an undead: disadvantage against Eri", str(DmCard.adv_rules(mv, bones, bs, sword).get("dis", [])).contains("Chill Touch"), DmCard.adv_rules(mv, bones, bs, sword))
	bones["target"] = "g1"
	ok("…not against another", not str(DmCard.adv_rules(mv, bones, bs, sword).get("dis", [])).contains("Chill Touch"))
	bones["target"] = "eri"
	clear.call()
	hit.call("Chill Touch", "2014")
	ok("…a living one: only the healing", e.call().mast.size() == 1, e.call())
	clear.call()
	Fight.entry(net.fight, "g2").erase("mast")
	hit.call("Chill Touch", "2024", "g2")
	ok("…2024's on an undead too", Fight.entry(net.fight, "g2").get("mast", []).size() == 1, Fight.entry(net.fight, "g2"))
	Fight.entry(net.fight, "g2").erase("mast")
	# Starry Wisp against Invisible.
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	ok("an invisible goblin has advantage", int(DmCard.adv_rules(mv, gob, stat, scim).mode) == 1 and Fight.invisible(gob, net, {}))
	hit.call("Starry Wisp", "2024")
	ok("…not with a Starry Wisp on it", int(DmCard.adv_rules(mv, gob, stat, scim).mode) == 0 and not Fight.invisible(gob, net, {}), e.call())
	clear.call()
	mv.queue_free()
	await _frames()

# ---------- each has a button of its own on the Spells tab ----------

# With no fight there's no Action list: only the row casts it (the user, 2026-12-30: "i can't cast it outside of combat?").
func _buttons() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var names: Array = SrdSpells.data()[y].values().filter(func(e): return int(e.level) == 0).map(func(e): return str(e.name))
		var c := caster("Sorcerer", 5, y, names)
		var sh = await shown(net, c)
		net.fight = {}
		var without := []
		var says := []
		for i in sh.s.spells.size():
			var b: Control = sh._spell_button(i)
			var l = b.find_child("CastWords", true, false)
			if b.gui_input.get_connections().is_empty():
				without.append(str(sh.s.spells[i].name))
			elif sh.s.spells[i].get("attack") == null and (l == null or l.text != str(sh.s.spells[i].name)):
				says.append(str(sh.s.spells[i].name))
			b.free()
		ok("%s: every cantrip of the free rules has a button to cast it" % y, names.size() > 20 and sh.s.spells.size() == names.size() and without.is_empty(), without)
		ok("…with its name, when there's no attack to roll", says.is_empty(), says)
		sh.queue_free()
		await _frames()
