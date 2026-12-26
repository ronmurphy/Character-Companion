# What a spell the wizard brings in DOES (core/fill_in.gd _does, 2026-12-26): a condition on a failed save, half or nothing
# on a made one, damage that comes later, a teleport, healing by the slot, your modifier. Invented spells only. Cast at a
# table, seen in what goes to the DM. Through tests/all.sh (wizard_spells): its own settings.
extends "res://tests/spells_two_check.gd"

const FillIn := preload("res://core/fill_in.gd")
const HealTo := preload("res://core/heal_to.gd")
const Metamagic := preload("res://core/metamagic.gd")
const HOW_MANY := 40

func _run() -> void:
	_built()
	_refused()
	_kept()
	await _at_the_table()
	if ran != HOW_MANY:
		print("FAIL %d checks ran, not %d: one crashed on the way (or HOW_MANY is old)" % [ran, HOW_MANY])
		failed += 1
	print("wizard_spells: %d failed" % failed)
	quit(1 if failed else 0)

func op(name: String, more: Dictionary) -> Dictionary:
	return {"op": "fill_in", "kind": "spell", "name": name, "text": "An invented spell.", "source_url": "https://example.org/x", "level": 2,
		"castingTime": "1 action", "range": {"feet": 60}, "duration": "Instantaneous"}.merged(more, true)

func made(name: String, more: Dictionary) -> Dictionary:
	var b := FillIn.build({"classes": [{"name": "Wizard", "level": 9, "spellcasting": {}}]}, op(name, more), {}, false)
	if not b.ok:
		print("  ", name, ": ", b)
		return {}
	return b.spell

const GLOOM := {"save": "wis", "concentration": true, "duration": "Concentration, up to 1 minute", "on_fail": {"conditions": ["frightened"], "repeats": true, "more_per_slot": 1}}
const SPLASH := {"save": "dex", "damage": {"dice": "4d6", "type": "acid"}, "on_save": "half", "on_fail": {"conditions": ["Blinded"], "turns": 2}}

func _built() -> void:
	var g := made("Gloom Mask", GLOOM)
	var sc := InApp.save_cond_in(g, "2014")
	ok("a condition on a failed save, by its own field", sc.get("cond") == ["Frightened"] and sc.get("resave") == true and int(sc.get("up", 0)) == 1 and str(sc.note).contains("repeats the save"), sc)
	ok("…with concentration: no turns of its own", not sc.has("turns"), sc)
	ok("…on the card", ["Failed save: Frightened", "Saves again each turn"].all(func(w): return w in FillIn.spell_chips(g)), FillIn.spell_chips(g))
	ok("…a higher slot takes one more (Twinned)", Metamagic._one_more(g, "2024") and not Metamagic._one_more(made("X", {"save": "wis", "on_fail": {"conditions": ["Prone"]}}), "2024"))
	ok("…2014's Twinned: at its own level only", Metamagic._not_single(g, 2) == "" and Metamagic._not_single(g, 3) != "", [Metamagic._not_single(g, 2), Metamagic._not_single(g, 3)])
	var s := made("Tar Splash", SPLASH)
	ok("turns, when it isn't concentration", int(s.sc.get("turns", 0)) == 2 and ["Failed save: Blinded", "Lasts 2 turns"].all(func(w): return w in FillIn.spell_chips(s)), FillIn.spell_chips(s))
	ok("half on a made save, though its words don't say it", SrdSpells.half(s) and "DEX save, half on a made one" in FillIn.spell_chips(s), FillIn.spell_chips(s))
	ok("…none, though its words say half", not SrdSpells.half(made("X", {"text": "Half as much on a success, says the page.", "save": "dex", "damage": {"dice": "2d6", "type": "acid"}, "on_save": "none"})))
	ok("…not said: by its words, as before", SrdSpells.half(made("X", {"text": "Half as much on a success.", "save": "dex", "damage": {"dice": "2d6", "type": "acid"}})))
	ok("a minute without concentration: ten turns", int(made("X", {"save": "con", "duration": "1 minute", "on_fail": {"conditions": ["Poisoned"]}}).sc.get("turns", 0)) == 10)
	var pick := made("X", {"save": "con", "on_fail": {"conditions": ["Blinded", "Deafened"], "pick_one": true}})
	ok("the caster picks one", pick.sc.choose == ["Blinded", "Deafened"] and pick.sc.cond == [] and "Failed save: Blinded or Deafened" in FillIn.spell_chips(pick), FillIn.spell_chips(pick))
	ok("an effect in words", made("X", {"save": "str", "on_fail": {"words": "pushed 10 ft away"}}).sc.fail == "pushed 10 ft away")
	ok("on a hit, with an attack", "On a hit: Prone" in FillIn.spell_chips(made("X", {"attack": "ranged", "on_fail": {"conditions": ["Prone"]}})))
	var ring := made("Ember Ring", {"save": "dex", "on_save": "half", "damage": {"dice": "2d8", "type": "fire", "when": "again", "takes": "bonus action"}})
	var who := {"spells": [ring], "meta": {"rules": "2024"}}
	ok("damage again on later turns, a bonus action", SrdSpells.damage_when(who, "Ember Ring") == "again" and SrdSpells.again_cost(who, "Ember Ring") == "bonus" and ["Damage again on later turns", "Later damage: your bonus action"].all(func(w): return w in FillIn.spell_chips(ring)), FillIn.spell_chips(ring))
	var mist := made("Thorn Mist", {"damage": {"dice": "2d4", "type": "piercing", "when": "later"}})
	ok("damage later, nothing of your turn", SrdSpells.damage_when({"spells": [mist]}, "Thorn Mist") == "later" and SrdSpells.again_cost({"spells": [mist]}, "Thorn Mist") == "" and "Damage comes later" in FillIn.spell_chips(mist))
	ok("at the cast, when it doesn't say", not made("X", {"damage": {"dice": "2d4", "type": "fire"}}).has("damageWhen") and not made("X", {"damage": {"dice": "2d4", "type": "fire", "when": "cast"}}).has("damageWhen"))
	var hop := made("Side Hop", {"teleport": {"feet": 45, "seen": false}})
	ok("a teleport, its feet and where to", InApp.teleport_in(hop) == 45 and InApp.teleport_where(hop) == "in range, seen or not" and "Teleports you 45 ft, seen or not" in FillIn.spell_chips(hop))
	ok("…the free rules' by its name, still", InApp.teleport_in({"name": "Misty Step"}) == 30 and InApp.teleport_where({"name": "Misty Step"}) == "you can see" and InApp.save_cond_in({"name": "Hold Person"}, "2014").cond == ["Paralyzed"])
	var balm := made("Warm Balm", {"healing": "2d6", "healing_per_slot": "1d6", "add_modifier": true})
	var ab := {"int": {"mod": 4}}
	balm["ability"] = "int"
	ok("healing by the slot, and your modifier", HealTo.spell_expr({}, balm, 2, ab) == "2d6+4" and HealTo.spell_expr({}, balm, 4, ab) == "4d6+4", [HealTo.spell_expr({}, balm, 2, ab), HealTo.spell_expr({}, balm, 4, ab)])
	ok("…on the card", "Heals 2d6 + your modifier (+1d6 a slot)" in FillIn.spell_chips(balm), FillIn.spell_chips(balm))
	ok("damage with your modifier", SrdSpells.adds_mod(made("X", {"damage": {"dice": "1d8", "type": "cold"}, "add_modifier": true})) and not SrdSpells.adds_mod(made("X", {"damage": {"dice": "1d8", "type": "cold"}})))
	ok("the guide names the new fields", ["on_save", "on_fail", "more_per_slot", "damage.when", "teleport", "healing_per_slot", "add_modifier", "Frightened"].all(func(w): return FillIn.guide({"classes": []}).contains(w)))

