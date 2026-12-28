# Five small rules of 2026-12-28, from "Sometimes" in docs/srd-index.md: Freedom of Movement, the Oil of Slipperiness and
# a Ring of Free Action keep magic from paralyzing, restraining or slowing (core/item_play.gd free_of); a 2024 monk's
# Empowered Strikes, force or its own type; 2024's Shining Smite, whose light gives advantage; 2014's Elemental Affinity,
# resistance for a sorcery point; 2014's Favored Enemy, advantage asked after the roll. And a chip too long for its card.
# With tests/everyday_check.gd's helpers. Through tests/all.sh (small_rules): its own settings. -- OUT_DIR
extends "res://tests/everyday_check.gd"

const AgainRules := preload("res://core/again.gd")
const AgainUi := preload("res://ui/again.gd")
const K := preload("res://ui/kit.gd")
const SMALL := 66

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _free()
	_sun()
	await _fists()
	await _shining()
	await _affinity()
	await _enemy()
	await _long_chip()
	if ran != SMALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or SMALL is old)" % [ran, SMALL])
		failed += 1
	print("small_rules: %d failed" % failed)
	quit(1 if failed else 0)

func _walk(c: Dictionary) -> int:
	for sp in Rules.compute(c).speeds:
		if str(sp.type) == "walk":
			return int(sp.value)
	return -1

# ---------- magic can't paralyze, restrain or slow ----------

const RING := {"id": "rfa", "name": "Ring of Free Action", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true}

func _free() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"items": [RING.duplicate()], "speeds": {"walk": 30}})
		var net = Net.get_net(self)
		var me: Dictionary = net.ch
		var save := func(id: String, cond: String, more := {}) -> String:
			net.take_hit({"id": id + y, "from": "Holt's spell", "attack": "Hold Person", "dmg": 0, "save_ab": "wis", "dc": 40, "save_d": 5, "save_only": true, "cond_fail": cond}.merged(more, true))
			return str(net.log_entry(id + y))
		var said: String = save.call("a", "Paralyzed", {"magic": true})
		ok(y + " Ring of Free Action: a spell can't paralyze you, and the line says why", not Play.has_condition(me, "Paralyzed") and said.contains("immune to paralyzed: Ring of Free Action"), said)
		save.call("b", "Restrained", {"magic": true})
		ok("…nor restrain you", not Play.has_condition(me, "Restrained"))
		save.call("c", "Frightened", {"magic": true})
		ok("…another condition of a spell comes", Play.has_condition(me, "Frightened"))
		save.call("d", "Paralyzed")
		ok("…what isn't magic paralyzes you", Play.has_condition(me, "Paralyzed"))
		Play.set_condition(me, "Paralyzed", false)
		var walk := _walk(me)
		me.state.conditions = [{"name": "Slowed"}]
		ok("…the Slow spell leaves your speed", walk > 0 and _walk(me) == walk, [walk, _walk(me)])
		me.state.conditions = [{"name": "Half speed"}]
		ok("…a breath halves it", _walk(me) < walk, [walk, _walk(me)])
		me.state.conditions = []
		net._fight_cond_in("Restrained", true)
		ok("…the DM's own hand puts it on, with a word about magic", Play.has_condition(me, "Restrained") and str(net.alert.get("text", "")).contains("If it was magic, tell the DM: your Ring of Free Action stops that."), net.alert)
		Play.set_condition(me, "Restrained", false)
		net._fight_cond_in("Poisoned", true)
		ok("…none about Poisoned", Play.has_condition(me, "Poisoned") and not str(net.alert.get("text", "")).contains("magic"), net.alert)
		me["items"][0]["attuned"] = false
		ok("…not attuned: nothing", ItemPlay.free_of(me) == "")
		save.call("e", "Paralyzed", {"magic": true})
		ok("…and a spell paralyzes you", Play.has_condition(me, "Paralyzed"))
		Play.set_condition(me, "Paralyzed", false)
		me.state.conditions = [{"name": "Slowed"}]
		ok("…and the Slow spell halves your speed", _walk(me) < walk, [walk, _walk(me)])
		me.state.conditions = []
		ItemPlay.add_spell(me, {"name": "Freedom of Movement", "from": "", "conc": ""})
		ok("the spell does it too", ItemPlay.free_of(me) == "Freedom of Movement")
		save.call("f", "Paralyzed", {"magic": true})
		ok("…in a save as well", not Play.has_condition(me, "Paralyzed"))

