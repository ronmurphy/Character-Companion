# Claude Duet's list of 2026-12-29 (numbers as there): 3, what a reaction from the hit card ends on its own player; 6, Sacred
# Flame and cover, and a Disintegrate's; 7, spells that roll no attack and the reactions to one that hit; 8, 2014's Spiritual
# Weapon and its caster's feet; 13 and 17, spells cast without concentration. With tests/monster_cast_check.gd's table and helpers. Through tests/all.sh (duet_1229): it
# needs its own settings. -- OUT_DIR
extends "res://tests/monster_cast_check.gd"

const Reactions := preload("res://core/reactions.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Hide := preload("res://core/hide.gd")
const Spells := preload("res://core/srd_spells.gd")
const OF_THESE := 31

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_ends()
	_cover()
	_no_roll()
	_no_conc()
	await _table()
	await _on_the_map()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("duet_1229: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- 3 ----------

func caster(y: String, names_: Array, more := {}) -> Dictionary:
	return hero("Sorcerer", 9, [], y, {"spells": names_.map(func(n): return Spells.find(n, y).duplicate(true).merged({"prepared": true, "source": "Sorcerer", "ability": "cha"}, true)),
		"spellSlots": {"standard": range(9).map(func(i): return {"level": i + 1, "max": 3 if i < 5 else 0, "used": 0}), "pact": null}}.merged(more, true))

func unseen(c: Dictionary, y: String, spell := "Invisibility") -> void:
	ItemPlay.add_spell(c, {"name": spell, "level": 2, "from": "", "by": "", "conc": "", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 1.0})

func on(c: Dictionary) -> Array:
	return ItemPlay.all_on(c).map(func(r): return str(r.name))

func react(c: Dictionary, n: String, h: Dictionary) -> Dictionary:
	var r := Reactions.for_hit(c, str(h.type), h).filter(func(x): return x.name == n)
	return Reactions.use(c, r[0], h) if r.size() else {}

func hit_by(more := {}) -> Dictionary:
	return {"from": "Goblin", "from_id": "g1", "attack": "Scimitar", "roll": 14, "ac": 12, "dmg": 5, "taken": 5, "type": "slashing", "kind": "melee", "hp_was": 40, "hp": 35, "hp_max": 40, "from_card": true}.merged(more, true)

func _ends() -> void:
	for y in ["2014", "2024"]:
		for n in ["Shield", "Hellish Rebuke"]:
			var c := caster(y, [n])
			unseen(c, y)
			var was: bool = Play.has_condition(c, "Invisible")
			var msg := react(c, n, hit_by())
			ok("3: %s: %s from the hit card ends Invisibility, and says so" % [y, n], was and not msg.is_empty() and not "Invisibility" in on(c) and not Play.has_condition(c, "Invisible") and str(msg.get("lines")).contains("Casting it ends: Invisibility"), [was, on(c), msg])
		var h := caster(y, ["Shield"])
		Hide.start(h, 18)
		react(h, "Shield", hit_by())
		ok("…%s: its spoken words end hiding too" % y, Hide.total(h) == 0, on(h))
	var s := caster("2024", ["Shield"])
	ok("…the Shield itself stays on", not react(s, "Shield", hit_by()).is_empty() and "Shield" in on(s), on(s))
	for y in ["2024", "2014"]:
		var g := hero("Fighter", 5, [], "2024", {"features": [{"name": "Storm’s Thunder (Storm Giant)"}], "resources": [{"name": "Giant Ancestry", "max": 3, "used": 0, "reset": "long"}]})
		if y == "2014":
			Hide.start(g, 18)
		else:
			unseen(g, y)
		var msg := react(g, "Storm's Thunder", hit_by())
		if y == "2024":
			ok("…Storm's Thunder: its damage ends 2024's Invisibility", int(msg.get("dmg", 0)) > 0 and not "Invisibility" in on(g) and str(msg.lines).contains("The damage ends: Invisibility"), [on(g), msg])
		else:
			ok("…not hiding: it's no attack roll and no spell", int(msg.get("dmg", 0)) > 0 and Hide.total(g) == 18, [on(g), msg])
	var m := hero("Rogue", 5, [], "2024", {"features": [{"name": "Uncanny Dodge"}]})
	unseen(m, "2024")
	ok("…an Uncanny Dodge ends nothing", not react(m, "Uncanny Dodge", hit_by()).is_empty() and "Invisibility" in on(m), on(m))

# ---------- 6 ----------

func _cover() -> void:
	for x in [["acolyte", "2014"], ["priest", "2014"]]:
		var a := one(x[0], x[1], "Sacred Flame")
		ok("6: %s's Sacred Flame: cover is no help" % x[0], not a.is_empty() and DmCard._no_cover(a), a)
	ok("…a Fireball's save has it", not DmCard._no_cover(one("mage", "2014", "Fireball")))
	ok("…a lich's Disintegrate comes from the lich: cover counts by itself", DmCard._from_it(one("lich", "2014", "Disintegrate")), one("lich", "2014", "Disintegrate"))
	ok("…a Fireball still comes from its point, and an ice devil's wall from where it stands", not DmCard._from_it(one("mage", "2014", "Fireball")) and not DmCard._from_it(act("ice-devil", "2014", "Wall of Ice")))
	ok("…a horned devil's tail and a balor's death, from them", DmCard._from_it(act("balor", "2024", "Death Throes")))

# ---------- 7 ----------

func _no_roll() -> void:
	var rogue := hero("Rogue", 5, [], "2014", {"features": [{"name": "Uncanny Dodge"}]})
	var monk := hero("Monk", 5, [], "2014", {"features": [{"name": "Deflect Missiles"}]})
	var mage := caster("2024", ["Shield"])
	var got := func(c: Dictionary, h: Dictionary) -> Array: return Reactions.for_hit(c, str(h.type), h).map(func(r): return r.name)
	var dart := hit_by({"attack": "Magic Missile", "type": "force", "roll": 0, "kind": "", "no_attack": true})
	ok("7: a monster's Magic Missile is no attack: no Uncanny Dodge, no Deflect Missiles", got.call(rogue, dart).is_empty() and got.call(monk, dart).is_empty(), [got.call(rogue, dart), got.call(monk, dart)])
	ok("…a player's, or an older app's, the same", got.call(rogue, hit_by({"attack": "Magic Missile", "type": "force", "roll": 0, "kind": ""})).is_empty())
	ok("…Shield is right against it", got.call(mage, dart) == ["Shield"], got.call(mage, dart))
	var word := hit_by({"attack": "Power Word Kill", "type": "psychic", "roll": 0, "kind": "", "no_attack": true})
	ok("…not against a Power Word Kill", got.call(mage, word).is_empty(), got.call(mage, word))
	ok("…an arrow: Uncanny Dodge and Deflect Missiles", got.call(rogue, hit_by({"kind": "ranged", "type": "piercing"})) == ["Uncanny Dodge"] and got.call(monk, hit_by({"kind": "ranged", "type": "piercing"})) == ["Deflect Missiles"])
	ok("…a hit the DM sent with no roll is an attack still", got.call(rogue, hit_by({"roll": 0})) == ["Uncanny Dodge"])

# ---------- 13, 17 ----------

func _no_conc() -> void:
	var bad := []
	for k in Monsters.all("2024"):
		var a := one(str(k), "2024", "Shapechange")
		if not a.is_empty() and a.conc:
			bad.append(k)
	ok("13: 2024's Shapechange needs no concentration of any monster that has it", bad.is_empty() and not one("adult-silver-dragon", "2024", "Shapechange").is_empty(), bad)
	ok("…the same dragon's Hold Monster does", one("adult-silver-dragon", "2024", "Hold Monster").get("conc") == true)
	ok("17: 2014's guardian naga: a Bestow Curse from a 5th-level slot needs none", one("guardian-naga", "2014", "Bestow Curse", 5).get("conc") == false, one("guardian-naga", "2014", "Bestow Curse", 5))
	ok("…from a 4th-level one it does", one("guardian-naga", "2014", "Bestow Curse", 4).get("conc") == true, one("guardian-naga", "2014", "Bestow Curse", 4))

# ---------- 8, and 6 and 7 from the card ----------

func _on_the_map() -> void:
	var sw := one("cult-fanatic", "2014", "Spiritual Weapon")
	ok("8: Spiritual Weapon: a melee spell attack 60 ft off", DmCard.attack_kind(sw) == "melee" and sw.get("apart") == true and str(sw.desc).contains("reach 65 ft."), sw.get("desc"))
	ok("…Inflict Wounds is still at arm's length", str(one("cult-fanatic", "2014", "Inflict Wounds").desc).contains("reach 5 ft."), one("cult-fanatic", "2014", "Inflict Wounds").get("desc"))
	fresh("cult-fanatic")
	var at := [int(gob.c), int(gob.r), int(eri.c), int(eri.r)]
	eri["c"] = int(gob.c) + 6
	eri["r"] = int(gob.r)
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	ok("…cast at someone 30 ft off: the fanatic stays where it is, and it rolls", int(gob.c) == at[0] and int(gob.r) == at[1] and used("2nd level") == 1 and has_word(state().lines.map(func(l): return l[0]), "Spiritual Weapon"), [gob.c, gob.r, state().lines])
	eri["c"] = at[2]
	eri["r"] = at[3]
	fresh("mage")
	level_tap("1st level")
	await press("Magic Missile, level 1")
	ok("…a mage's Magic Missile is sent as no attack", state().send.get("no_attack") == true, state().get("send"))
	fresh("acolyte")
	level_tap("cantrips")
	await press("Sacred Flame")
	ok("…an acolyte's Sacred Flame, as one no cover helps against", state().send.get("dc_ab") == "DEX" and state().send.get("from_it") == false, state().get("send"))
