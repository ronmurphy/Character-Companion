# The cantrips of both free rules (docs/srd/spells-0.md): True Strike's own attack, Produce Flame's light and hurl apart,
# Shillelagh on the staff, Guidance's and Resistance's d4, and what a hit or a failed save leaves on the creature
# (core/mastery.gd OF_SPELL, core/fight.gd mast_put). Through tests/all.sh (cantrips): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const ItemPlay := preload("res://core/item_play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Walls := preload("res://core/walls.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 39

const WISE := {"str": {"base": 8}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 18}, "cha": {"base": 18}}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	_staff()
	await _strike()
	await _flame()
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
		sh.queue_free()
		await _frames()