# ---------- a Sun Blade's sunlight ----------

func _sun() -> void:
	var Walls = load("res://core/walls.gd")
	var c := hero("Fighter", 5, [{"id": "sb", "name": "Sun Blade", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true}])
	var before: String = Walls.glow_of(c)
	ItemPlay.set_switch(c, c["items"][0], true)
	ok("a Sun Blade out is its token's light, 15 ft and 15 more", before == "" and Walls.glow_of(c) == "sun blade" and Walls.LIGHTS["sun blade"] == [15, 30], [before, Walls.glow_of(c)])

# ---------- a 2024 monk's Empowered Strikes ----------

func _fists() -> void:
	var monk := func(y: String, n: String) -> Dictionary: return {"classes": [{"name": "Monk", "level": 6, "hitDie": 8}], "features": [{"name": "Martial Arts"}, {"name": n}]}
	await at_table("2024", [], monk.call("2024", "Empowered Strikes"))
	var me: Dictionary = _me()
	var a := atk(me, "Unarmed Strike")
	ok("2024 Empowered Strikes: force", str(a.damage).ends_with(" Force") and str(a.get("fist", "")) == "Bludgeoning" and a.stuff == "magic", a)
	var dice := str(a.damage).get_slice(" ", 0)
	sh._fist_switch()
	await _frames()
	a = atk(me, "Unarmed Strike")
	ok("…a tap: bludgeoning, the same dice", str(a.damage) == dice + " Bludgeoning" and a.has("fist"), a)
	sh._fist_switch()
	await _frames()
	ok("…and back", str(atk(me, "Unarmed Strike").damage) == dice + " Force" and not me.state.has("fist"), me.state)
	await at_table("2014", [], monk.call("2014", "Ki-Empowered Strikes"))
	a = atk(_me(), "Unarmed Strike")
	ok("2014's: magical, bludgeoning only, no switch", str(a.damage).ends_with(" Bludgeoning") and not a.has("fist") and a.stuff == "magic", a)
	await at_table("2024", [])
	a = atk(_me(), "Unarmed Strike")
	ok("anyone else's as it was", str(a.damage).ends_with(" Bludgeoning") and not a.has("fist") and a.stuff == "plain", a)

# ---------- 2024's Shining Smite ----------

func _shining() -> void:
	await at_table("2024", ["Shining Smite"])
	var hit := await cast("Shining Smite")
	ok("Shining Smite: its mark goes with the damage", hit.size() == 1 and str(hit[0].get("mark", "")) == "Outlined" and hit[0].get("conc", false) == true and int(hit[0].dmg) > 0, hit)
	await at_table("2024", ["Searing Smite"])
	var other := await cast("Searing Smite")
	ok("…another smite has none", other.size() == 1 and not other[0].has("mark"), other)
	# On the DM's device.
	var net = Net.get_net(self)
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("sm.png"))
	var th: Dictionary = Themes.get_theme("obsidian")
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("sm.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [
		{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 60, "hp_max": 60, "ac": 15, "c": 11, "r": 10}, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}]}
	net.shared_file = "sm.png"
	net.role = "host"
	net.fight = fight3()
	net.away = {"dev1": {"char": "Eri", "name": ""}}
	net.sheets["dev1"] = hero()
	await _frames()
	HitCard.player_attack(self, th, (hit[0] as Dictionary).merged({"dev": "dev1", "to_id": "g1", "nofx": true}, true), net)
	await _frames()
	var e := Fight.entry(net.fight, "g1")
	ok("…on the DM's: the goblin is lit by it, and can't be invisible", Fight.mast_by(e, "Outlined") == ["Eri"] and Fight.lit(e), e)
	var adv := Fight.next_adv(e, "holt", "", false)
	ok("…advantage, even for one who can't see it", adv.get("why", []) == ["lit by Eri's Shining Smite"] and (adv.uses as Array).is_empty(), adv)
	ok("…and its words don't ask for sight", not Fight.mast_why(e.mast[0]).contains("can see it") and Fight.mast_why(e.mast[0]).contains("have advantage, and it can't be invisible"), Fight.mast_why(e.mast[0]))
	var box: Node = root.get_node("HitCards/Box")
	var s: Dictionary = box.get_child(-1).get_meta("s")
	HitCard._dm_apply(self, th, net, s, box.get_child(-1), 1)
	ok("…Undo takes it off", not e.has("mast"), e)
	HitCard._dm_apply(self, th, net, s, box.get_child(-1), 0)
	ok("…and on again", Fight.mast_by(e, "Outlined") == ["Eri"], e)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Shining Smite"})
	ok("…over with its concentration", not e.has("mast"), e)
	net.role = ""