func _refused() -> void:
	for x in [["a condition the rules haven't got", {"save": "wis", "on_fail": {"conditions": ["Sleepy"]}}], ["a condition with no save or attack", {"on_fail": {"conditions": ["Prone"]}}],
			["an empty failed save", {"save": "wis", "on_fail": {"turns": 3}}], ["half of what", {"on_save": "half"}], ["on_save: maybe", {"save": "wis", "on_save": "maybe"}],
			["damage sometime", {"damage": {"dice": "1d6", "type": "fire", "when": "sometime"}}], ["damage that takes a reaction", {"damage": {"dice": "1d6", "type": "fire", "when": "later", "takes": "reaction"}}],
			["a teleport of 0 ft", {"teleport": {"feet": 0}}], ["healing by another die", {"healing": "2d8", "healing_per_slot": "1d6"}]]:
		var b := FillIn.build({}, op("X", x[1]), {}, false)
		ok("turned down, with why: " + x[0], b.get("error") == "bad_spell" and str(b.get("why", "")) != "", b)

# A spell's fields through this device's file of typed-in spells, to another character's copy of it.
func _kept() -> void:
	var s := made("Tar Splash", SPLASH.merged({"damage": {"dice": "4d6", "type": "acid", "per_slot": "1d6", "when": "again", "takes": "action"}, "teleport": {"feet": 20}}, true))
	var e = JSON.parse_string(JSON.stringify(SrdSpells.entry_of(s)))
	var other := {"name": "Tar Splash", "level": 2, "srd": ""}
	SrdSpells.apply_mine(other, e)
	ok("kept for the device's other characters: what it does", other.get("sc", {}).get("cond") == ["Blinded"] and SrdSpells.half(other) and str(other.get("damageWhen")) == "again" and InApp.teleport_in(other) == 20, other)
	ok("…and its dice by the slot", str(other.damage.scaling) == "slot-level" and other.damage.steps[0].dice == "1d6", other.damage)
	var plain := {"name": "Old One", "level": 1, "srd": ""}
	SrdSpells.apply_mine(plain, {"name": "Old One", "dice": "1d6", "type": "fire", "save": "dex"})
	ok("…one typed in before, as it was", plain.damage.dice == "1d6" and not SrdSpells.OWN.any(func(k): return plain.has(k)), plain)

func _at_the_table() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"spells": [made("Gloom Mask", GLOOM), made("Tar Splash", SPLASH), made("Side Hop", {"teleport": {"feet": 45}})]})
		var got := await cast("Gloom Mask", 2)
		var txt := JSON.stringify(got)
		ok("%s: a condition alone goes to the DM's card with its save" % y, txt.contains("\"Frightened\"") and txt.contains("\"save_ab\":\"wis\"") and txt.contains("cond_again"), txt.left(900))
		next_turn()
		got = await cast("Tar Splash", 2)
		txt = JSON.stringify(got)
		ok("%s: damage, half on a made save, and the condition" % y, txt.contains("\"Blinded\"") and txt.contains("\"half\":true") and txt.contains("\"cond_left\":2"), txt.left(900))
		next_turn()
		sh._cast(at("Side Hop"), 2)
		await _frames(8)
		var net = Net.get_net(self)
		ok("%s: the teleport starts on the map" % y, int(net.jump.get("ft", 0)) == 45 and str(net.jump.get("what", "")) == "Side Hop", net.jump)