# ---------- 2014's Elemental Affinity ----------

func _affinity() -> void:
	var sorc := func(more := []) -> Dictionary: return {"classes": [{"name": "Sorcerer", "level": 6, "hitDie": 6}],
		"features": [{"name": "Elemental Affinity", "source": "Sorcerer", "description": ""}, {"name": "Metamagic: Subtle Spell", "description": ""}] + more, "resources": [{"name": "Sorcery Points", "max": 6, "used": 4, "reset": "long"}]}
	var red := [{"name": "Dragon Ancestor: Red", "source": "Sorcerer", "description": ""}]
	await at_table("2014", ["Fire Bolt"], sorc.call(red))
	var me: Dictionary = _me()
	var n := Effects.AFFINITY
	var res := func() -> Array: return Rules.compute(me).defenses.resistances
	ok("2014 Elemental Affinity: a switch, off", n in Effects.toggles(me) and not Effects.is_on(me, n) and not "Fire" in res.call(), res.call())
	ok("…its words name the dragon's type", Effects.text(me, n).begins_with("Resistance to fire damage for an hour."), Effects.text(me, n))
	ok("…on: resistance to fire, a sorcery point", Effects.set_on(me, n, true, "f1", 1) == "" and "Fire" in res.call() and int(me.resources[0].used) == 5, [res.call(), me.resources])
	ok("…halved when it comes", int(Play.after_defenses(me, 20, "fire")[0]) == 10 and int(Play.after_defenses(me, 20, "cold")[0]) == 20)
	ok("…on again: no second point", Effects.set_on(me, n, true, "f1", 1) == "" and int(me.resources[0].used) == 5, me.resources)
	ok("…an hour: past a fight's end, over after 600 rounds", Effects.prune(me, "f1", 500).is_empty() and Effects.prune(me, "f1", 601, true) == [n] and not "Fire" in res.call())
	me.resources[0].used = 6
	ok("…no point left: no", Effects.set_on(me, n, true).begins_with("No sorcery point") and not Effects.is_on(me, n))
	me.resources[0].used = 4
	# The button beside the spell's Metamagic.
	sh._changed()
	await _frames()
	var box: Control = sh._meta_box(at("Fire Bolt"))
	var b: Node = box.find_child("Meta_Affinity", true, false) if box != null else null
	ok("…beside the Metamagic of a spell that deals fire", b != null)
	if b != null:
		root.add_child(box)
		tap(b)
		await _frames()
		box.queue_free()
	ok("…a tap puts it on", Effects.is_on(me, n) and int(me.resources[0].used) == 5, me.resources)
	await at_table("2014", ["Ray of Frost"], sorc.call(red))
	box = sh._meta_box(at("Ray of Frost"))
	ok("…not on a cold one", box != null and box.find_child("Meta_Affinity", true, false) == null)
	if box != null:
		box.free()
	ok("no dragon known: no switch", not n in Effects.toggles(hero("Sorcerer", 6, [], "2014", sorc.call())))
	ok("2024's: resisted always, no switch", not n in Effects.toggles(hero("Sorcerer", 6, [], "2024", sorc.call(red))))

# ---------- 2014's Favored Enemy ----------

func _enemy() -> void:
	var ranger := func(y := "2014") -> Dictionary: return hero("Ranger", 5, [], y, {"features": [{"name": "Favored Enemy (1 type)"}]})
	var q := {"kind": "check", "title": "Survival check", "d": 8, "bonus": 3, "plus": [], "dice": [8], "mode": "", "notes": []}
	var ids := func(c: Dictionary, more := {}) -> Array: return AgainRules.options(c, q.merged(more, true)).map(func(o): return str(o.id))
	ok("2014 Favored Enemy: offered on Survival, Nature and History", ["Survival check", "Nature check", "History check", "Intelligence check"].all(func(w): return ids.call(ranger.call(), {"title": w}) == ["enemy"]))
	ok("…not on Perception, Investigation or a save", ["Perception check", "Investigation check"].all(func(w): return ids.call(ranger.call(), {"title": w}).is_empty()) and ids.call(ranger.call(), {"kind": "save"}).is_empty())
	ok("…nor by the 2024 rules, nor for a fighter", ids.call(ranger.call("2024")).is_empty() and ids.call(hero("Fighter", 5, [], "2014")).is_empty())
	ok("…a 20, or advantage already: nothing to add", ids.call(ranger.call(), {"d": 20, "dice": [20]}).is_empty() and ids.call(ranger.call(), {"mode": "adv", "dice": [8, 3]}).is_empty())
	ok("…a DC it made: not asked; one it missed: asked", ids.call(ranger.call(), {"dc": 11}).is_empty() and ids.call(ranger.call(), {"dc": 12}) == ["enemy"])
	var o: Dictionary = AgainRules.options(ranger.call(), q)[0]
	ok("…it says what it's for", str(o.note) == "Favored Enemy: only if it's to track one of your favored enemies.", o)
	var seen := {}
	for i in 40:
		seed(i)
		var r: Dictionary = q.duplicate(true)
		await AgainUi._take(self, Themes.get_theme("obsidian"), ranger.call(), r, o, null)
		seen[int(r.d) > 8] = true
		if int(r.d) != maxi(int(r.dice[0]), int(r.dice[1])) or int(r.d) < 8 or str(r.mode) != "adv":
			seen["bad"] = r
	ok("…a second d20, the higher counts", seen.size() == 2 and not seen.has("bad"), seen)
	var dis: Dictionary = q.merged({"mode": "dis", "dice": [15, 4], "d": 4}, true).duplicate(true)
	ok("…with disadvantage: offered", ids.call(ranger.call(), dis) == ["enemy"])
	await AgainUi._take(self, Themes.get_theme("obsidian"), ranger.call(), dis, o, null)
	ok("…the two cancel: the first d20", int(dis.d) == 15 and dis.dice == [15] and str(dis.mode) == "", dis)
	ok("…their own dice, the other d20 not known: not offered", ids.call(ranger.call(), {"mode": "dis", "dice": [4], "d": 4}).is_empty())
	# On the sheet's own roll.
	await at_table("2014", [], {"features": [{"name": "Favored Enemy (1 type)"}]})
	seed(4)
	sh._roll_check("Survival check", 0, "check", "wis", {})
	await _frames(12)
	ok("…on the sheet's roll: the card asks", _said("only if it's to track one of your favored enemies") and _name_up("Again_enemy") != null)
	if _name_up("Again_enemy") != null:
		tap(_up(_name_up("Again_enemy")))
	await _frames(12)
	var said: Array = Net.get_net(self).combat_log.filter(func(x): return str(x.get("k", "")) == "check")
	ok("…and the DM's line has both d20s", said.size() == 1 and RegEx.create_from_string("\\d+, \\d+|\\d+ and \\d+").search(str(said[0])) != null, said)

# ---------- a chip too long for the Status card ----------

func _long_chip() -> void:
	await at_table("2014", [])
	sh.size = Vector2(360, 800) * K.S
	var short: Control = sh._toggle("Rage", false, Color.RED, func(): pass, "effect")
	var long: Control = sh._toggle("Potion of Hill Giant Strength · 1 hour · since 13:14", true, Color.RED, func(): pass, "effect")
	root.add_child(short)
	root.add_child(long)
	await _frames()
	var room: float = sh.size.x - 2.0 * K.sheet_side(sh.size.x) - 40.0 * K.S
	ok("a long chip stays inside its card, on more than one line", long.get_combined_minimum_size().x <= room and long.size.y > short.size.y * 1.4, [long.size, short.size, room])
	ok("…a short one is as it was", short.size.x < room / 2.0, short.size)
	short.free()
	long.free()
